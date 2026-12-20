import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:dio/dio.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/widgets.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:login_signup/core/config/env_config.dart';
import 'package:login_signup/core/utils/app_logger.dart';
import 'package:login_signup/firebase_options.dart';

import 'browser/web_push_bridge.dart';
import 'loud_voice.dart';
import 'notification_service.dart';
import 'payment_alert_rules.dart';
import 'push_registrar.dart';
import 'push_token_api.dart';
import 'web_push_rules.dart';

/// Sonido de respaldo cuando el equipo no puede hablar (en Menú Plat es la
/// campanita de pedidos; aquí, la misma caja registradora del aviso).
const _kFallbackSoundAsset = 'sounds/caja_registradora.wav';

/// App cerrada, en segundo plano o celular bloqueado (Android): la
/// notificación visible (caja registradora, sin vibración) la muestra el
/// sistema desde otro mensaje; este, SOLO de datos, existe para decir el
/// monto en voz alta. Android solo despierta a la app con mensajes sin
/// bloque `notification`.
@pragma('vm:entry-point')
Future<void> firebaseBackgroundMessageHandler(RemoteMessage message) async {
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform);
  }
  if (message.data['type'] == kPaymentVoiceType) {
    await PushNotificationService.speakPaymentInBackground(message.data);
  }
}

/// Avisos push de pagos Bre-B (FCM), réplica de `PushNotificationService` de
/// Menú Plat (D.11c) sin lo que allá es de pedidos QR (timbre en bucle,
/// vibración, "ya lo revisó otro" y abrir la bandeja al tocar el aviso).
///
/// - **App abierta (Android/iOS):** `onMessage` → aviso local en el canal de
///   pagos (`NotificationService.showPaymentAlert`) y la voz con el monto.
/// - **App cerrada o en segundo plano (Android):** el sistema muestra el
///   aviso; `firebaseBackgroundMessageHandler` dice el monto.
/// - **Navegador / PWA:** con la página visible, voz y [paymentAlerts]; si no,
///   lo muestra `web/firebase-messaging-sw.js`.
/// - Todo aviso de pago confirmado con la app abierta sale por
///   [paymentAlerts]: el cobro en pantalla se marca pagado sin esperar su
///   consulta de 3 s.
///
/// Es el **único** dueño de Firebase en la app (lo inicia [init], no `main`).
abstract final class PushNotificationService {
  static bool _initialized = false;
  static final FlutterTts _tts = FlutterTts();
  static bool _ttsConfigured = false;

  /// Registro del equipo en el servidor. Lo asigna la DI
  /// (`core/di/init_dependencies.dart`); sin él no se registra nada.
  static PushTokenApi? api;

  static final StreamController<PaymentAlert> _alerts =
      StreamController<PaymentAlert>.broadcast();

  /// Pagos Bre-B confirmados que llegaron con la app abierta y visible.
  static Stream<PaymentAlert> get paymentAlerts => _alerts.stream;

  /// Arranque en curso (o terminado). El registro lo espera: en la web
  /// `main()` no espera a Firebase antes de pintar (bajar su SDK de gstatic
  /// retrasaría el inicio y lo impediría sin conexión).
  static Future<void>? _initFuture;

  /// Permiso de avisos (Android/iOS), pedido DESPUÉS de `runApp` con
  /// [requestPermissionAfterStart].
  static Future<void>? _permissionFuture;

  static Future<void> init() =>
      _initFuture = kIsWeb ? _initWeb() : _initNative();

  /// Espera el arranque y el permiso si ya se lanzaron; nunca lanza.
  static Future<void> _ready() async {
    try {
      await _initFuture;
      await _permissionFuture;
    } catch (_) {}
  }

