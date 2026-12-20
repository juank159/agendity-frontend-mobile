import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:get/get.dart';
import 'package:login_signup/core/errors/failures.dart';
import 'package:login_signup/core/services/payment_alert_rules.dart';
import 'package:login_signup/core/usecases/usecase.dart';
import 'package:login_signup/features/breb/domain/entities/breb_charge.dart';
import 'package:login_signup/features/breb/domain/entities/breb_received_payment.dart';
import 'package:login_signup/features/breb/domain/usecases/assign_breb_payment_usecase.dart';
import 'package:login_signup/features/breb/domain/usecases/breb_rules.dart';
import 'package:login_signup/features/breb/domain/usecases/cancel_breb_charge_usecase.dart';
import 'package:login_signup/features/breb/domain/usecases/create_breb_charge_usecase.dart';
import 'package:login_signup/features/breb/domain/usecases/get_breb_charge_status_usecase.dart';
import 'package:login_signup/features/breb/domain/usecases/get_unassigned_breb_payments_usecase.dart';
import 'package:login_signup/shared/widgets/app_snackbar.dart';

/// Estados posibles del flujo de cobro Bre-B.
enum BrebPaymentState {
  idle,
  creatingCharge,
  waiting,
  paid,
  expired,
  error,
}

/// Avisa (en el navegador, en voz alta) que el cobro en pantalla vio su pago;
/// en la app es `PushNotificationService.announceWebPaymentSeen`.
typedef BrebPaymentAnnouncer = void Function(
    {required String key, required num amount});

/// Controla el flujo de cobro Bre-B de una cita (transferencia directa con
/// llave, conciliada por el servidor a partir del correo que reenvía el
/// banco). Réplica del `BrebPaymentController` de Menú Plat sobre use cases:
///   1. Abre el cobro en el servidor (queda "pending").
///   2. Muestra las llaves y el monto, y consulta el estado cada 3 s (red de
///      seguridad; la confirmación casi siempre llega antes por el aviso
///      push, ver [markConfirmed]).
///   3. Cuando se concilia el correo, el estado pasa a `paid`.
///
/// Lo registra `AppointmentsBinding` (`fenix`); `BrebPaymentDialog.show` lo
/// borra al cerrar, así que cada cobro empieza con un controller nuevo.
class BrebPaymentController extends GetxController {
  final CreateBrebChargeUseCase _createCharge;
  final GetBrebChargeStatusUseCase _getStatus;
  final CancelBrebChargeUseCase _cancelCharge;
  final GetUnassignedBrebPaymentsUseCase _getUnassigned;
  final AssignBrebPaymentUseCase _assignPayment;
  final Stream<PaymentAlert>? _paymentAlerts;
  final BrebPaymentAnnouncer? _announcePaymentSeen;

  /// Reloj del EQUIPO: el vencimiento del cobro es un instante, no una hora
  /// del negocio (`BrebCharge.secondsLeft`).
  final DateTime Function() _clock;

  BrebPaymentController({
    required CreateBrebChargeUseCase createBrebChargeUseCase,
    required GetBrebChargeStatusUseCase getBrebChargeStatusUseCase,
    required CancelBrebChargeUseCase cancelBrebChargeUseCase,
    required GetUnassignedBrebPaymentsUseCase getUnassignedBrebPaymentsUseCase,
    required AssignBrebPaymentUseCase assignBrebPaymentUseCase,
    Stream<PaymentAlert>? paymentAlerts,
    BrebPaymentAnnouncer? announcePaymentSeen,
    DateTime Function() clock = DateTime.now,
  })  : _createCharge = createBrebChargeUseCase,
        _getStatus = getBrebChargeStatusUseCase,
        _cancelCharge = cancelBrebChargeUseCase,
        _getUnassigned = getUnassignedBrebPaymentsUseCase,
        _assignPayment = assignBrebPaymentUseCase,
        _paymentAlerts = paymentAlerts,
        _announcePaymentSeen = announcePaymentSeen,
        _clock = clock;

