import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:login_signup/core/services/push_registrar.dart';
import 'package:login_signup/core/services/push_registration_policy.dart';

void main() {
  late DateTime now;
  late List<bool?> answers;
  late int attempts;

  PushRegistrar registrar({Duration? Function(int)? retryDelay}) =>
      PushRegistrar(
        attempt: () async {
          attempts++;
          return answers.isEmpty ? true : answers.removeAt(0);
        },
        now: () => now,
        retryDelay: retryDelay ?? (_) => null,
      );

  setUp(() {
    now = DateTime(2026, 12, 20, 10);
    answers = [];
    attempts = 0;
  });

  test('force registra siempre; sin force, solo si hace rato', () async {
    final r = registrar();
    await r.register(force: true);
    expect(attempts, 1);
    expect(r.lastOk, now);

    await r.register(force: false);
    expect(attempts, 1, reason: 'recién registrado: no vuelve al servidor');

    now = now.add(kPushReRegisterEvery);
    await r.register(force: false);
    expect(attempts, 2);

    await r.register(force: true);
    expect(attempts, 3);
  });

  test('nunca registrado: sin force también registra', () async {
    final r = registrar();
    await r.register(force: false);
    expect(attempts, 1);
  });

  test('una sola petición a la vez', () async {
    final gate = Completer<bool?>();
    var calls = 0;
    final r = PushRegistrar(
        attempt: () {
          calls++;
          return gate.future;
        },
        now: () => now);
    final first = r.register(force: true);
    final second = r.register(force: true);
    gate.complete(true);
    await Future.wait([first, second]);
    expect(calls, 1);
  });

  test('null (este equipo no recibe avisos): ni se anota ni se reintenta',
      () async {
    answers = [null];
    final r = registrar(retryDelay: (_) => Duration.zero);
    await r.register(force: true);
    expect(r.lastOk, isNull);
    expect(r.hasPendingRetry, isFalse);
  });

  test('si falla, se reintenta sola con las esperas de la política', () async {
    answers = [false, false, true];
    final asked = <int>[];
    final r = registrar(retryDelay: (attempt) {
      asked.add(attempt);
      return const Duration(milliseconds: 1);
    });
    await r.register(force: true);
    expect(r.hasPendingRetry, isTrue);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(attempts, 3);
    expect(asked, [0, 1]);
    expect(r.lastOk, now);
    expect(r.hasPendingRetry, isFalse);
  });

  test('sin más esperas, deja de reintentar', () async {
    answers = [false, false];
    final r = registrar(
        retryDelay: (attempt) =>
            attempt == 0 ? const Duration(milliseconds: 1) : null);
    await r.register(force: true);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(attempts, 2);
    expect(r.hasPendingRetry, isFalse);
    expect(r.lastOk, isNull);
  });

  test('un intento que lanza cuenta como fallo', () async {
    final r = PushRegistrar(
        attempt: () async => throw StateError('sin red'),
        now: () => now,
        retryDelay: (_) => null);
    await r.register(force: true);
    expect(r.lastOk, isNull);
  });

  test('forget (cerrar sesión): cancela el reintento y olvida el registro',
      () async {
    answers = [false];
    final r = registrar(retryDelay: (_) => const Duration(milliseconds: 20));
    await r.register(force: true);
    expect(r.hasPendingRetry, isTrue);
    r.forget();
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(attempts, 1, reason: 'el reintento no volvió a registrar');

    await r.register(force: true);
    r.forget();
    expect(r.lastOk, isNull);
  });
}
