/// Reglas puras de cuándo volver a registrar este equipo para recibir
/// avisos de pago. Copia de Menú Plat (D.11c).
///
/// Bug real de Menú Plat (2026-12): "a veces dejan de sonar los avisos". El
/// equipo solo se registraba al abrir la app desde cero o al iniciar
/// sesión; si ese registro fallaba (sin red en ese instante) o el servidor
/// lo perdía después, la app seguía abierta días sin volver a intentarlo.
/// Ahora se repite sola: al volver al frente, cada cierto tiempo con la app
/// abierta, y con reintentos si falla.
library;

/// Con la app abierta, cada cuánto se confirma el registro.
const Duration kPushReRegisterEvery = Duration(minutes: 30);

/// Esperas entre reintentos cuando el registro falla.
const List<Duration> kPushRetryDelays = [
  Duration(seconds: 20),
  Duration(minutes: 1),
  Duration(minutes: 5),
];

/// ¿Toca registrar ahora? Siempre si nunca salió bien ([lastOk] nulo) o si
/// se pide a la fuerza (inicio de sesión, token nuevo).
bool shouldRegisterPush({
  required DateTime now,
  required DateTime? lastOk,
  bool force = false,
}) {
  if (force || lastOk == null) return true;
  return now.difference(lastOk) >= kPushReRegisterEvery;
}

/// Espera antes del reintento número [attempt] (0 = primero); `null` = no
/// reintentar más (lo hará la siguiente revisión periódica).
Duration? pushRetryDelay(int attempt) =>
    attempt >= 0 && attempt < kPushRetryDelays.length ? kPushRetryDelays[attempt] : null;
