import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:login_signup/core/network/api_client.dart';
import 'package:login_signup/core/services/push_token_api.dart';

import '../network/fake_http_client_adapter.dart';
import '../session/memory_token_store.dart';

/// Contrato del registro del equipo (réplica de Menú Plat; backend D.11b).
void main() {
  late FakeHttpClientAdapter adapter;
  late PushTokenApi api;

  setUp(() {
    adapter = FakeHttpClientAdapter((_) => jsonBody(200, {'success': true}));
    api = PushTokenApi(buildApiClient(
      baseUrl: 'http://api.test/api',
      tokenStore: MemoryTokenStore('jwt'),
      httpClientAdapter: adapter,
      retryDelay: (_) => Duration.zero,
      enableLogs: false,
    ));
  });

  Object? bodyOf(RequestOptions request) => request.data is String
      ? jsonDecode(request.data as String)
      : request.data;

  test('registrar: POST /notifications/register-token {token, platform}',
      () async {
    await api.register(token: 'fcm-1', platform: 'web');
    final request = adapter.requests.single;
    expect(request.method, 'POST');
    expect(request.uri.path, '/api/notifications/register-token');
    expect(bodyOf(request), {'token': 'fcm-1', 'platform': 'web'});
    expect(request.headers['Authorization'], 'Bearer jwt');
  });

  test('dar de baja: DELETE /notifications/device-token {token}', () async {
    await api.unregister('fcm-1');
    final request = adapter.requests.single;
    expect(request.method, 'DELETE');
    expect(request.uri.path, '/api/notifications/device-token');
    expect(bodyOf(request), {'token': 'fcm-1'});
  });

  test('un error del servidor llega como DioException (lo decide el servicio)',
      () async {
    adapter.handler = (_) => jsonBody(
        401, {'statusCode': 401, 'code': 'UNAUTHORIZED', 'message': 'x'});
    await expectLater(
        api.register(token: 'fcm-1', platform: 'android'),
        throwsA(isA<DioException>()
            .having((e) => e.response?.statusCode, 'status', 401)));
  });
}
