import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:login_signup/core/session/session_repository.dart';
import 'package:login_signup/core/session/session_service.dart';

import 'jwt_helper.dart';
import 'memory_token_store.dart';

/// D.11c: `onSessionEnding` (antes de borrar el token: baja del equipo de
/// los avisos push) y `onSessionEnded`.
void main() {
  final now = DateTime.utc(2026, 12, 20, 12);
  late MemoryTokenStore store;
  late SessionService service;
  late List<String> events;

  final token = fakeJwt({
    'id': 'u1',
    'roles': ['Owner'],
    'exp': epochSeconds(now.add(const Duration(hours: 1))),
  });

  setUp(() {
    store = MemoryTokenStore(token);
    events = [];
    service = SessionService(
      tokenStore: store,
      repository: SessionRepository(store, clock: () => now),
    )
      ..onSessionEnding = () async {
        events.add('ending:${store.token == null ? 'sin token' : 'con token'}');
      }
      ..onSessionEnded = () {
        events.add('ended:${store.token == null ? 'sin token' : 'con token'}');
      };
  });

  test('end: avisa antes de borrar el token y al terminar', () async {
    await service.end();
    expect(store.token, isNull);
    expect(events, ['ending:con token', 'ended:sin token']);
  });

  test('end sin sesión (segunda llamada del logout): no avisa antes', () async {
    await service.end();
    events.clear();
    await service.end();
    expect(events, ['ended:sin token']);
  });

  test('si el aviso previo falla, la sesión se cierra igual', () async {
    service.onSessionEnding = () async => throw StateError('sin red');
    await service.end();
    expect(store.token, isNull);
    expect(events, ['ended:sin token']);
  });

  test('si el aviso previo no termina, la sesión se cierra tras la espera',
      () async {
    service
      ..endingTimeout = const Duration(milliseconds: 30)
      ..onSessionEnding = () => Completer<void>().future;
    await service.end();
    expect(store.token, isNull);
    expect(events, ['ended:sin token']);
  });

  test('sesión expirada: no se avisa antes (el token ya no vale)', () async {
    await service.handleSessionExpired(token);
    expect(store.token, isNull);
    expect(events, ['ended:sin token']);
  });

  test('sesión expirada con un token viejo: nada', () async {
    await service.handleSessionExpired('otro');
    expect(store.token, token);
    expect(events, isEmpty);
  });
}
