// lib/core/di/init_dependencies.dart

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:get/get.dart';

import 'package:login_signup/core/database/local_database_holder.dart';
import 'package:login_signup/core/network/api_client.dart';
import 'package:login_signup/core/services/push_notification_service.dart';
import 'package:login_signup/core/services/push_token_api.dart';
import 'package:login_signup/core/sync/offline_store.dart';
import 'package:login_signup/core/sync/sync_api.dart';
import 'package:login_signup/core/sync/sync_engine.dart';
import 'package:login_signup/core/session/session_repository.dart';
import 'package:login_signup/core/session/session_service.dart';
import 'package:login_signup/core/session/time_zone_store.dart';
import 'package:login_signup/core/session/token_store.dart';
import 'package:login_signup/shared/controllers/theme_controller.dart';
import 'package:login_signup/shared/local_storage/local_storage.dart';
import 'package:login_signup/shared/widgets/app_snackbar.dart';
import 'package:login_signup/core/config/app_tokens.dart';
import '../config/env_config.dart';
import 'package:login_signup/features/appointments/appointments_dependencies.dart';
import 'package:login_signup/features/auth/auth_dependencies.dart';
import 'package:login_signup/features/auth/presentation/bindings/session_binding.dart';
import 'package:login_signup/features/breb/breb_dependencies.dart';
import 'package:login_signup/features/clients/clients_dependencies.dart';
import 'package:login_signup/features/employees/employees_dependencies.dart';
import 'package:login_signup/features/payments/payments_dependencies.dart';
import 'package:login_signup/features/statistics/statistics_dependencies.dart';
import 'package:login_signup/features/subscriptions/subscriptions_dependencies.dart';
import 'package:login_signup/features/services/services_dependencies.dart';
import 'package:login_signup/features/notifications/notifications_dependencies.dart';
import 'package:login_signup/features/reminders/reminders_dependencies.dart';
import 'package:login_signup/features/settings/settings_dependencies.dart';
import 'package:login_signup/features/theme/theme_dependencies.dart';
import 'package:login_signup/core/utils/app_logger.dart';

class DependencyInjection {
  static Future<void> init() async {
    try {
      // EnvConfig se inicializa antes, en main().
      await _initCore();
      await _initFeatures();
      _initThemeController(); // Añadimos la inicialización del controlador de temas
    } catch (e) {
      AppLogger.error('Error initializing dependencies', e);
      rethrow;
    }
  }

  static Future<void> _initCore() async {
    try {
      // macOS (7.04-1): el keychain de "data protection" exige firmar con un
      // equipo y el entitlement keychain-access-groups; sin ellos (debug sin
      // firma) da -34018 y la app no arranca. El keychain clásico (login) no
      // los necesita. iOS y Android no cambian.
      Get.put<FlutterSecureStorage>(
          const FlutterSecureStorage(
              mOptions: MacOsOptions(useDataProtectionKeyChain: false)),
          permanent: true);

      // Sesión (3.02): TokenStore es el único dueño del token; LocalStorage
      // delega en él. SessionService es la entrada de presentation.
      final tokenStore = SecureTokenStore(Get.find<FlutterSecureStorage>());
      Get.put<TokenStore>(tokenStore, permanent: true);
      Get.put<SessionRepository>(SessionRepository(tokenStore),
          permanent: true);
      Get.put<SessionService>(
        SessionService(
          tokenStore: tokenStore,
          repository: Get.find<SessionRepository>(),
          // Última zona del negocio (D-15); el lector de `/auth/me` lo conecta
          // `AuthDependencies`.
          timeZoneStore: SecureTimeZoneStore(Get.find<FlutterSecureStorage>()),
        ),
        permanent: true,
      );

      final localStorage = LocalStorage(Get.find<FlutterSecureStorage>(),
          tokenStore: tokenStore);
      await localStorage.init();
      Get.put<LocalStorage>(localStorage, permanent: true);

      // Único Dio de la app (5.01): Get.find<Dio>(tag: apiClientTag).
      // Un 401 con token → SessionService.handleSessionExpired, que borra el
      // token y llama a `SessionService.onSessionExpired` (lo asigna presentation).
      Get.put<Dio>(
        buildApiClient(
          baseUrl: EnvConfig.apiUrl,
          tokenStore: tokenStore,
          onSessionExpired: Get.find<SessionService>().handleSessionExpired,
        ),
        tag: apiClientTag,
        permanent: true,
      );

      _initOffline();
      _initPush();

      AppLogger.debug('Core dependencies initialized successfully');
    } catch (e) {
      AppLogger.error('Error initializing core dependencies', e);
      rethrow;
    }
  }

