import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';

import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:login_signup/core/config/env_config.dart';

import 'package:login_signup/core/di/init_dependencies.dart';
import 'package:login_signup/core/ops/ops_reporter.dart';
import 'package:login_signup/core/session/session_repository.dart';
import 'package:login_signup/core/routes/routes.dart';
import 'package:login_signup/core/services/local_time_zone_messenger.dart';
import 'package:login_signup/core/services/push_notification_service.dart';
import 'package:login_signup/shared/controllers/session_controller.dart';
import 'package:login_signup/shared/controllers/theme_controller.dart';
import 'package:login_signup/core/utils/app_logger.dart';

Future<void> main() async {
  try {
    AppBinding.ensureInitialized();

    // Firebase y avisos push de pagos Bre-B (D.11c). En la web no se espera:
    // bajar el SDK de Firebase retrasaría el primer cuadro y, sin conexión,
    // impediría abrir la PWA. Nunca lanza: sin Firebase, la app sigue.
    if (kIsWeb) {
      PushNotificationService.init().ignore();
    } else {
      await PushNotificationService.init();
    }

    await EnvConfig.init();
    EnvConfig.validateEnv();
    await initializeDateFormatting('es', null);
    await DependencyInjection.init();
    _initOpsReporter();
    _registerFontLicense();

    AppLogger.debug('Rutas registradas: ${GetRoutes.routes.length}');

    runApp(const MyApp());
    // Permiso de avisos (Android/iOS) sin bloquear el primer cuadro.
    PushNotificationService.requestPermissionAfterStart().ignore();
  } catch (e) {
    AppLogger.error('Error inicializando la aplicación', e);
    rethrow;
  }
}

/// Baudity Ops: reporta a la Ops API los errores no capturados (Flutter y
/// plataforma). Sin OPS_URL/OPS_KEY queda desactivado. El tenant y el usuario
/// salen de la sesión actual; los getters nunca lanzan (antes del login, o si
/// `SessionController` aún no está registrado, devuelven `null`).
void _initOpsReporter() {
  OpsReporter.init(
    url: EnvConfig.opsUrl,
    key: EnvConfig.opsKey,
    environment: kReleaseMode ? 'production' : 'development',
    release: EnvConfig.opsRelease,
    tenantId: () => _currentSession()?.tenantId,
    userId: () => _currentSession()?.userId,
    currentRoute: () => Get.currentRoute,
  );
  // Después de los manejadores propios de la app (hoy no hay): los encadena.
  OpsReporter.installGlobalHandlers();
}

Session? _currentSession() {
  try {
    if (!Get.isRegistered<SessionController>()) return null;
    return Get.find<SessionController>().session.value;
  } catch (_) {
    return null;
  }
}

/// Licencia OFL de Plus Jakarta Sans (assets/fonts) en "Licencias".
void _registerFontLicense() {
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString('assets/fonts/OFL.txt');
    yield LicenseEntryWithLineBreaks(const ['Plus Jakarta Sans'], text);
  });
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return GetX<ThemeController>(
      builder: (controller) {
        return GetMaterialApp(
          title: 'Agendity',
          debugShowCheckedModeBanner: false,
          initialRoute: GetRoutes.splas,
          getPages: GetRoutes.routes,
          unknownRoute: GetRoutes.unknownRoute,

          // Temas por paleta y modo (D-22; tokens en core/config). El alto
          // contraste llega como darkTheme con ThemeMode.dark.
          theme: controller.theme,
          darkTheme: controller.darkTheme,
          themeMode: controller.themeMode,

          // Configuración de localización
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
          ],
          supportedLocales: const [
            Locale('es'),
          ],
          locale: const Locale('es'),

          // D-23: horas en 12 h con a. m./p. m. en toda la app, sea cual sea
          // el ajuste del dispositivo. Las horas visibles salen de
          // `formatClock` (core/utils/formatters.dart) y el selector es
          // `AppTimePicker` (ruedas de 12 h); esto cubre lo que aún dependa
          // del ajuste (p. ej. widgets de Material o de paquetes).
          builder: (context, child) {
            return MediaQuery(
              data: MediaQuery.of(context).copyWith(
                alwaysUse24HourFormat: false,
              ),
              child: child!,
            );
          },

          // Otras configuraciones
          navigatorKey: Get.key,
          onInit: () {
            AppLogger.debug('App inicializada correctamente');
          },

          // Configuración de navegación
          defaultTransition: Transition.fade,
          defaultGlobalState: true,
        );
      },
    );
  }
}
