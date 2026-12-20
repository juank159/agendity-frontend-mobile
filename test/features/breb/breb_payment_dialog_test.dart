import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:login_signup/core/config/color_contrast.dart';
import 'package:login_signup/core/config/theme_config.dart';
import 'package:login_signup/core/errors/failures.dart';
import 'package:login_signup/core/services/payment_alert_rules.dart';
import 'package:login_signup/core/services/web_push_rules.dart';
import 'package:login_signup/core/utils/formatters.dart';
import 'package:login_signup/features/breb/domain/entities/breb_charge.dart';
import 'package:login_signup/features/breb/domain/entities/breb_received_payment.dart';
import 'package:login_signup/features/breb/domain/failures/breb_failures.dart';
import 'package:login_signup/features/breb/domain/usecases/assign_breb_payment_usecase.dart';
import 'package:login_signup/features/breb/domain/usecases/cancel_breb_charge_usecase.dart';
import 'package:login_signup/features/breb/domain/usecases/create_breb_charge_usecase.dart';
import 'package:login_signup/features/breb/domain/usecases/get_breb_charge_status_usecase.dart';
import 'package:login_signup/features/breb/domain/usecases/get_unassigned_breb_payments_usecase.dart';
import 'package:login_signup/features/breb/presentation/controllers/breb_payment_controller.dart';
import 'package:login_signup/features/breb/presentation/widgets/breb_payment_dialog.dart';
import 'package:login_signup/features/breb/presentation/widgets/breb_qr_dialog.dart';
import 'package:login_signup/features/breb/presentation/widgets/breb_received_payments_dialog.dart';
import 'package:login_signup/features/breb/presentation/widgets/web_payment_alerts_card.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'breb_fakes.dart';

const appointmentId = 'apt-1';

PaymentAlert alertFor(String targetId, {String payer = 'Ana Gómez'}) =>
    PaymentAlert(
      targetId: targetId,
      payerName: payer,
      amount: 45000,
      title: 'Pago recibido',
      body: '\$45.000 · $payer',
      voice: 'Recibiste 45000 pesos',
    );

