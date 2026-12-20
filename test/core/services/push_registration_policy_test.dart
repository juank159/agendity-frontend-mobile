import 'package:flutter_test/flutter_test.dart';
import 'package:login_signup/core/services/push_registration_policy.dart';

void main() {
  final now = DateTime(2026, 12, 13, 10);

  test('nunca registrado: se registra ya', () {
    expect(shouldRegisterPush(now: now, lastOk: null), isTrue);
  });

  test('registrado hace poco: no se repite (se llama cada minuto)', () {
    expect(
      shouldRegisterPush(now: now, lastOk: now.subtract(const Duration(minutes: 5))),
      isFalse,
    );
  });

  test('pasados 30 minutos se confirma otra vez', () {
    expect(
      shouldRegisterPush(now: now, lastOk: now.subtract(const Duration(minutes: 30))),
      isTrue,
    );
  });

  test('inicio de sesión, cambio de sede o token nuevo: siempre', () {
    expect(
      shouldRegisterPush(now: now, lastOk: now.subtract(const Duration(seconds: 1)), force: true),
      isTrue,
    );
  });

  test('si falla se reintenta 3 veces y luego espera a la revisión periódica', () {
    expect(pushRetryDelay(0), const Duration(seconds: 20));
    expect(pushRetryDelay(1), const Duration(minutes: 1));
    expect(pushRetryDelay(2), const Duration(minutes: 5));
    expect(pushRetryDelay(3), isNull);
  });
}
