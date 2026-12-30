import 'package:flutter/services.dart';
import 'package:login_signup/core/utils/app_logger.dart';
import 'package:login_signup/shared/widgets/app_snackbar.dart';

import 'copy/copy_fallback_stub.dart'
    if (dart.library.js_interop) 'copy/copy_fallback_web.dart';

/// Copia [text] y lo avisa con [done]. `Clipboard.setData` lanza un error
/// cuando el navegador no da permiso (algunas PWA y navegadores dentro de
/// otras apps): antes el botón no hacía nada ni avisaba. Ahora se intenta la
/// copia clásica del navegador y, si tampoco se puede, se dice qué hacer.
Future<bool> copyText(
  String text, {
  required String done,
  String title = 'Copiado',
}) async {
  if (text.isEmpty) return false;
  var ok = false;
  try {
    await Clipboard.setData(ClipboardData(text: text));
    ok = true;
  } catch (e) {
    AppLogger.error('Portapapeles no disponible', e);
    ok = copyFallback(text);
  }
  if (ok) {
    AppSnackbar.info(done, title: title);
  } else {
    AppSnackbar.error(
      'Este navegador no deja copiar. Mantén presionado el texto para '
      'seleccionarlo, o escríbelo a mano.',
      title: 'No se pudo copiar',
    );
  }
  return ok;
}
