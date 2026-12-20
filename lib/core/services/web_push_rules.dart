/// Reglas de los avisos en el NAVEGADOR / PWA, sin Flutter ni GetX para
/// probarlas solas (`test/core/services/web_push_rules_test.dart`).
///
/// Qué se puede y qué no (ver informe de push web, nov 2026):
/// - Con la app cerrada o el celular bloqueado, el service worker muestra la
///   notificación con el tono del sistema. NO puede hablar ni poner un sonido
///   propio (los navegadores no lo permiten).
/// - Con la app abierta y visible, la página dice el monto en voz alta.
/// - En iPhone/iPad solo hay avisos si la app está instalada en la pantalla
///   de inicio (iOS 16.4 o más nuevo) y el permiso se pide con un toque.
library;

/// Plataforma con la que se registra el token del navegador en el servidor.
const String kWebPushPlatform = 'web';

/// Estado del botón "Activar avisos de pago" en este navegador.
enum WebPushStatus {
  /// No es web (app nativa): no se muestra nada.
  notWeb,

  /// El navegador no tiene notificaciones o push (iPhone fuera de la
  /// pantalla de inicio cae en [iosNeedsInstall]).
  unsupported,

  /// Falta la clave VAPID pública (`FIREBASE_VAPID_KEY`) o Firebase no
  /// arrancó.
  notConfigured,

  /// iPhone/iPad en Safari normal: hay que instalarla en la pantalla de inicio.
  iosNeedsInstall,

  /// Se puede pedir el permiso (todavía no se ha preguntado).
  canAsk,

  /// Permiso dado (y token registrado cuando hay sesión).
  enabled,

  /// El usuario bloqueó los avisos: solo se cambian desde el navegador.
  blocked,
}

/// Lo que el navegador dice de sí mismo; lo lee `web_push_bridge_web.dart`.
class WebPushEnv {
  final bool isWeb;
  final bool hasNotificationApi;
  final bool hasPushApi;
  final bool hasServiceWorker;
  final bool configured;

  /// `Notification.permission`: 'default' | 'granted' | 'denied'.
  final String permission;
  final bool isIos;

  /// Abierta como app instalada (display-mode standalone).
  final bool standalone;

  const WebPushEnv({
    required this.isWeb,
    this.hasNotificationApi = false,
    this.hasPushApi = false,
    this.hasServiceWorker = false,
    this.configured = false,
    this.permission = 'default',
    this.isIos = false,
    this.standalone = false,
  });
}

WebPushStatus webPushStatus(WebPushEnv env) {
  if (!env.isWeb) return WebPushStatus.notWeb;
  // En iPhone, Safari normal no expone PushManager: primero pedir instalarla.
  if (env.isIos && !env.standalone) return WebPushStatus.iosNeedsInstall;
  if (!env.hasNotificationApi || !env.hasPushApi || !env.hasServiceWorker) {
    return WebPushStatus.unsupported;
  }
  if (env.permission == 'denied') return WebPushStatus.blocked;
  if (!env.configured) return WebPushStatus.notConfigured;
  if (env.permission == 'granted') return WebPushStatus.enabled;
  return WebPushStatus.canAsk;
}

/// Textos de la tarjeta "Avisos de pago en este navegador".
({String title, String body, String? action}) webPushCopy(WebPushStatus s) {
  switch (s) {
    case WebPushStatus.canAsk:
      return (
        title: 'Avisos de pago en este navegador',
        body:
            'Te avisamos cuando te paguen por Bre\u2011B, aunque la app esté cerrada o el celular bloqueado. Con la app abierta, además se dice el monto en voz alta.',
        action: 'Activar avisos de pago',
      );
    case WebPushStatus.enabled:
      return (
        title: 'Avisos de pago activados',
        body:
            'Este navegador te avisa cada pago. Con la app cerrada o el celular bloqueado suena el tono de notificaciones del equipo; la voz con el monto solo se oye con la app abierta.',
        action: 'Probar la voz',
      );
    case WebPushStatus.blocked:
      return (
        title: 'Avisos bloqueados',
        body:
            'Bloqueaste las notificaciones de esta página. Para activarlas: toca el candado junto a la dirección > Notificaciones > Permitir, y vuelve a abrir la app.',
        action: null,
      );
    case WebPushStatus.iosNeedsInstall:
      return (
        title: 'Instala la app para recibir avisos',
        body:
            'En iPhone los avisos solo funcionan con la app en la pantalla de inicio (iOS 16.4 o más nuevo): en Safari toca Compartir > Agregar a pantalla de inicio, ábrela desde ese ícono y vuelve aquí.',
        action: null,
      );
    case WebPushStatus.notConfigured:
      return (
        title: 'Avisos de pago: pendientes de configurar',
        body:
            'La versión web todavía no tiene los avisos configurados. Mientras tanto, el pago se ve en la pantalla de cobro Bre\u2011B.',
        action: null,
      );
    case WebPushStatus.unsupported:
      return (
        title: 'Este navegador no permite avisos',
        body:
            'Usa Chrome en Android o en el computador, o la app instalada en el iPhone, para recibir los avisos de pago.',
        action: null,
      );
    case WebPushStatus.notWeb:
      return (title: '', body: '', action: null);
  }
}

/// Idioma para la voz: el primero disponible de es-CO, es-419/es-US/es-MX y
/// cualquier español; null = dejar el del navegador con `lang = es-CO`.
String? pickSpanishVoice(List<String> voiceLangs) {
  final norm = voiceLangs.map((l) => l.replaceAll('_', '-')).toList();
  for (final want in const ['es-CO', 'es-419', 'es-US', 'es-MX']) {
    for (var i = 0; i < norm.length; i++) {
      if (norm[i].toLowerCase() == want.toLowerCase()) return voiceLangs[i];
    }
  }
  for (var i = 0; i < norm.length; i++) {
    if (norm[i].toLowerCase().startsWith('es')) return voiceLangs[i];
  }
  return null;
}

/// Pedido de voz del service worker (app abierta en segundo plano): solo se
/// dice si llegó hace poco. Con el celular bloqueado la página está congelada
/// y recibe el pedido al desbloquear: decir un pago de hace minutos confunde.
const Duration kSwVoiceMaxAge = Duration(seconds: 20);

bool isFreshSwVoice(int? sentAtMs, int nowMs) {
  if (sentAtMs == null) return false;
  final age = nowMs - sentAtMs;
  return age >= -5000 && age <= kSwVoiceMaxAge.inMilliseconds;
}

/// Evita decir dos veces el mismo pago (p. ej. si llegan el push y un
/// reintento con el mismo pedido en pocos segundos).
class SpokenPaymentGuard {
  final Duration window;
  final Map<String, DateTime> _seen = {};

  SpokenPaymentGuard({this.window = const Duration(seconds: 30)});

  /// true = hay que decirlo; false = ya se dijo hace poco.
  bool shouldSpeak(String key, DateTime now) {
    _seen.removeWhere((_, t) => now.difference(t) > window);
    if (key.isEmpty) return true;
    if (_seen.containsKey(key)) return false;
    _seen[key] = now;
    return true;
  }
}