  static bool get _nativePushPlatform =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static Future<bool> _startFirebase() async {
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(
            options: DefaultFirebaseOptions.currentPlatform);
      }
      return true;
    } catch (e) {
      AppLogger.error('[FCM] Firebase no inicializado', e);
      return false;
    }
  }

  /// Pide el permiso de avisos sin bloquear el primer cuadro (solo
  /// Android/iOS; en la web se pide con el botón "Activar avisos de pago").
  static Future<void> requestPermissionAfterStart() {
    if (kIsWeb) return Future.value();
    return _permissionFuture ??= () async {
      await _initFuture;
      if (!_initialized) return;
      try {
        await FirebaseMessaging.instance.requestPermission(
          alert: true,
          sound: true,
          badge: true,
        );
      } catch (e) {
        AppLogger.error('[FCM] requestPermission', e);
      }
    }();
  }

  static Future<void> _initNative() async {
    if (_initialized) return;
    // Escritorio (macOS, Windows, Linux): sin avisos push.
    if (!_nativePushPlatform) return;
    if (!await _startFirebase()) return;
    _initialized = true;

    if (defaultTargetPlatform == TargetPlatform.android) {
      await NotificationService().ensurePaymentChannel();
    }

    // El permiso se pide después de `runApp` (`requestPermissionAfterStart`).
    FirebaseMessaging.onMessage.listen(_onNativeForegroundMessage);
    FirebaseMessaging.onBackgroundMessage(firebaseBackgroundMessageHandler);
  }

  // ─────────────────── Registro del equipo en el servidor ──────────────────

  static final PushRegistrar _registrar =
      PushRegistrar(attempt: _registerThisDevice);
  static bool _tokenListening = false;

  /// Registra este equipo en el servidor para recibir avisos. Se llama al
  /// iniciar sesión (y en el auto-login); si falla, se reintenta sola.
  static Future<void> registerToken() => _registrar.register(force: true);

  /// Confirma el registro si hace rato no se hace (ver
  /// `push_registration_policy.dart`). Barata de llamar seguido: al volver
  /// la app al frente y cada minuto con la app abierta ([startKeepAlive]).
  static Future<void> keepRegistered() => _registrar.register(force: false);

  /// Al cerrar sesión: nada pendiente vuelve a registrar el equipo.
  static void forgetRegistration() {
    _registrar.forget();
    stopKeepAlive();
  }

  static Timer? _keepAliveTimer;
  static AppLifecycleListener? _keepAliveLifecycle;

  /// Con sesión iniciada: confirma el registro al volver la app al frente y
  /// cada minuto (por dentro solo va al servidor cada 30 minutos).
  static void startKeepAlive() {
    _keepAliveTimer ??= Timer.periodic(
        const Duration(minutes: 1), (_) => keepRegistered().ignore());
    _keepAliveLifecycle ??=
        AppLifecycleListener(onResume: () => keepRegistered().ignore());
  }

  static void stopKeepAlive() {
    _keepAliveTimer?.cancel();
    _keepAliveTimer = null;
    _keepAliveLifecycle?.dispose();
    _keepAliveLifecycle = null;
  }

  /// `true` registrado, `false` falló (se reintenta), `null` no aplica.
  static Future<bool?> _registerThisDevice() async {
    await _ready();
    return kIsWeb ? _registerWebToken() : _registerNativeToken();
  }

  static void _listenTokenRefresh() {
    if (_tokenListening) return;
    _tokenListening = true;
    // Firebase cambió el token de este equipo: el viejo deja de servir.
    FirebaseMessaging.instance.onTokenRefresh.listen((_) {
      _registrar.register(force: true).ignore();
    });
  }

  static Future<bool?> _registerNativeToken() async {
    final api = PushNotificationService.api;
    if (!_initialized || api == null) return null;
    final platform =
        defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';
    _listenTokenRefresh();
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token == null || token.isEmpty) return false;
      await api.register(token: token, platform: platform);
      return true;
    } catch (e) {
      AppLogger.error('[FCM] registerToken', e.runtimeType);
      // Sin sesión (401) no se insiste: al volver a entrar se registra.
      if (e is DioException && e.response?.statusCode == 401) return null;
      return false;
    }
  }

  /// Da de baja este equipo en el servidor. Se llama al cerrar sesión, ANTES
  /// de borrar el token de la sesión. Nunca lanza.
  static Future<void> unregisterToken() async {
    forgetRegistration();
    final api = PushNotificationService.api;
    if (!_initialized || api == null) return;
    // Web: sin permiso, `getToken` abriría la pregunta de permiso al cerrar
    // sesión; si no hay permiso tampoco hay token que borrar.
    if (kIsWeb && _webEnv().permission != 'granted') return;
    try {
      final token = await FirebaseMessaging.instance
          .getToken(vapidKey: kIsWeb ? _webVapidKey : null);
      if (token == null) return;
      await api.unregister(token);
    } catch (_) {}
  }

  // ───────────────────────── Navegador / PWA ─────────────────────────
  //
  // Con la app cerrada, en otra pestaña o el celular bloqueado, el aviso lo
  // muestra `web/firebase-messaging-sw.js` (tono del sistema; un service
  // worker no puede hablar). Con la app abierta y visible, el service worker
  // no muestra nada y el mensaje llega aquí (`onMessage`): se dice el monto
  // en voz alta y se avisa en pantalla. Así nunca se duplica.

  static String? _webVapidKey;
  static final SpokenPaymentGuard _spokenGuard = SpokenPaymentGuard();

  static WebPushEnv _webEnv() =>
      readWebPushEnv(configured: EnvConfig.firebaseVapidKey.trim().isNotEmpty);

  static Future<void> _initWeb() async {
    // Desbloquea la voz con el primer toque (los navegadores no dejan hablar
    // antes). Aunque falte la clave, así "Probar la voz" y los pagos suenan.
    installWebSpeechUnlock();
    if (_initialized) return;
    listenServiceWorkerVoice((voice, key, sentAtMs) {
      if (voice.isEmpty) return;
      if (!isFreshSwVoice(sentAtMs, DateTime.now().millisecondsSinceEpoch)) {
        return;
      }
      if (!_spokenGuard.shouldSpeak(key, DateTime.now())) return;
      speakPaymentInBrowser(voice).ignore();
    });
    final vapidKey = EnvConfig.firebaseVapidKey.trim();
    if (vapidKey.isEmpty) {
      AppLogger.debug(
          '[WebPush] sin FIREBASE_VAPID_KEY: avisos web apagados');
      return;
    }
    if (!await _startFirebase()) return;
    _webVapidKey = vapidKey;
    _initialized = true;
    // Sin pedir permiso aquí: se pide con el botón "Activar avisos de pago",
    // nunca al cargar.
    FirebaseMessaging.onMessage.listen(_onWebForegroundMessage);
    // En web, FlutterFire solo engancha `onMessage` del SDK de JavaScript
    // cuando se usa la mensajería (getToken). Si el permiso ya estaba dado
    // (app reabierta), se pide el token ya para que con la app abierta los
    // pagos se oigan aunque todavía no haya pasado el inicio de sesión. Sin
    // permiso no se llama: abriría la pregunta sin que la toquen.
    if (_webEnv().permission == 'granted') {
      FirebaseMessaging.instance.getToken(vapidKey: _webVapidKey).then((_) {},
          onError: (Object e) {
        AppLogger.error('[WebPush] getToken al abrir', e);
      });
    }
  }

  /// Estado del botón "Activar avisos de pago" en este navegador.
  static WebPushStatus webStatus() {
    if (!kIsWeb) return WebPushStatus.notWeb;
    final status = webPushStatus(_webEnv());
    // Clave presente pero Firebase no arrancó (p. ej. sin red al abrir).
    if (!_initialized &&
        (status == WebPushStatus.canAsk || status == WebPushStatus.enabled)) {
      return WebPushStatus.notConfigured;
    }
    return status;
  }

  /// Botón "Activar avisos de pago": pide el permiso (dentro del toque del
  /// usuario, antes de cualquier otra espera) y registra el token web.
  static Future<WebPushStatus> enableWebPush() async {
    if (!kIsWeb) return WebPushStatus.notWeb;
    final asked = requestWebNotificationPermission();
    final permission = await asked;
    if (permission == 'granted') {
      // Si el arranque de `main()` sigue en curso, esperarlo en vez de
      // iniciar Firebase dos veces; si falló (sin red al abrir), reintentar.
      await _ready();
      if (!_initialized) await _initWeb();
      await _registerWebToken();
    }
    return webStatus();
  }

  static Future<bool?> _registerWebToken() async {
    final api = PushNotificationService.api;
    if (!_initialized || _webVapidKey == null || api == null) return null;
    // Nunca pedir permiso desde aquí (se llama al iniciar sesión): solo
    // registrar si ya lo dieron con el botón.
    if (_webEnv().permission != 'granted') return null;
    _listenTokenRefresh();
    try {
      final token =
          await FirebaseMessaging.instance.getToken(vapidKey: _webVapidKey);
      if (token == null || token.isEmpty) return false;
      await api.register(token: token, platform: kWebPushPlatform);
      return true;
    } catch (e) {
      AppLogger.error('[WebPush] registerToken', e.runtimeType);
      if (e is DioException && e.response?.statusCode == 401) return null;
      return false;
    }
  }

  /// Mensaje con la página abierta y visible (el service worker no mostró
  /// nada).
  static void _onWebForegroundMessage(RemoteMessage message) {
    if (!isPaymentConfirmed(message.data)) return;
    final alert = PaymentAlert.fromData(message.data);
    _alerts.add(alert);
    if (!_spokenGuard.shouldSpeak(alert.targetId, DateTime.now())) return;
    if (alert.voice.isNotEmpty) speakPaymentInBrowser(alert.voice).ignore();
  }

  /// Web: el diálogo de cobro Bre-B vio el pago (por push o por su consulta
  /// cada 3 s). Dice el monto UNA vez por cobro aunque lleguen las dos
  /// señales, y sirve aunque los avisos web no estén configurados.
  static void announceWebPaymentSeen(
      {required String key, required num amount}) {
    if (!kIsWeb || amount <= 0) return;
    if (!_spokenGuard.shouldSpeak(key, DateTime.now())) return;
    speakPaymentInBrowser(paymentVoiceText(amount.round())).ignore();
  }

  /// Dice el pago en el navegador; si no hay voz, suena la caja.
  static Future<void> speakPaymentInBrowser(String voice) async {
    final spoke = await speakInBrowser(voice);
    if (spoke) return;
    await _playFallbackSound();
  }

  static Future<void> _playFallbackSound() async {
    try {
      await AudioPlayer().play(AssetSource(_kFallbackSoundAsset));
    } catch (_) {}
  }

  // ───────────────────────── Android / iOS ─────────────────────────

  static void _onNativeForegroundMessage(RemoteMessage message) {
    // Solo-voz para app cerrada/bloqueada: con la app abierta la voz la dice
    // `breb_payment_confirmed` (abajo); si no, hablaría dos veces.
    if (message.data['type'] == kPaymentVoiceType) return;

    // Pago Bre-B conciliado: avisar al cobro en pantalla (evita esperar el
    // próximo tick de la consulta de 3 s), mostrar el aviso en el canal de
    // PAGOS (caja registradora, sin vibración) y decir el monto.
    if (!isPaymentConfirmed(message.data)) return;
    final alert = PaymentAlert.fromData(message.data);
    _alerts.add(alert);
    NotificationService()
        .showPaymentAlert(title: alert.title, body: alert.body)
        .ignore();
    if (alert.voice.isNotEmpty) {
      Future.delayed(kVoiceDelayAfterSound, () => _speak(alert.voice));
    }
  }

  /// Anuncia el texto en voz alta. Si el motor de voz no está disponible en
  /// el dispositivo, cae a un sonido simple: nunca falla en silencio total.
  static Future<void> _speak(String text) async {
    try {
      if (!_ttsConfigured) {
        await _configureTts(_tts);
        // Para saber cuándo terminó de hablar y devolver el volumen.
        await _tts.awaitSpeakCompletion(true);
        _ttsConfigured = true;
      }
      await LoudVoice.say(() async {
        // Primero la voz amplificada; si el equipo no la tiene, la de siempre.
        if (!await LoudVoice.speakBoosted(text)) await _tts.speak(text);
      });
    } catch (e) {
      AppLogger.error('[TTS] sin voz, sonido de respaldo', e);
      await _playFallbackSound();
    }
  }

  /// Dice el monto de un pago desde `firebaseBackgroundMessageHandler` (otro
  /// isolate, app cerrada o celular bloqueado): motor de voz propio, ya
  /// configurado, y esperando a que termine de hablar antes de soltar el
  /// handler (si no, Android puede cortar el proceso a mitad de la frase).
  /// Nunca tumba el handler: si el equipo no deja hablar, la notificación
  /// igual quedó en la bandeja con su sonido.
  static Future<void> speakPaymentInBackground(
      Map<String, dynamic> data) async {
    final text = paymentVoiceFromData(data);
    if (text.isEmpty) return;
    try {
      final tts = FlutterTts();
      await _configureTts(tts);
      await tts.awaitSpeakCompletion(true);
      await Future.delayed(kVoiceDelayAfterSound);
      await LoudVoice.say(() async {
        if (!await LoudVoice.speakBoosted(text)) await tts.speak(text);
      });
    } catch (e) {
      AppLogger.error('[TTS] voz en segundo plano no disponible', e);
    }
  }

  /// Español de Colombia (si el equipo no la tiene, España), misma
  /// velocidad que siempre.
  static Future<void> _configureTts(FlutterTts tts) async {
    try {
      final ok = await tts.isLanguageAvailable('es-CO');
      await tts.setLanguage(ok == true ? 'es-CO' : 'es-ES');
    } catch (_) {}
    try {
      await tts.setSpeechRate(0.48);
      await tts.setVolume(1.0);
    } catch (_) {}
  }
}
