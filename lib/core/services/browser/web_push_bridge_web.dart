// Copia de Menú Plat (D.11c). Cambios: la config web de Firebase va
// compilada (`firebase_options.dart`), así que aquí no se lee de JavaScript;
// el mensaje del service worker se llama `agendity-voice`; logs con AppLogger.
import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:login_signup/core/utils/app_logger.dart';
import 'package:web/web.dart' as web;

import '../web_push_rules.dart';

bool _has(JSObject o, String name) {
  try {
    return o.has(name);
  } catch (_) {
    return false;
  }
}

/// [configured]: hay clave VAPID (la decide `PushNotificationService`; en
/// Agendity la config web de Firebase va compilada, `firebase_options.dart`).
WebPushEnv readWebPushEnv({required bool configured}) {
  final nav = web.window.navigator;
  final ua = nav.userAgent;
  final isIos = RegExp(r'iPhone|iPad|iPod').hasMatch(ua) ||
      (ua.contains('Macintosh') && nav.maxTouchPoints > 1);
  var standalone = false;
  try {
    standalone = web.window.matchMedia('(display-mode: standalone)').matches ||
        web.window.matchMedia('(display-mode: fullscreen)').matches;
  } catch (_) {}
  final iosStandalone = (nav as JSObject).getProperty<JSAny?>('standalone'.toJS);
  if (iosStandalone != null && iosStandalone.isA<JSBoolean>()) {
    standalone = standalone || (iosStandalone as JSBoolean).toDart;
  }
  final hasNotification = _has(globalContext, 'Notification');
  var permission = 'default';
  if (hasNotification) {
    try {
      permission = web.Notification.permission;
    } catch (_) {}
  }
  return WebPushEnv(
    isWeb: true,
    hasNotificationApi: hasNotification,
    hasPushApi: _has(globalContext, 'PushManager'),
    hasServiceWorker: _has(nav as JSObject, 'serviceWorker'),
    configured: configured,
    permission: permission,
    isIos: isIos,
    standalone: standalone,
  );
}

/// Pide el permiso. Debe llamarse DENTRO del toque del usuario y antes de
/// cualquier `await` (Safari y Chrome exigen el gesto del usuario).
Future<String> requestWebNotificationPermission() async {
  if (!_has(globalContext, 'Notification')) return 'unsupported';
  try {
    final result = await web.Notification.requestPermission().toDart;
    return result.toDart;
  } catch (e) {
    AppLogger.debug('[WebPush] requestPermission falló: $e');
    try {
      return web.Notification.permission;
    } catch (_) {
      return 'default';
    }
  }
}

bool _swVoiceListening = false;

/// Pedidos de voz del service worker (`agendity-voice`): la app está abierta
/// pero en otra pestaña o minimizada, y el aviso lo mostró el service worker.
void listenServiceWorkerVoice(
    void Function(String voice, String key, int? sentAtMs) onVoice) {
  if (_swVoiceListening) return;
  if (!_has(web.window.navigator as JSObject, 'serviceWorker')) return;
  _swVoiceListening = true;
  web.window.navigator.serviceWorker.addEventListener(
    'message',
    ((web.MessageEvent e) {
      final data = e.data.dartify();
      if (data is! Map || data['type'] != 'agendity-voice') return;
      final voice = '${data['voice'] ?? ''}';
      final sent = data['sentAt'];
      onVoice(voice, '${data['key'] ?? ''}', sent is num ? sent.toInt() : null);
    }).toJS,
  );
}

bool _speechUnlocked = false;
bool _unlockInstalled = false;

/// Toques que SÍ dan permiso para hablar. `pointerdown` y `touchstart` no
/// están a propósito: con el dedo, el navegador no los cuenta como gesto del
/// usuario (solo cuenta al levantarlo), y en iPhone la voz quedaba muda.
const _speechUnlockEvents = ['pointerup', 'touchend', 'click', 'keydown'];

