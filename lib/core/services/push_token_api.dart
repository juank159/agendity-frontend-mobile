import 'package:dio/dio.dart';

/// Registro de este equipo en el servidor para recibir avisos push (FCM).
///
/// **Único** sitio con las rutas y los cuerpos (réplica de Menú Plat; el
/// backend los implementa en D.11b): si el servidor los cambia, se cambian
/// solo aquí.
class PushTokenApi {
  /// `POST` `{token, platform}` con `platform` = `android` | `ios` | `web`.
  static const registerPath = '/notifications/register-token';

  /// `DELETE` `{token}`.
  static const unregisterPath = '/notifications/device-token';

  final Dio _dio;

  /// El Dio `api` de la app (pone el token de la sesión).
  PushTokenApi(this._dio);

  static Map<String, dynamic> registerBody(String token, String platform) =>
      {'token': token, 'platform': platform};

  static Map<String, dynamic> unregisterBody(String token) => {'token': token};

  Future<void> register({required String token, required String platform}) =>
      _dio.post<void>(registerPath, data: registerBody(token, platform));

  Future<void> unregister(String token) =>
      _dio.delete<void>(unregisterPath, data: unregisterBody(token));
}
