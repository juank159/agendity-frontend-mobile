import 'package:login_signup/core/errors/failures.dart';
import 'package:login_signup/features/settings/domain/entities/breb_settings.dart';
import 'package:login_signup/features/settings/domain/failures/settings_failures.dart';

/// Reglas de las llaves Bre-B antes de ir al backend (`BrebSettingsDto` y lo
/// que hace la pantalla de Menú Plat al guardar).
abstract final class BrebSettingsRules {
  /// `BREB_MAX_LLAVES` del backend.
  static const maxLlaves = 20;
  static const maxIdLength = 64;
  static const maxLabelLength = 60;
  static const maxLlaveLength = 255;
  static const maxQrTemplateLength = 2000;

  /// Nombre de una llave guardada sin nombre (como en Menú Plat).
  static const defaultLabel = 'Llave';

  /// Id de una llave nueva: estable y único en la lista (como en Menú Plat,
  /// los microsegundos del momento en que se añade).
  static String newId({DateTime Function() clock = DateTime.now}) =>
      clock().microsecondsSinceEpoch.toString();

  /// Lo que se guarda: textos recortados, las filas sin llave se descartan
  /// (una fila vacía de la pantalla no es una llave) y una llave sin nombre
  /// se llama [defaultLabel].
  static BrebSettings normalize(BrebSettings settings) => BrebSettings(
        llaves: [
          for (final llave in settings.llaves)
            if (llave.llave.trim().isNotEmpty)
              BrebLlave(
                id: llave.id.trim(),
                label: llave.label.trim().isEmpty
                    ? defaultLabel
                    : llave.label.trim(),
                llave: llave.llave.trim(),
                qrTemplate: llave.qrTemplate.trim(),
              ),
        ],
        notifyAllPayments: settings.notifyAllPayments,
      );

  /// `null` si [settings] (ya normalizado) cumple las reglas del backend; si
  /// no, el primer problema con un mensaje que lo nombra.
  static Failure? check(BrebSettings settings) {
    if (settings.llaves.length > maxLlaves) {
      return const InvalidBrebSettingsFailure(
          message: 'Demasiadas llaves Bre-B (máximo $maxLlaves)');
    }
    final ids = <String>{};
    for (final llave in settings.llaves) {
      if (llave.id.isEmpty || llave.id.length > maxIdLength) {
        return const InvalidBrebSettingsFailure(
            message: 'Una llave no tiene un identificador válido');
      }
      if (!ids.add(llave.id)) {
        return const InvalidBrebSettingsFailure(
            message: 'Dos llaves no pueden tener el mismo identificador');
      }
      if (llave.label.length > maxLabelLength) {
        return InvalidBrebSettingsFailure(
            message: 'El nombre "${llave.label}" es demasiado largo '
                '(máximo $maxLabelLength caracteres)');
      }
      if (llave.llave.length > maxLlaveLength) {
        return InvalidBrebSettingsFailure(
            message: 'La llave de "${llave.label}" es demasiado larga '
                '(máximo $maxLlaveLength caracteres)');
      }
      if (llave.qrTemplate.length > maxQrTemplateLength) {
        return InvalidBrebSettingsFailure(
            message: 'El texto del QR de "${llave.label}" es demasiado largo '
                '(máximo $maxQrTemplateLength caracteres)');
      }
    }
    return null;
  }
}