  /// Cita del cobro en curso: el aviso push solo confirma si es de ESTA cita.
  String? _activeAppointmentId;
  String? get activeAppointmentId => _activeAppointmentId;

  // ── Estado reactivo ──────────────────────────────────────────────────────
  final Rx<BrebPaymentState> state = BrebPaymentState.idle.obs;
  final RxString chargeId = ''.obs;

  /// Todas las llaves del negocio: se muestran juntas al cliente.
  final RxList<BrebChargeKey> llaves = <BrebChargeKey>[].obs;
  final Rx<DateTime?> expiresAt = Rx<DateTime?>(null);

  /// Monto EXACTO que debe transferir el cliente. Puede ser hasta $9 menor
  /// que lo pedido: el servidor lo ajusta hacia abajo para que no haya dos
  /// cobros pendientes del mismo valor y así cada correo del banco se asigne
  /// sin confusión a su cita (el negocio absorbe la diferencia).
  final RxDouble chargeAmount = 0.0.obs;

  /// Lo que se pidió cobrar.
  final RxDouble requestedAmount = 0.0.obs;

  /// Diferencia absorbida por el negocio (0 si no hubo ajuste).
  double get adjustment {
    final difference = requestedAmount.value - chargeAmount.value;
    return difference > 0.009 ? difference : 0;
  }

  final RxString payerName = ''.obs;
  final RxString errorMsg = ''.obs;

  /// Segundos restantes hasta el vencimiento (se actualiza cada segundo).
  final RxInt secondsLeft = 0.obs;

  /// Segundos que tenía el cobro al abrirse: el total de la barra.
  final RxInt totalSeconds = 0.obs;

  Timer? _pollingTimer;
  Timer? _countdownTimer;
  StreamSubscription<PaymentAlert>? _alertsSubscription;

  /// Cambia con cada cobro abierto o cancelado: una respuesta que llega
  /// tarde (de un cobro ya cancelado) no toca el estado.
  int _attempt = 0;

  @override
  void onInit() {
    super.onInit();
    // Confirmación en tiempo real: evita esperar la próxima consulta de 3 s.
    _alertsSubscription = _paymentAlerts?.listen((alert) {
      final appointmentId = _activeAppointmentId;
      if (appointmentId == null || alert.targetId != appointmentId) return;
      markConfirmed(payer: alert.payerName);
    });
  }

  @override
  void onClose() {
    _stopTimers();
    _alertsSubscription?.cancel();
    super.onClose();
  }

  // ── API ──────────────────────────────────────────────────────────────────

  /// Abre el cobro en el servidor y arranca la consulta y la cuenta atrás.
  Future<void> createCharge({
    required String appointmentId,
    required double amount,
  }) async {
    final attempt = ++_attempt;
    state.value = BrebPaymentState.creatingCharge;
    errorMsg.value = '';
    requestedAmount.value = amount;
    chargeAmount.value = amount;
    _stopTimers();
    _activeAppointmentId = appointmentId;

    final result = await _createCharge(
        CreateBrebChargeParams(appointmentId: appointmentId, amount: amount));
    if (attempt != _attempt || isClosed) {
      // Se cerró mientras se abría: el cobro no debe quedar esperando.
      result.fold((_) {}, (charge) => _cancelOnServer(charge.id));
      return;
    }

    result.fold(
      (failure) {
        // Sin red, `BrebNeedsInternetFailure` ya trae el mensaje claro; sin
        // Bre-B en el servidor o con un rechazo, el texto del servidor.
        errorMsg.value = _messageOf(failure, 'Error iniciando el cobro');
        state.value = BrebPaymentState.error;
        AppSnackbar.error(errorMsg.value, title: 'Error Bre-B');
      },
      (charge) {
        chargeId.value = charge.id;
        chargeAmount.value = charge.amount;
        requestedAmount.value = charge.requestedAmount;
        llaves.assignAll(charge.keys);
        expiresAt.value = charge.expiresAt;
        final left = charge.secondsLeft(_clock());
        secondsLeft.value = left;
        totalSeconds.value = left;

        state.value = BrebPaymentState.waiting;
        _startPolling();
        _startCountdown(charge);
      },
    );
  }

