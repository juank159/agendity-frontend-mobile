import 'dart:async';

import 'push_registration_policy.dart';

/// Cuándo y cuántas veces se registra este equipo para recibir avisos: la
/// lógica de `PushNotificationService._register` de Menú Plat, separada del
/// plugin de Firebase para poder probarla
/// (`test/core/services/push_registrar_test.dart`).
///
/// - Una sola petición a la vez: quien llega mientras hay una en curso
///   espera a esa.
/// - `force` (inicio de sesión, token nuevo) registra siempre; sin `force`
///   solo si hace rato no se confirma (`shouldRegisterPush`).
/// - Si falla, se reintenta sola con las esperas de `pushRetryDelay`.
class PushRegistrar {
  /// `true` registrado, `false` falló (se reintenta), `null` no aplica (sin
  /// permiso, plataforma sin avisos, sin sesión).
  final Future<bool?> Function() _attempt;
  final DateTime Function() _now;
  final Duration? Function(int attempt) _retryDelay;

  DateTime? _lastOk;
  Timer? _retry;
  Future<void>? _inFlight;

  PushRegistrar({
    required Future<bool?> Function() attempt,
    DateTime Function() now = DateTime.now,
    Duration? Function(int attempt) retryDelay = pushRetryDelay,
  })  : _attempt = attempt,
        _now = now,
        _retryDelay = retryDelay;

  /// Última vez que el registro salió bien (`null` = nunca o tras [forget]).
  DateTime? get lastOk => _lastOk;

  bool get hasPendingRetry => _retry != null;

  Future<void> register({required bool force, int attempt = 0}) {
    if (!shouldRegisterPush(now: _now(), lastOk: _lastOk, force: force)) {
      return Future.value();
    }
    final running = _inFlight;
    if (running != null) return running;
    final f = _registerOnce(attempt);
    _inFlight = f;
    return f.whenComplete(() => _inFlight = null);
  }

  Future<void> _registerOnce(int attempt) async {
    bool? ok;
    try {
      ok = await _attempt();
    } catch (_) {
      ok = false;
    }
    _retry?.cancel();
    _retry = null;
    if (ok == null) return; // este equipo no recibe avisos
    if (ok) {
      _lastOk = _now();
      return;
    }
    final wait = _retryDelay(attempt);
    if (wait == null) return;
    _retry = Timer(wait, () {
      _retry = null;
      register(force: true, attempt: attempt + 1).ignore();
    });
  }

  /// Al cerrar sesión: nada pendiente vuelve a registrar el equipo.
  void forget() {
    _retry?.cancel();
    _retry = null;
    _lastOk = null;
  }
}
