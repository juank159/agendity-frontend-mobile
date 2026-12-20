/// Reglas del aviso de PAGO (Bre-B), sin Flutter ni GetX para poder
/// probarlas solas (ver `test/core/services/payment_alert_rules_test.dart`).
///
/// Copia de Menú Plat (D.11c): mismos tipos de mensaje, canal, sonido y
/// frases. Lo único propio es [paymentTargetId] (aquí se cobra una cita).
library;

/// Canal Android de los pagos: sonido de caja registradora
/// (`res/raw/caja_registradora.wav`) y SIN vibración. Lo crea
/// `MainApplication.kt` al arrancar el proceso (antes de que exista Flutter,
/// para que el sistema lo encuentre con la app cerrada). Android fija sonido
/// y vibración la primera vez que crea un canal: para cambiarlos hay que
/// subir la versión del id (`breb_payments_v2`), aquí, en Kotlin y en el
/// servidor (el que envía los avisos, D.11b).
const String kPaymentChannelId = 'breb_payments_v1';
const String kPaymentChannelName = 'Pagos Bre-B';
const String kPaymentChannelDescription =
    'Avisos de pagos recibidos por Bre-B: suena una caja registradora y se dice el monto.';
const String kPaymentSoundRaw = 'caja_registradora';

/// Tipos de mensaje push del pago.
const String kPaymentConfirmedType = 'breb_payment_confirmed';

/// Mensaje SOLO de datos que existe para hablar con la app cerrada, en
/// segundo plano o el celular bloqueado (Android solo despierta a la app
/// con mensajes sin bloque `notification`). Con la app abierta se ignora:
/// la voz ya la dice `breb_payment_confirmed`.
const String kPaymentVoiceType = 'breb_payment_voice';

/// Lo que se está cobrando según el aviso: el id de la cita. El servidor de
/// Agendity replica el cuerpo de Menú Plat, donde ese dato va en `order_id`;
/// se acepta también `appointment_id`. Cadena vacía = no viene.
String paymentTargetId(Map<String, dynamic> data) {
  for (final key in const ['appointment_id', 'order_id']) {
    final value = '${data[key] ?? ''}'.trim();
    if (value.isNotEmpty) return value;
  }
  return '';
}

/// Espera antes de hablar, para que primero suene la caja y la voz no se
/// monte encima del sonido de la notificación.
const Duration kVoiceDelayAfterSound = Duration(milliseconds: 1300);

/// Monto entero en pesos a partir de lo que manda el servidor ("50000",
/// "50000.0", "$50.000"). Devuelve null si no hay un monto válido.
int? parsePesos(String? raw) {
  if (raw == null) return null;
  final s = raw.trim();
  if (s.isEmpty) return null;
  // "50.000" / "1.250.000" son miles a la colombiana, no decimales.
  final thousands = RegExp(r'^\$?\s?\d{1,3}(\.\d{3})+$').hasMatch(s);
  final asNum = thousands ? null : num.tryParse(s);
  if (asNum != null) return asNum.isFinite && asNum > 0 ? asNum.round() : null;
  final digits = s.split(RegExp(r'[,]')).first.replaceAll(RegExp(r'[^0-9]'), '');
  final n = int.tryParse(digits);
  return n != null && n > 0 ? n : null;
}

/// 50000 -> "50.000" (separador de miles de Colombia).
String formatPesos(int amount) {
  final s = amount.abs().toString();
  final out = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) out.write('.');
    out.write(s[i]);
  }
  return amount < 0 ? '-$out' : out.toString();
}

/// Lo que dice la voz: «Recibiste 50000 pesos».
///
/// El monto va en cifras SIN puntos a propósito: el motor de voz en
/// español lo pronuncia "cincuenta mil" en cualquier equipo (así lo hace La
/// Bomba en producción). Con "50.000" algunos motores o voces de respaldo
/// dicen "cincuenta punto cero cero cero". Lo visible (la notificación) sí
/// lleva el formato `$50.000`.
String paymentVoiceText(int amount) => 'Recibiste $amount pesos';

/// La frase a decir para un mensaje de pago: la que manda el servidor
/// (`voice`) o, si viene de un servidor viejo, armada con el monto.
/// Cadena vacía = no hay nada que decir.
String paymentVoiceFromData(Map<String, dynamic> data) {
  final voice = '${data['voice'] ?? ''}'.trim();
  if (voice.isNotEmpty) return voice;
  final amount = parsePesos(data['amount']?.toString());
  return amount == null ? '' : paymentVoiceText(amount);
}

/// Título y texto de la notificación visible de un pago (app abierta).
({String title, String body}) paymentNotificationText(
    Map<String, dynamic> data) {
  final bank = '${data['bank'] ?? ''}'.trim();
  final payer = '${data['payer_name'] ?? ''}'.trim();
  final amount = parsePesos(data['amount']?.toString());
  final money = amount == null ? '' : '\$${formatPesos(amount)}';
  final title =
      bank.isNotEmpty ? '💰 Pago recibido — $bank' : '💰 Pago Bre-B recibido';
  final body = [money, payer].where((s) => s.isNotEmpty).join(' · ');
  return (title: title, body: body);
}

/// ¿Es el aviso de un pago Bre-B confirmado?
bool isPaymentConfirmed(Map<String, dynamic> data) =>
    data['type'] == kPaymentConfirmedType;

/// Un pago Bre-B que llegó con la app abierta, ya leído del mensaje push.
/// `PushNotificationService.paymentAlerts` lo entrega a quien esté cobrando
/// (para marcar el cobro como pagado sin esperar la consulta de 3 s) y a
/// quien lo muestre en pantalla.
class PaymentAlert {
  /// Cita cobrada ([paymentTargetId]); vacío si el aviso no la trae (p. ej.
  /// "que suene todo pago" sin un cobro abierto).
  final String targetId;
  final String payerName;

  /// Monto en pesos, o `null` si el aviso no trae uno válido.
  final int? amount;
  final String title;
  final String body;

  /// Frase para decir en voz alta; vacía = nada que decir.
  final String voice;

  const PaymentAlert({
    required this.targetId,
    required this.payerName,
    required this.amount,
    required this.title,
    required this.body,
    required this.voice,
  });

  factory PaymentAlert.fromData(Map<String, dynamic> data) {
    final text = paymentNotificationText(data);
    return PaymentAlert(
      targetId: paymentTargetId(data),
      payerName: '${data['payer_name'] ?? ''}'.trim(),
      amount: parsePesos(data['amount']?.toString()),
      title: text.title,
      body: text.body,
      voice: paymentVoiceFromData(data),
    );
  }
}
