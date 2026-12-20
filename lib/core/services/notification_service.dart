// lib/core/services/notification_service.dart
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:login_signup/core/services/payment_alert_rules.dart';
import 'package:login_signup/core/utils/app_logger.dart';
import 'package:login_signup/core/utils/business_time_zone.dart';
import 'package:timezone/timezone.dart' as tz;

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;

  late FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin;

  /// Termina cuando el plugin quedó inicializado (los avisos de pago lo
  /// esperan antes de mostrarse).
  late final Future<void> _ready;

  NotificationService._internal() {
    flutterLocalNotificationsPlugin = FlutterLocalNotificationsPlugin();
    _ready = _initializeNotifications();
  }

  /// En la web (PWA) `flutter_local_notifications` no tiene implementación:
  /// los avisos locales no existen y cada método termina sin hacer nada.
  static const _unsupported = kIsWeb;

  Future<void> _initializeNotifications() async {
    if (_unsupported) return;
    // Una sola base de datos de zonas para toda la app (D-15).
    BusinessTimeZone.ensureInitialized();

    // Configuración para Android
    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    // Configuración para iOS
    const DarwinInitializationSettings initializationSettingsIOS =
        DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    // Configuración general
    const InitializationSettings initializationSettings =
        InitializationSettings(
      android: initializationSettingsAndroid,
      iOS: initializationSettingsIOS,
    );

    await flutterLocalNotificationsPlugin.initialize(
      initializationSettings,
      onDidReceiveNotificationResponse: _onSelectNotification,
    );
  }

  Future<void> _onSelectNotification(NotificationResponse response) async {
    // Maneja la acción cuando el usuario toca la notificación
    if (response.payload != null) {
      // Aquí puedes navegar a la pantalla de detalles de la cita
      AppLogger.debug('Notification payload: ${response.payload}');
    }
  }

  // Programar una notificación para una cita próxima
  Future<void> scheduleAppointmentReminder({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledTime,
    String? payload,
  }) async {
    if (_unsupported) return;
    // [scheduledTime] es un instante UTC o una hora de pared del negocio
    // (D-15): se programa en su instante real, no en la hora del dispositivo.
    final instant = BusinessTimeZone.toInstant(scheduledTime);
    if (instant.isBefore(BusinessTimeZone.clock())) {
      AppLogger.debug(
          'Notificación en una hora pasada ($scheduledTime): se muestra ya');
      // Opción 1: No hacer nada y retornar
      // return;

      // Opción 2: Mostrar la notificación inmediatamente en su lugar
      return showNotification(
        id: id,
        title: title,
        body: body,
        payload: payload,
      );
    }

    const androidPlatformChannelSpecifics = AndroidNotificationDetails(
      'appointment_reminders',
      'Recordatorios de Citas',
      channelDescription: 'Notificaciones para recordatorios de citas',
      importance: Importance.high,
      priority: Priority.high,
    );

    const iOSPlatformChannelSpecifics = DarwinNotificationDetails();

    const platformChannelSpecifics = NotificationDetails(
      android: androidPlatformChannelSpecifics,
      iOS: iOSPlatformChannelSpecifics,
    );

    try {
      await flutterLocalNotificationsPlugin.zonedSchedule(
        id,
        title,
        body,
        tz.TZDateTime.from(instant, tz.UTC),
        platformChannelSpecifics,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle, // ✅ Cambio a inexact para evitar permisos especiales
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        payload: payload,
      );
      AppLogger.debug('Notification scheduled for: $scheduledTime');
    } catch (e) {
      AppLogger.error('Error scheduling notification', e);
      
      // ✅ FALLBACK MEJORADO: Intentar con modo normal primero
      try {
        await flutterLocalNotificationsPlugin.zonedSchedule(
          id,
          title,
          body,
          tz.TZDateTime.from(instant, tz.UTC),
          platformChannelSpecifics,
          androidScheduleMode: AndroidScheduleMode.alarmClock, // Modo menos restrictivo
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
          payload: payload,
        );
        AppLogger.debug('Notification scheduled with alarmClock mode');
      } catch (e2) {
        AppLogger.error('Failed with alarmClock mode', e2);
        // Como último recurso, mostrar inmediatamente
        await showNotification(
          id: id,
          title: title,
          body: body,
          payload: payload,
        );
      }
    }
  }

  // Mostrar una notificación inmediata
  Future<void> showNotification({
    required int id,
    required String title,
    required String body,
    String? payload,
  }) async {
    if (_unsupported) return;
    const androidPlatformChannelSpecifics = AndroidNotificationDetails(
      'appointment_reminders',
      'Recordatorios de Citas',
      channelDescription: 'Notificaciones para recordatorios de citas',
      importance: Importance.high,
      priority: Priority.high,
    );

    const iOSPlatformChannelSpecifics = DarwinNotificationDetails();

    const platformChannelSpecifics = NotificationDetails(
      android: androidPlatformChannelSpecifics,
      iOS: iOSPlatformChannelSpecifics,
    );

    await flutterLocalNotificationsPlugin.show(
      id,
      title,
      body,
      platformChannelSpecifics,
      payload: payload,
    );
  }

  // ───────────── Pagos Bre-B (D.11c, réplica de Menú Plat) ─────────────

  /// Canal Android de pagos: caja registradora y sin vibración. Lo crea de
  /// verdad `MainApplication.kt` (para que exista con la app cerrada); aquí
  /// se repite para los avisos mostrados con la app abierta. No espera a
  /// [_ready]: crear un canal no necesita el plugin inicializado.
  Future<void> ensurePaymentChannel() async {
    if (_unsupported) return;
    try {
      await flutterLocalNotificationsPlugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(_paymentChannel);
    } catch (e) {
      AppLogger.error('No se pudo crear el canal de pagos', e);
    }
  }

  static const _paymentChannel = AndroidNotificationChannel(
    kPaymentChannelId,
    kPaymentChannelName,
    description: kPaymentChannelDescription,
    importance: Importance.max,
    playSound: true,
    sound: RawResourceAndroidNotificationSound(kPaymentSoundRaw),
    enableVibration: false,
  );

  /// Aviso de un pago Bre-B recibido con la app abierta (con la app cerrada
  /// lo muestra el sistema): suena la caja registradora y no vibra.
  Future<void> showPaymentAlert({
    required String title,
    required String body,
  }) async {
    if (_unsupported) return;
    try {
      await _ready;
      await flutterLocalNotificationsPlugin.show(
        'breb_payment_confirmed'.hashCode,
        title,
        body,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            kPaymentChannelId,
            kPaymentChannelName,
            channelDescription: kPaymentChannelDescription,
            importance: Importance.max,
            priority: Priority.max,
            playSound: true,
            sound: RawResourceAndroidNotificationSound(kPaymentSoundRaw),
            enableVibration: false,
          ),
          iOS: DarwinNotificationDetails(),
        ),
      );
    } catch (e) {
      AppLogger.error('No se pudo mostrar el aviso de pago', e);
    }
  }

  // ✅ NUEVO MÉTODO: Cancelar una notificación programada
  Future<void> cancelNotification(int id) async {
    if (_unsupported) return;
    try {
      await flutterLocalNotificationsPlugin.cancel(id);
    } catch (e) {
      AppLogger.error('Error cancelling notification $id', e);
    }
  }

  // ✅ NUEVO MÉTODO: Cancelar todas las notificaciones
  Future<void> cancelAllNotifications() async {
    if (_unsupported) return;
    try {
      await flutterLocalNotificationsPlugin.cancelAll();
    } catch (e) {
      AppLogger.error('Error cancelling all notifications', e);
    }
  }
}
