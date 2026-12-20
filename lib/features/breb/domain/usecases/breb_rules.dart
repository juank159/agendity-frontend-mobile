import 'package:login_signup/core/errors/failures.dart';
import 'package:login_signup/features/breb/domain/failures/breb_failures.dart';

/// Reglas de Bre-B que se comprueban antes de ir al servidor (`breb.dto.ts`).
abstract final class BrebRules {
  /// `MinLength` de la plantilla en `PreviewBrebQrDto`.
  static const minQrTemplateLength = 20;

  /// Monto con el que se prueba una plantilla de QR (no cobra nada), el
  /// mismo de Menú Plat.
  static const qrTestAmount = 1000.0;

  /// Cada cuánto se consulta el estado de un cobro abierto (red de
  /// seguridad: la confirmación casi siempre llega antes por el aviso push).
  static const statusPollInterval = Duration(seconds: 3);

  /// `null` si [amount] es un monto que el servidor acepta: mayor que cero y
  /// con 2 decimales como máximo.
  static Failure? checkAmount(double amount) {
    if (!amount.isFinite || amount <= 0) {
      return const InvalidBrebDataFailure(
          message: 'El monto debe ser mayor que cero');
    }
    final cents = amount * 100;
    if ((cents - cents.roundToDouble()).abs() > 1e-6) {
      return const InvalidBrebDataFailure(
          message: 'El monto debe tener máximo 2 decimales');
    }
    return null;
  }

  /// `null` si [id] (ya recortado) no está vacío.
  static Failure? checkId(String id, String what) => id.isEmpty
      ? InvalidBrebDataFailure(message: 'Falta $what')
      : null;

  /// `null` si hay un cobro abierto ([id] ya recortado).
  static Failure? checkChargeId(String id) => id.isEmpty
      ? const InvalidBrebDataFailure(message: 'No hay un cobro activo')
      : null;

  /// `null` si [template] (ya recortada) puede enviarse a probar.
  static Failure? checkQrTemplate(String template) {
    if (template.isEmpty) {
      return const InvalidBrebDataFailure(
          message: 'Pega primero el texto del QR.');
    }
    if (template.length < minQrTemplateLength) {
      return const InvalidBrebDataFailure(
          message: 'La plantilla del QR es demasiado corta');
    }
    return null;
  }
}