  /// Sin conexión (10.02, D-18): base local por usuario, motor de
  /// sincronización y el almacén que usan los repositorios. Cada feature
  /// registra su `SyncEntityHandler` en el motor.
  static void _initOffline() {
    final session = Get.find<SessionService>();
    final databases = LocalDatabaseHolder(
        currentUserId: () async => (await session.current())?.userId);
    final engine = SyncEngine(
      databases: databases,
      api: DioSyncApi(Get.find<Dio>(tag: apiClientTag)),
    );
    Get.put<LocalDatabaseHolder>(databases, permanent: true);
    Get.put<SyncEngine>(engine, permanent: true);
    Get.put<OfflineStore>(
      OfflineStore(databases: databases, onWrite: engine.requestSync),
      permanent: true,
    );
    // Al iniciar sesión (o el auto-login) sincroniza ya; luego, periódico.
    session.onSessionReady = () => engine.requestSync(immediate: true);
    engine.start();
  }

  /// Avisos push de pagos Bre-B (D.11c): este equipo se registra en el
  /// servidor al iniciar sesión (y en el auto-login), se confirma cada cierto
  /// tiempo con la app abierta y se da de baja al cerrar sesión, antes de
  /// borrar el token. Va después de `_initOffline` (encadena su
  /// `onSessionReady`).
  static void _initPush() {
    final session = Get.find<SessionService>();
    PushNotificationService.api =
        PushTokenApi(Get.find<Dio>(tag: apiClientTag));
    final onReady = session.onSessionReady;
    session.onSessionReady = () {
      onReady?.call();
      PushNotificationService.registerToken().ignore();
      PushNotificationService.startKeepAlive();
    };
    session.onSessionEnding = PushNotificationService.unregisterToken;
    session.onSessionEnded = PushNotificationService.forgetRegistration;
    // Pago confirmado por push: la cita y su pago bajan ya (el cobro en
    // pantalla deja de consultar el estado en cuanto llega el aviso).
    PushNotificationService.paymentAlerts.listen((_) =>
        Get.find<SyncEngine>().requestSync(immediate: true));
    // Navegador con la app visible: no hay notificación del sistema (el
    // service worker no muestra nada), así que el pago se avisa en pantalla.
    if (kIsWeb) {
      PushNotificationService.paymentAlerts.listen((alert) => AppSnackbar.show(
            AppTone.success,
            alert.body,
            title: alert.title,
            duration: const Duration(seconds: 6),
          ));
    }
  }

  static Future<void> _initFeatures() async {
    try {
      if (!Get.isRegistered<Dio>(tag: apiClientTag)) {
        throw Exception('Core dependencies not initialized');
      }

      AuthDependencies.init();
      SessionBinding.register();
      ServicesDependencies.init();
      ClientsDependencies.init();
      AppointmentsDependencies.init();
      EmployeesDependencies.init();
      PaymentsDependencies.init();
      StatisticsDependencies.init();
      SubscriptionsDependencies.init();
      SettingsDependencies.init();
      NotificationsDependencies.init();
      RemindersDependencies.init();
      BrebDependencies.init();
      // D-22: antes de ThemeController (_initThemeController).
      ThemeDependencies.init();

      AppLogger.debug('Features initialized successfully');
    } catch (e) {
      AppLogger.error('Error initializing features', e);
      rethrow;
    }
  }

  // Añadir este método para inicializar el ThemeController
  static void _initThemeController() {
    try {
      if (!Get.isRegistered<ThemeController>()) {
        Get.put<ThemeController>(ThemeController(), permanent: true);
        AppLogger.debug('Theme controller initialized successfully');
      }
    } catch (e) {
      AppLogger.error('Error initializing theme controller', e);
      rethrow;
    }
  }
}
