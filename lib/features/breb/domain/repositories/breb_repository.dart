import 'package:dartz/dartz.dart';
import 'package:login_signup/core/errors/failures.dart';
import 'package:login_signup/features/breb/domain/entities/breb_charge.dart';
import 'package:login_signup/features/breb/domain/entities/breb_inbound_address.dart';
import 'package:login_signup/features/breb/domain/entities/breb_received_email.dart';
import 'package:login_signup/features/breb/domain/entities/breb_received_payment.dart';

/// Cobros Bre-B de citas (`/payments/breb/*`, D.11). **Solo con conexión y
/// solo Owner** (el Employee recibe `ForbiddenFailure`): no pasa por la
/// bandeja ni por la base local. Cuando un cobro queda pagado, la cita y su
/// pago llegan a la app por la sincronización de siempre.
///
/// Errores propios: `BrebNotConfiguredFailure`, `BrebRejectedFailure` (con su
/// motivo) y, al abrir un cobro sin red, `BrebNeedsInternetFailure`.
abstract class BrebRepository {
  /// `POST /payments/breb/charge`. [amount] > 0 y sin superar el saldo de la
  /// cita (lo comprueba el servidor).
  Future<Either<Failure, BrebCharge>> createCharge({
    required String appointmentId,
    required double amount,
  });

  /// `GET /payments/breb/status/:chargeId` (la consulta cada 3 s).
  Future<Either<Failure, BrebChargeState>> getChargeStatus(String chargeId);

  /// `POST /payments/breb/cancel/:chargeId`: el cliente no pagó o cambió de
  /// método. Cancelar un cobro que ya no está pendiente no es un error.
  Future<Either<Failure, Unit>> cancelCharge(String chargeId);

  /// `GET /payments/breb/unassigned`: pagos recibidos en las últimas 24 h que
  /// no se pudieron asignar solos, del más reciente al más antiguo.
  Future<Either<Failure, List<BrebReceivedPayment>>> getUnassignedPayments();

  /// `POST /payments/breb/assign`: asigna a mano el pago recibido
  /// [paymentId] al cobro [chargeId]. Es atómico en el servidor: si otra
  /// persona ya lo asignó, `BrebRejectedFailure` con su motivo.
  Future<Either<Failure, Unit>> assignPayment({
    required String chargeId,
    required String paymentId,
  });

  /// `POST /payments/breb/qr-preview`: QR de prueba de una plantilla suelta
  /// (no cobra nada), para confirmar que está bien pegada antes de guardarla.
  Future<Either<Failure, String>> previewQr({
    required String template,
    required double amount,
  });

  /// `GET /payments/breb/inbound-address` (la crea la primera vez).
  Future<Either<Failure, BrebInboundAddress>> getInboundAddress();

  /// `GET /payments/breb/recent-emails`: los últimos 20 correos que no se
  /// conciliaron solos.
  Future<Either<Failure, List<BrebReceivedEmail>>> getRecentEmails();
}