  /// Lo llama el aviso push cuando llega la confirmación en tiempo real:
  /// evita esperar la próxima consulta de 3 s.
  void markConfirmed({String? payer}) {
    if (state.value != BrebPaymentState.waiting) return;
    _stopTimers();
    if (payer != null && payer.isNotEmpty) payerName.value = payer;
    _markPaid();
  }

  /// Pagos recibidos (últimas 24 h) que el servidor no pudo asignar solos.
  Future<Either<Failure, List<BrebReceivedPayment>>> loadUnassigned() =>
      _getUnassigned(NoParams());

  /// Asigna a mano [payment] a ESTE cobro. El servidor lo hace atómico: si
  /// otra persona ya lo asignó, falla con un mensaje claro. Devuelve `null`
  /// si salió bien o el mensaje de error.
  Future<String?> assignReceived(BrebReceivedPayment payment) async {
    final id = chargeId.value;
    if (id.isEmpty) return 'No hay un cobro activo';
    final result = await _assignPayment(
        AssignBrebPaymentParams(chargeId: id, paymentId: payment.id));
    return result.fold(
      (failure) => _messageOf(failure, 'No se pudo asignar el pago'),
      (_) {
        _stopTimers();
        final payer = payment.payerName;
        if (payer != null && payer.isNotEmpty) payerName.value = payer;
        chargeAmount.value = payment.amount < requestedAmount.value
            ? payment.amount
            : requestedAmount.value;
        _markPaid();
        return null;
      },
    );
  }

  /// Cancela el flujo y limpia los temporizadores.
  void cancel() {
    final id = chargeId.value;
    _attempt++;
    _stopTimers();
    if (id.isNotEmpty && state.value == BrebPaymentState.waiting) {
      // Sin esperar: si falla, el cobro igual vence solo.
      _cancelOnServer(id);
    }
    state.value = BrebPaymentState.idle;
    chargeId.value = '';
    llaves.clear();
    expiresAt.value = null;
    chargeAmount.value = 0;
    requestedAmount.value = 0;
    secondsLeft.value = 0;
    totalSeconds.value = 0;
    _activeAppointmentId = null;
  }

  // ── Internos ─────────────────────────────────────────────────────────────

  void _markPaid() {
    state.value = BrebPaymentState.paid;
    // Navegador: decir el monto (en la app lo dice el aviso push). Una sola
    // vez por cobro aunque también llegue el push.
    _announcePaymentSeen?.call(
      key: _activeAppointmentId ?? '',
      amount: chargeAmount.value,
    );
  }

  void _cancelOnServer(String id) {
    _cancelCharge(id).then((_) {}, onError: (_) {});
  }

  static String _messageOf(Failure failure, String fallback) =>
      failure.message.trim().isEmpty ? fallback : failure.message;

  void _startPolling() {
    _pollingTimer =
        Timer.periodic(BrebRules.statusPollInterval, (_) => _poll());
  }

  void _startCountdown(BrebCharge charge) {
    if (charge.expiresAt == null) return;
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      secondsLeft.value = charge.secondsLeft(_clock());
    });
  }

  void _stopTimers() {
    _pollingTimer?.cancel();
    _pollingTimer = null;
    _countdownTimer?.cancel();
    _countdownTimer = null;
  }

  Future<void> _poll() async {
    if (state.value != BrebPaymentState.waiting) {
      _stopTimers();
      return;
    }
    final attempt = _attempt;
    final result = await _getStatus(chargeId.value);
    if (attempt != _attempt || state.value != BrebPaymentState.waiting) return;
    result.fold(
      // Los errores (sin red, sobre todo) se callan: si se pierde la
      // conexión, la cuenta atrás hará vencer el cobro.
      (_) {},
      (status) {
        if (status.status.isPaid) {
          _stopTimers();
          payerName.value = status.payerName;
          _markPaid();
        } else if (status.status.isOver) {
          _stopTimers();
          state.value = BrebPaymentState.expired;
        }
        // Pendiente: seguir esperando.
      },
    );
  }
}
