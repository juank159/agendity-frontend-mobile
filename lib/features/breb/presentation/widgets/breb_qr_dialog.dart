import 'package:flutter/material.dart';
import 'package:login_signup/core/config/color_contrast.dart';
import 'package:login_signup/core/config/theme_config.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// Un QR de Bre-B a tamaño grande, para que el cliente lo escanee con la app
/// de su banco. Lo usan el cobro ("Mostrar QR", con el monto del cobro) y la
/// pantalla de llaves ("Probar QR", con el monto de prueba).
class BrebQrDialog extends StatelessWidget {
  static const qrKey = Key('breb-qr');

  final String title;

  /// Texto grande bajo el título (el monto del cobro).
  final String? headline;

  /// Texto pequeño bajo el título (p. ej. "Monto de prueba…").
  final String? caption;

  /// Texto del QR (EMV), ya con el monto.
  final String payload;

  /// Explicación bajo el QR.
  final String? note;
  final double size;

  const BrebQrDialog({
    super.key,
    required this.title,
    required this.payload,
    this.headline,
    this.caption,
    this.note,
    this.size = 240,
  });

  static Future<void> show(
    BuildContext context, {
    required String title,
    required String payload,
    String? headline,
    String? caption,
    String? note,
    double size = 240,
  }) =>
      showDialog<void>(
        context: context,
        builder: (_) => BrebQrDialog(
          title: title,
          payload: payload,
          headline: headline,
          caption: caption,
          note: note,
          size: size,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final big = headline;
    final small = caption;
    final explanation = note;
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (big != null) ...[
                const SizedBox(height: 4),
                Text(
                  big,
                  style: theme.textTheme.headlineMedium
                      ?.copyWith(fontWeight: FontWeight.w800)
                      .tabular,
                ),
              ],
              if (small != null) ...[
                const SizedBox(height: 4),
                Text(
                  small,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
              const SizedBox(height: 20),
              // Un QR se lee oscuro sobre claro en cualquier tema: tinta
              // sobre blanco también en oscuro y en alto contraste.
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: textWhite,
                  borderRadius: AppRadii.fieldRadius,
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Semantics(
                  label: 'Código QR de $title',
                  image: true,
                  child: QrImageView(
                    key: qrKey,
                    data: payload,
                    size: size,
                    backgroundColor: textWhite,
                    eyeStyle: const QrEyeStyle(
                        eyeShape: QrEyeShape.square, color: textInk),
                    dataModuleStyle: const QrDataModuleStyle(
                        dataModuleShape: QrDataModuleShape.square,
                        color: textInk),
                  ),
                ),
              ),
              if (explanation != null) ...[
                const SizedBox(height: 16),
                Text(
                  explanation,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: scheme.onSurfaceVariant),
                ),
              ],
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Cerrar'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