/// Los navegadores no dejan hablar sin un toque previo del usuario en la
/// página (Chrome: "user activation"; Safari iOS: igual, y cada vez que se
/// abre la app empieza bloqueada). En cada toque se dice una frase vacía
/// HASTA que el navegador confirma que la aceptó; ahí queda desbloqueada la
/// voz para los pagos que lleguen solos después.
void installWebSpeechUnlock() {
  if (_unlockInstalled) return;
  if (!_has(web.window as JSObject, 'speechSynthesis')) return;
  _unlockInstalled = true;
  late final JSFunction handler;
  void unlocked() {
    if (_speechUnlocked) return;
    _speechUnlocked = true;
    for (final type in _speechUnlockEvents) {
      web.window.removeEventListener(type, handler, true.toJS);
    }
  }

  void unlock(web.Event _) {
    if (_speechUnlocked) return;
    try {
      final synth = web.window.speechSynthesis;
      // Ya hay algo sonando o en cola (un mismo toque dispara varios eventos).
      if (synth.speaking || synth.pending) return;
      final u = web.SpeechSynthesisUtterance(' ');
      u.volume = 0;
      final ok = ((web.Event _) => unlocked()).toJS;
      u.onstart = ok;
      u.onend = ok;
      synth.speak(u);
      synth.getVoices();
    } catch (_) {}
  }

  handler = unlock.toJS;
  for (final type in _speechUnlockEvents) {
    web.window.addEventListener(type, handler, true.toJS);
  }
}

/// Voces cargadas (Chrome las entrega tarde: `voiceschanged`).
Future<List<web.SpeechSynthesisVoice>> _voices(web.SpeechSynthesis synth) async {
  var list = synth.getVoices().toDart;
  if (list.isNotEmpty) return list;
  final done = Completer<void>();
  final onChange = ((web.Event _) {
    if (!done.isCompleted) done.complete();
  }).toJS;
  synth.addEventListener('voiceschanged', onChange);
  await done.future.timeout(const Duration(milliseconds: 800), onTimeout: () {});
  synth.removeEventListener('voiceschanged', onChange);
  return synth.getVoices().toDart;
}

/// Dice [text] en español (es-CO si el equipo la tiene). false = el
/// navegador no tiene voz o no la dejó sonar (sin toque previo).
Future<bool> speakInBrowser(String text) async {
  if (text.trim().isEmpty) return false;
  if (!_has(web.window as JSObject, 'speechSynthesis')) return false;
  try {
    final synth = web.window.speechSynthesis;
    final voices = await _voices(synth);
    final lang = pickSpanishVoice([for (final v in voices) v.lang]);
    final u = web.SpeechSynthesisUtterance(text)
      ..lang = lang ?? 'es-CO'
      ..rate = 0.95
      ..volume = 1;
    if (lang != null) {
      u.voice = voices.firstWhere((v) => v.lang == lang);
    }
    final finished = Completer<bool>();
    var started = false;
    u.onstart = ((web.Event _) {
      started = true;
    }).toJS;
    u.onend = ((web.Event _) {
      if (!finished.isCompleted) finished.complete(true);
    }).toJS;
    u.onerror = ((web.Event e) {
      AppLogger.debug('[WebPush] la voz no sonó: ${(e as JSObject).getProperty<JSAny?>('error'.toJS)}');
      if (!finished.isCompleted) finished.complete(false);
    }).toJS;
    // Chrome a veces queda "en pausa" tras cambiar de pestaña.
    if (synth.speaking || synth.pending) synth.cancel();
    synth.resume();
    synth.speak(u);
    // iPhone, con la voz bloqueada: no suena y tampoco avisa el error. Si a
    // los 3 s no arrancó ni está en cola, se da por no dicha (campanita).
    Timer(const Duration(seconds: 3), () {
      if (started || finished.isCompleted) return;
      if (synth.speaking || synth.pending) return;
      finished.complete(false);
    });
    return await finished.future.timeout(
      const Duration(seconds: 12),
      onTimeout: () => true,
    );
  } catch (e) {
    AppLogger.debug('[WebPush] speechSynthesis no disponible: $e');
    return false;
  }
}
