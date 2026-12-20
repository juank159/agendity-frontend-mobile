import 'package:flutter_dotenv/flutter_dotenv.dart';

class EnvConfig {
  static Future<void> init() async {
    await dotenv.load(fileName: ".env");
  }

  /// `--dart-define=API_URL=…` (pruebas contra otro backend sin tocar
  /// `.env`); vacío = el de `.env`.
  static const _definedApiUrl = String.fromEnvironment('API_URL');

  static String get apiUrl {
    if (_definedApiUrl.isNotEmpty) return _definedApiUrl;
    final url = dotenv.env['API_URL'];
    if (url == null || url.isEmpty) {
      throw Exception('API_URL not found in environment variables');
    }
    return url;
  }

  static String get apiVersion {
    return dotenv.env['API_VERSION'] ?? 'v1';
  }

  static Duration get connectionTimeout {
    final timeout = dotenv.env['CONNECTION_TIMEOUT'];
    return Duration(seconds: int.parse(timeout ?? '5'));
  }

  static Duration get receiveTimeout {
    final timeout = dotenv.env['RECEIVE_TIMEOUT'];
    return Duration(seconds: int.parse(timeout ?? '3'));
  }

  // --- Baudity Ops (reporte central de errores) ---
  // Igual que API_URL: `--dart-define` gana sobre `.env`. Vacíos = reporter
  // desactivado (no son obligatorios, no van en `validateEnv`).
  static const _definedOpsUrl = String.fromEnvironment('OPS_URL');
  static const _definedOpsKey = String.fromEnvironment('OPS_KEY');
  static const _definedOpsRelease = String.fromEnvironment('OPS_RELEASE');

  static String get opsUrl => _definedOpsUrl.isNotEmpty
      ? _definedOpsUrl
      : (dotenv.env['OPS_URL'] ?? '');

  static String get opsKey => _definedOpsKey.isNotEmpty
      ? _definedOpsKey
      : (dotenv.env['OPS_KEY'] ?? '');

  /// Versión desplegada (opcional); `null` si no se definió.
  static String? get opsRelease {
    final value = _definedOpsRelease.isNotEmpty
        ? _definedOpsRelease
        : (dotenv.env['OPS_RELEASE'] ?? '');
    return value.isEmpty ? null : value;
  }

  /// Clave pública de push web de Firebase (VAPID, "Certificados push web").
  /// Solo por `--dart-define=FIREBASE_VAPID_KEY=…` (la pone el `Dockerfile`
  /// de la PWA). Vacía = avisos web apagados, sin errores (D.11c).
  static const firebaseVapidKey = String.fromEnvironment('FIREBASE_VAPID_KEY');

  static void validateEnv() {
    final requiredVars = ['API_URL'];
    final missingVars = requiredVars
        .where((var_) => dotenv.env[var_] == null || dotenv.env[var_]!.isEmpty)
        .toList();

    if (missingVars.isNotEmpty) {
      throw Exception(
          'Missing required environment variables: ${missingVars.join(', ')}');
    }
  }
}