void main() {
  late FakeBrebRepository repo;
  late StreamController<PaymentAlert> alerts;
  late List<({String key, num amount})> announced;
  late ClipboardSpy clipboard;
  late DateTime now;
  bool? dialogResult;

  BrebCharge charge({
    String id = 'chg-1',
    double amount = 45000,
    double requested = 45000,
    List<BrebChargeKey>? keys,
    int expiresIn = 600,
  }) =>
      BrebCharge(
        id: id,
        amount: amount,
        requestedAmount: requested,
        keys: keys ??
            const [
              BrebChargeKey(
                  id: 'k1',
                  label: 'Nequi',
                  llave: '@cejasluna',
                  qrPayload: '000201-QR-45000'),
              BrebChargeKey(id: 'k2', label: 'Bancolombia', llave: '3001234567'),
            ],
        expiresAt: now.add(Duration(seconds: expiresIn)),
      );

  setUpAll(() => initializeDateFormatting('es'));

  setUp(() {
    Get.testMode = true;
    repo = FakeBrebRepository();
    alerts = StreamController<PaymentAlert>.broadcast();
    announced = [];
    clipboard = ClipboardSpy()..install();
    now = DateTime.utc(2030, 1, 1, 15);
    dialogResult = null;
    repo.charges = [Right(charge())];
    Get.lazyPut<BrebPaymentController>(
      () => BrebPaymentController(
        createBrebChargeUseCase: CreateBrebChargeUseCase(repo),
        getBrebChargeStatusUseCase: GetBrebChargeStatusUseCase(repo),
        cancelBrebChargeUseCase: CancelBrebChargeUseCase(repo),
        getUnassignedBrebPaymentsUseCase:
            GetUnassignedBrebPaymentsUseCase(repo),
        assignBrebPaymentUseCase: AssignBrebPaymentUseCase(repo),
        paymentAlerts: alerts.stream,
        announcePaymentSeen: ({required key, required amount}) =>
            announced.add((key: key, amount: amount)),
        clock: () => now,
      ),
      fenix: true,
    );
  });

  tearDown(() async {
    clipboard.remove();
    await alerts.close();
    Get.reset();
  });

  /// Avanza el reloj del equipo y el de la prueba a la vez.
  Future<void> advance(WidgetTester tester, int seconds) async {
    for (var i = 0; i < seconds; i++) {
      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    }
  }

  /// El diálogo tiene una ruedita mientras espera: nunca "se asienta".
  Future<void> settle(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  Future<void> openDialog(WidgetTester tester,
      {double amount = 45000, ThemeData? theme}) async {
    await tester.pumpWidget(GetMaterialApp(
      theme: theme ?? ThemeConfig.lightTheme,
      home: Scaffold(
        body: TextButton(
          onPressed: () async => dialogResult = await BrebPaymentDialog.show(
              appointmentId: appointmentId, amount: amount),
          child: const Text('abrir'),
        ),
      ),
    ));
    await tester.tap(find.text('abrir'));
    await settle(tester);
  }

  Future<void> tapKey(WidgetTester tester, Key key) async {
    await tester.ensureVisible(find.byKey(key));
    await tester.pump();
    await tester.tap(find.byKey(key));
    await settle(tester);
  }

  /// Deja pasar el aviso (se pinta sobre el diálogo y dura unos segundos).
  Future<void> expireSnackbar(WidgetTester tester) => advance(tester, 5);

  Future<void> closeDialog(WidgetTester tester) async {
    await tapKey(tester, BrebPaymentDialog.closeKey);
    await tester.pump(const Duration(seconds: 1));
  }

  group('abrir el cobro', () {
    testWidgets('crea el cobro de la cita y muestra todas las llaves',
        (tester) async {
      await openDialog(tester);

      expect(repo.created, [(appointmentId: appointmentId, amount: 45000.0)]);
      expect(find.text('Pago con Bre-B'), findsOneWidget);
      expect(find.text(formatCop(45000)), findsOneWidget);
      expect(
          find.text('Dale al cliente cualquiera de estas llaves para que '
              'transfiera desde su banco'),
          findsOneWidget);
      expect(find.text('NEQUI'), findsOneWidget);
      expect(find.text('@cejasluna'), findsOneWidget);
      expect(find.text('BANCOLOMBIA'), findsOneWidget);
      expect(find.text('3001234567'), findsOneWidget);
      expect(find.text('Toca para copiar'), findsNWidgets(2));
      expect(find.text('Esperando confirmación de pago…'), findsOneWidget);
      // Sin ajuste no se explica nada.
      expect(find.byKey(BrebPaymentDialog.adjustmentKey), findsNothing);
      // En la app instalada la franja de avisos del navegador no se pinta.
      expect(find.byKey(WebPaymentAlertsCard.cardKey), findsNothing);

      await closeDialog(tester);
    });

    testWidgets('una sola llave: texto en singular', (tester) async {
      repo.charges = [
        Right(charge(keys: const [
          BrebChargeKey(id: 'k1', label: 'Nequi', llave: '@cejasluna'),
        ])),
      ];
      await openDialog(tester);

      expect(
          find.text(
              'Dale esta llave al cliente para que transfiera desde su banco'),
          findsOneWidget);
      // Sin QR configurado no se ofrece mostrarlo.
      expect(find.text('Mostrar QR'), findsNothing);

      await closeDialog(tester);
    });

    testWidgets('monto ajustado: muestra el valor exacto y lo explica',
        (tester) async {
      repo.charges = [Right(charge(amount: 44997, requested: 45000))];
      await openDialog(tester);

      expect(find.byKey(BrebPaymentDialog.amountKey), findsOneWidget);
      expect(
          tester.widget<Text>(find.byKey(BrebPaymentDialog.amountKey)).data,
          formatCop(44997));
      expect(
          find.text('Ajustado −${formatCop(3)} para identificar el pago al '
              'instante. Pídele al cliente este valor exacto.'),
          findsOneWidget);

      await closeDialog(tester);
    });

    testWidgets('tocar una llave la copia', (tester) async {
      await openDialog(tester);

      await tapKey(tester, BrebPaymentDialog.keyTile('k2'));

      expect(clipboard.text, '3001234567');
      expect(find.text('Bancolombia copiada al portapapeles'), findsOneWidget);
      await expireSnackbar(tester);
      await closeDialog(tester);
    });

    testWidgets('"Mostrar QR" abre el QR con el monto del cobro',
        (tester) async {
      await openDialog(tester);
      expect(find.byKey(BrebPaymentDialog.keyQr('k1')), findsOneWidget);
      expect(find.byKey(BrebPaymentDialog.keyQr('k2')), findsNothing);

      await tapKey(tester, BrebPaymentDialog.keyQr('k1'));

      final qr = tester.widget<QrImageView>(find.byKey(BrebQrDialog.qrKey));
      // Tinta sobre blanco en cualquier tema: así lo lee el banco.
      expect(qr.backgroundColor, textWhite);
      expect(find.byType(BrebQrDialog), findsOneWidget);
      // El monto del cobro, en el diálogo y en grande sobre el QR.
      expect(find.text(formatCop(45000)), findsNWidgets(2));
      expect(
          find.text('El cliente escanea con la app de su banco — el monto ya '
              'viene incluido, no hace falta que lo escriba.'),
          findsOneWidget);

      await tester.tap(find.text('Cerrar'));
      await settle(tester);
      expect(find.byType(BrebQrDialog), findsNothing);
      await closeDialog(tester);
    });

    testWidgets('sin llaves en la respuesta pide configurarlas',
        (tester) async {
      repo.charges = [Right(charge(keys: const []))];
      await openDialog(tester);

      expect(
          find.text('Configura al menos una llave Bre-B del negocio en '
              'Mi negocio → Bre-B.'),
          findsOneWidget);

      await closeDialog(tester);
    });
  });

  group('cuenta atrás', () {
    testWidgets('muestra lo que falta y baja cada segundo', (tester) async {
      await openDialog(tester);
      expect(find.text('Expira en 10:00'), findsOneWidget);

      await advance(tester, 1);
      expect(find.text('Expira en 09:59'), findsOneWidget);

      await advance(tester, 59);
      expect(find.text('Expira en 09:00'), findsOneWidget);
      final bar = tester.widget<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator));
      expect(bar.value, closeTo(0.9, 0.001));

      await closeDialog(tester);
    });

    testWidgets('al llegar a cero avisa "Cobro expirado" sin dejar de esperar',
        (tester) async {
      repo.charges = [Right(charge(expiresIn: 4))];
      await openDialog(tester);
      expect(find.text('Expira en 00:04'), findsOneWidget);

      await advance(tester, 4);

      expect(find.text('Cobro expirado'), findsOneWidget);
      expect(find.byKey(BrebPaymentDialog.countdownKey), findsNothing);
      expect(find.text('Esperando confirmación de pago…'), findsOneWidget);

      await closeDialog(tester);
    });
  });

  group('confirmación', () {
    testWidgets('por la consulta de 3 s: confirmado, avisa una vez y se '
        'cierra solo devolviendo true', (tester) async {
      repo.statuses = [
        const Right(BrebChargeState(status: BrebChargeStatus.pending)),
        const Right(BrebChargeState(
            status: BrebChargeStatus.matched, payerName: 'Ana Gómez')),
      ];
      await openDialog(tester);

      await advance(tester, 3);
      expect(repo.statusChecks, ['chg-1']);
      expect(find.text('¡Pago confirmado!'), findsNothing);

      await advance(tester, 3);
      await tester.pump();
      expect(find.text('¡Pago confirmado!'), findsOneWidget);
      expect(find.text('Transferencia de Ana Gómez confirmada.'),
          findsOneWidget);
      expect(find.text('Listo (6)'), findsOneWidget);
      expect(announced, [(key: appointmentId, amount: 45000.0)]);

      // Ya no consulta más.
      await advance(tester, 3);
      expect(repo.statusChecks, hasLength(2));
      expect(find.text('Listo (3)'), findsOneWidget);

      await advance(tester, 3);
      await settle(tester);
      expect(find.byType(BrebPaymentDialog), findsNothing);
      expect(dialogResult, isTrue);
      // Un cobro pagado no se cancela al cerrar.
      expect(repo.cancelled, isEmpty);
    });

    testWidgets('por el aviso push de ESTA cita, sin esperar la consulta',
        (tester) async {
      await openDialog(tester);

      alerts.add(alertFor('otra-cita'));
      await tester.pump();
      expect(find.text('¡Pago confirmado!'), findsNothing);

      alerts.add(alertFor(appointmentId, payer: 'Luis Pérez'));
      await tester.pump();
      await tester.pump();

      expect(find.text('¡Pago confirmado!'), findsOneWidget);
      expect(find.text('Transferencia de Luis Pérez confirmada.'),
          findsOneWidget);
      expect(repo.statusChecks, isEmpty);
      expect(announced, hasLength(1));

      await tapKey(tester, BrebPaymentDialog.doneKey);
      expect(dialogResult, isTrue);
      expect(repo.cancelled, isEmpty);
    });

    testWidgets('sin nombre de quien pagó: "Transferencia confirmada."',
        (tester) async {
      repo.statuses = [
        const Right(BrebChargeState(status: BrebChargeStatus.matched)),
      ];
      await openDialog(tester);
      await advance(tester, 3);
      await tester.pump();

      expect(find.text('Transferencia confirmada.'), findsOneWidget);

      // Con el pago confirmado, la X cierra como pagado.
      await tapKey(tester, BrebPaymentDialog.closeKey);
      expect(dialogResult, isTrue);
    });

    testWidgets('el aviso cierra el QR abierto encima', (tester) async {
      await openDialog(tester);
      await tapKey(tester, BrebPaymentDialog.keyQr('k1'));
      expect(find.byType(BrebQrDialog), findsOneWidget);

      alerts.add(alertFor(appointmentId));
      await settle(tester);

      expect(find.byType(BrebQrDialog), findsNothing);
      expect(find.text('¡Pago confirmado!'), findsOneWidget);

      await tapKey(tester, BrebPaymentDialog.doneKey);
      expect(dialogResult, isTrue);
    });

    testWidgets('un fallo de red en la consulta se ignora y sigue esperando',
        (tester) async {
      repo.statuses = [const Left(NetworkFailure())];
      await openDialog(tester);

      await advance(tester, 6);

      expect(repo.statusChecks, hasLength(2));
      expect(find.text('Esperando confirmación de pago…'), findsOneWidget);
      expect(find.text('Error al iniciar el cobro'), findsNothing);

      await closeDialog(tester);
    });
  });

  group('vencido y cancelar', () {
    testWidgets('el servidor lo da por vencido: se puede reintentar',
        (tester) async {
      repo.charges = [Right(charge()), Right(charge(id: 'chg-2'))];
      repo.statuses = [
        const Right(BrebChargeState(status: BrebChargeStatus.expired)),
        const Right(BrebChargeState(status: BrebChargeStatus.pending)),
      ];
      await openDialog(tester);
      await advance(tester, 3);
      await tester.pump();

      expect(find.text('El cobro expiró'), findsOneWidget);
      expect(find.text('El cliente no transfirió a tiempo.'), findsOneWidget);
      expect(find.byKey(BrebPaymentDialog.findPaymentKey), findsOneWidget);

      await tapKey(tester, BrebPaymentDialog.retryKey);

      expect(repo.created, hasLength(2));
      expect(find.text('Esperando confirmación de pago…'), findsOneWidget);

      await tapKey(tester, BrebPaymentDialog.cancelKey);
      await tester.pump(const Duration(seconds: 1));
      expect(dialogResult, isFalse);
      // Solo se cancela el cobro que seguía abierto.
      expect(repo.cancelled, ['chg-2']);
    });

    testWidgets('"Cancelar" cancela el cobro en el servidor y devuelve false',
        (tester) async {
      await openDialog(tester);

      await tapKey(tester, BrebPaymentDialog.cancelKey);
      await tester.pump(const Duration(seconds: 1));

      expect(find.byType(BrebPaymentDialog), findsNothing);
      expect(dialogResult, isFalse);
      expect(repo.cancelled, ['chg-1']);
      // El controller se borra: el siguiente cobro empieza limpio y ya no
      // quedan consultas en marcha.
      await advance(tester, 6);
      expect(repo.statusChecks, isEmpty);
    });

    testWidgets('la X también cancela el cobro', (tester) async {
      await openDialog(tester);

      await closeDialog(tester);

      expect(dialogResult, isFalse);
      expect(repo.cancelled, ['chg-1']);
    });

    testWidgets('el botón Atrás cancela el cobro', (tester) async {
      await openDialog(tester);

      await tester.binding.handlePopRoute();
      await settle(tester);
      await tester.pump(const Duration(seconds: 1));

      expect(find.byType(BrebPaymentDialog), findsNothing);
      expect(dialogResult, isFalse);
      expect(repo.cancelled, ['chg-1']);
    });
  });

  group('errores al abrir', () {
    testWidgets('sin conexión: explica que Bre-B necesita internet',
        (tester) async {
      repo.charges = [const Left(BrebNeedsInternetFailure()), Right(charge())];
      await openDialog(tester);
      await expireSnackbar(tester);

      expect(find.text('Error al iniciar el cobro'), findsOneWidget);
      expect(find.text(BrebNeedsInternetFailure.defaultMessage),
          findsOneWidget);
      expect(repo.statusChecks, isEmpty);

      // Vuelve la conexión: reintentar abre el cobro.
      await tapKey(tester, BrebPaymentDialog.retryKey);
      expect(find.text('@cejasluna'), findsOneWidget);

      await closeDialog(tester);
    });

    testWidgets('servidor sin Bre-B configurado', (tester) async {
      repo.charges = [const Left(BrebNotConfiguredFailure())];
      await openDialog(tester);

      expect(find.text('Error Bre-B'), findsOneWidget);
      await expireSnackbar(tester);
      expect(find.text(BrebNotConfiguredFailure.defaultMessage),
          findsOneWidget);

      await tapKey(tester, BrebPaymentDialog.cancelKey);
      await tester.pump(const Duration(seconds: 1));
      expect(dialogResult, isFalse);
      // No hay cobro que cancelar.
      expect(repo.cancelled, isEmpty);
    });

    testWidgets('rechazo del servidor: muestra su motivo', (tester) async {
      repo.charges = [
        const Left(BrebRejectedFailure(
          reason: BrebErrorReason.tooManySimilarCharges,
          message: 'Hay demasiados cobros pendientes por un valor parecido',
        )),
      ];
      await openDialog(tester);
      await expireSnackbar(tester);

      expect(
          find.text('Hay demasiados cobros pendientes por un valor parecido'),
          findsOneWidget);

      await closeDialog(tester);
    });
  });

  group('pagos sin asignar', () {
    final received = DateTime(2030, 1, 1, 10, 5);
    final exact = BrebReceivedPayment(
        id: 'mail-1',
        amount: 45000,
        payerName: 'Ana Gómez',
        bankLabel: 'Nequi',
        receivedAt: received);
    const smaller =
        BrebReceivedPayment(id: 'mail-2', amount: 20000, payerName: 'Luis');
    const bigger = BrebReceivedPayment(id: 'mail-3', amount: 50000);

    Future<void> openList(WidgetTester tester) async {
      await tapKey(tester, BrebPaymentDialog.findPaymentKey);
      await tester.pump();
    }

    testWidgets('lista vacía y "Actualizar"', (tester) async {
      await openDialog(tester);
      await openList(tester);

      expect(find.text('Pagos recibidos sin asignar'), findsOneWidget);
      expect(find.text('Todavía no llegó ningún pago sin asignar.'),
          findsOneWidget);

      repo.unassigned = Right([exact]);
      await tapKey(tester, BrebReceivedPaymentsDialog.refreshKey);
      await tester.pump();

      expect(repo.unassignedLoads, 2);
      expect(
          find.text('Ana Gómez · Nequi · ${formatTime(received)}'),
          findsOneWidget);

      await tapKey(tester, BrebReceivedPaymentsDialog.closeKey);
      await closeDialog(tester);
    });

    testWidgets('si no carga, lo dice y deja reintentar', (tester) async {
      repo.unassigned = const Left(NetworkFailure());
      await openDialog(tester);
      await openList(tester);

      expect(find.text('No se pudo cargar (¿hay internet?).'), findsOneWidget);

      await tapKey(tester, BrebReceivedPaymentsDialog.closeKey);
      await closeDialog(tester);
    });

    testWidgets('asignar el pago exacto confirma el cobro', (tester) async {
      repo.unassigned = Right([exact, smaller]);
      await openDialog(tester);
      await openList(tester);

      // El que coincide con el cobro va marcado.
      expect(
          find.descendant(
              of: find.byKey(BrebReceivedPaymentsDialog.paymentKey('mail-1')),
              matching: find.byIcon(Icons.check_circle_rounded)),
          findsOneWidget);

      await tapKey(tester, BrebReceivedPaymentsDialog.paymentKey('mail-1'));
      expect(find.text('¿Asignar este pago a la cita?'), findsOneWidget);
      expect(find.text('${formatCop(45000)} de Ana Gómez'), findsOneWidget);

      await tester.tap(find.text('Asignar'));
      await settle(tester);
      await tester.pump();

      expect(repo.assigned, [(chargeId: 'chg-1', paymentId: 'mail-1')]);
      expect(find.byType(BrebReceivedPaymentsDialog), findsNothing);
      expect(find.text('¡Pago confirmado!'), findsOneWidget);
      expect(find.text('Abono — queda saldo pendiente por cobrar.'),
          findsNothing);
      expect(announced, [(key: appointmentId, amount: 45000.0)]);

      await tapKey(tester, BrebPaymentDialog.doneKey);
      expect(dialogResult, isTrue);
    });

    testWidgets('un pago MENOR se avisa y queda como abono', (tester) async {
      repo.unassigned = const Right([smaller]);
      await openDialog(tester);
      await openList(tester);

      await tapKey(tester, BrebReceivedPaymentsDialog.paymentKey('mail-2'));
      expect(
          find.textContaining('Este pago es MENOR que el cobro: se registra '
              'como abono de ${formatCop(20000)} y quedan '
              '${formatCop(25000)} pendientes.'),
          findsOneWidget);

      await tester.tap(find.text('Asignar'));
      await settle(tester);
      await tester.pump();

      expect(find.text('¡Pago confirmado!'), findsOneWidget);
      expect(find.text(formatCop(20000)), findsWidgets);
      expect(find.text('Abono — queda saldo pendiente por cobrar.'),
          findsOneWidget);

      await tapKey(tester, BrebPaymentDialog.doneKey);
      expect(dialogResult, isTrue);
    });

    testWidgets('un pago MAYOR registra solo lo que se debía', (tester) async {
      repo.unassigned = const Right([bigger]);
      await openDialog(tester);
      await openList(tester);

      await tapKey(tester, BrebReceivedPaymentsDialog.paymentKey('mail-3'));
      expect(
          find.textContaining('Este pago es MAYOR que el cobro: se registra '
              '${formatCop(45000)} (lo que se debía).'),
          findsOneWidget);

      // "No" deja la lista abierta y no asigna nada.
      await tester.tap(find.text('No'));
      await settle(tester);
      expect(repo.assigned, isEmpty);
      expect(find.byType(BrebReceivedPaymentsDialog), findsOneWidget);

      await tapKey(tester, BrebReceivedPaymentsDialog.closeKey);
      await closeDialog(tester);
    });

    testWidgets('si otra persona ya lo asignó, muestra el motivo y sigue '
        'esperando', (tester) async {
      repo.unassigned = Right([exact]);
      repo.assignResult = const Left(BrebRejectedFailure(
        reason: BrebErrorReason.emailAlreadyAssigned,
        message: 'Ese pago ya fue asignado a otro cobro',
      ));
      await openDialog(tester);
      await openList(tester);
      await tapKey(tester, BrebReceivedPaymentsDialog.paymentKey('mail-1'));
      await tester.tap(find.text('Asignar'));
      await settle(tester);
      await tester.pump();

      expect(find.text('No se pudo asignar'), findsOneWidget);
      expect(find.text('Ese pago ya fue asignado a otro cobro'),
          findsOneWidget);
      await expireSnackbar(tester);
      expect(find.text('Esperando confirmación de pago…'), findsOneWidget);

      await closeDialog(tester);
      expect(repo.cancelled, ['chg-1']);
    });
  });

  group('navegador', () {
    testWidgets('invita a activar los avisos mientras espera', (tester) async {
      await tester.pumpWidget(GetMaterialApp(
        theme: ThemeConfig.lightTheme,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showDialog<bool>(
                context: context,
                builder: (_) => BrebPaymentDialog(
                  controller: Get.find<BrebPaymentController>(),
                  appointmentId: appointmentId,
                  amount: 45000,
                  alertsCard: const WebPaymentAlertsCard(
                      compact: true, debugStatus: WebPushStatus.canAsk),
                ),
              ),
              child: const Text('abrir'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('abrir'));
      await settle(tester);

      expect(
          find.text('Activa los avisos para enterarte del pago aunque '
              'cierres la app.'),
          findsOneWidget);
      expect(find.text('Activar'), findsOneWidget);

      await closeDialog(tester);
    });
  });

  group('temas', () {
    for (final entry in {
      'oscuro': ThemeConfig.darkTheme,
      'alto contraste': ThemeConfig.highContrastTheme,
    }.entries) {
      testWidgets('se pinta en ${entry.key} sin errores', (tester) async {
        await openDialog(tester, theme: entry.value);

        expect(find.text('@cejasluna'), findsOneWidget);
        expect(tester.takeException(), isNull);

        await closeDialog(tester);
      });
    }
  });
}
