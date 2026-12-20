import 'package:login_signup/core/errors/failures.dart';

/// Motivo de un error de Bre-B (`details.reason`, backend `BrebErrorReason`).
/// Bre-B no añade códigos al contrato: el `code` es `CONFLICT` o
/// `BAD_REQUEST` y el motivo va aquí.
enum BrebErrorReason {
  /// El servidor no tiene Bre-B configurado (409 `CONFLICT`).
  notConfigured('BREB_NOT_CONFIGURED'),

  /// Ya hay 10 cobros pendientes por valores casi iguales.
  tooManySimilarCharges('BREB_TOO_MANY_SIMILAR_CHARGES'),

  /// La plantilla no es un QR EMV válido.
  invalidQrTemplate('BREB_INVALID_QR_TEMPLATE'),

  /// El correo no es un pago que se pueda asignar.
  emailNotAssignable('BREB_EMAIL_NOT_ASSIGNABLE'),

  /// Ese pago recibido ya se asignó a otro cobro.
  emailAlreadyAssigned('BREB_EMAIL_ALREADY_ASSIGNED'),

  /// El cobro ya está pagado.
  chargeAlreadyPaid('BREB_CHARGE_ALREADY_PAID'),

  /// El cobro se canceló o se está confirmando.
  chargeNotActive('BREB_CHARGE_NOT_ACTIVE'),

  /// El pago llegó pero no se pudo registrar en la cita.
  registrationFailed('BREB_REGISTRATION_FAILED');

  final String apiValue;
  const BrebErrorReason(this.apiValue);

  static BrebErrorReason? fromApi(Object? value) {
    final text = value?.toString().trim().toUpperCase();
    for (final reason in values) {
      if (reason.apiValue == text) return reason;
    }
    return null;
  }
}

/// El servidor no tiene Bre-B configurado (faltan sus variables): 409
/// `CONFLICT` con `details.reason = BREB_NOT_CONFIGURED`. No es algo que
/// quien cobra pueda arreglar: la app ofrece otro método de pago.
class BrebNotConfiguredFailure extends ConflictFailure {
  static const defaultMessage =
      'Los pagos con Bre-B no están configurados en el servidor';

  const BrebNotConfiguredFailure({
    String? message,
    super.code,
    super.statusCode,
    super.details,
    super.info,
  }) : super(message: message ?? defaultMessage);
}

/// El servidor rechazó una operación de Bre-B por un motivo de negocio (400
/// `BAD_REQUEST` con `details.reason`). [message] es el texto del servidor,
/// apto para mostrarlo; la app decide por [reason], nunca por el texto.
class BrebRejectedFailure extends ValidationFailure {
  final BrebErrorReason reason;

  const BrebRejectedFailure({
    required this.reason,
    super.message,
    super.code,
    super.statusCode,
    super.details,
    super.info,
  });
}

/// Bre-B no se puede cobrar sin conexión: el pago solo existe cuando el
/// servidor concilia el correo del banco. Mensaje claro en vez del error
/// técnico de conexión (el mismo de Menú Plat).
class BrebNeedsInternetFailure extends NetworkFailure {
  static const defaultMessage =
      'Bre-B necesita internet para confirmar el pago con el banco. '
      'Cobra con otro método (efectivo, tarjeta, transferencia) y se '
      'sincroniza solo.';

  const BrebNeedsInternetFailure({String? message})
      : super(message: message ?? defaultMessage);
}

/// Datos de un cobro o de una plantilla fuera de las reglas del backend
/// (`breb.dto.ts`). La produce el use case antes de llamar al servidor.
class InvalidBrebDataFailure extends ValidationFailure {
  const InvalidBrebDataFailure({required String super.message});
}

/// Convierte el failure genérico de una ruta `/payments/breb/*` en el de
/// Bre-B mirando `details.reason` (`Failure.info`). Sin motivo conocido, el
/// failure queda como está (p. ej. 404 del cobro, 403 del Employee, o los
/// errores de la cita: ya pagada, cancelada, monto mayor que el saldo).
Failure refineBrebFailure(Failure failure) {
  final reason = BrebErrorReason.fromApi(failure.info['reason']);
  if (reason == null) return failure;
  if (reason == BrebErrorReason.notConfigured) {
    return BrebNotConfiguredFailure(
      message: failure.message,
      code: failure.code,
      statusCode: failure.statusCode,
      details: failure.details,
      info: failure.info,
    );
  }
  return BrebRejectedFailure(
    reason: reason,
    message: failure.message,
    code: failure.code,
    statusCode: failure.statusCode,
    details: failure.details,
    info: failure.info,
  );
}
