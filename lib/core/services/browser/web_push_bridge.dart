// Puente con el navegador para los avisos web (permiso, configuración de
// Firebase y voz). Solo existe en web; en nativo se usa el stub.
export 'web_push_bridge_stub.dart'
    if (dart.library.js_interop) 'web_push_bridge_web.dart';
