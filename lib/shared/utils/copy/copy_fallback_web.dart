import 'package:web/web.dart' as web;

/// Copia clásica del navegador (`execCommand`): no pide permiso, solo que
/// venga de un toque. Usa un campo invisible que se quita enseguida.
bool copyFallback(String text) {
  final before = web.document.activeElement;
  final area = web.document.createElement('textarea') as web.HTMLTextAreaElement
    ..value = text
    ..readOnly = true;
  area.style
    ..position = 'fixed'
    ..top = '0'
    ..left = '0'
    ..opacity = '0'
    ..fontSize = '16px'; // menos de 16 hace zoom en iPhone
  web.document.body?.appendChild(area);
  try {
    area.focus();
    area.select();
    area.setSelectionRange(0, text.length);
    return web.document.execCommand('copy');
  } catch (_) {
    return false;
  } finally {
    area.remove();
    if (before != null && before != web.document.body) {
      (before as web.HTMLElement).focus();
    }
  }
}
