import 'package:flutter_test/flutter_test.dart';
import 'package:login_signup/core/services/payment_alert_rules.dart';

void main() {
  group('parsePesos', () {
    test('lo que manda el servidor', () {
      expect(parsePesos('50000'), 50000);
      expect(parsePesos('50000.4'), 50000);
      expect(parsePesos(' 1250000 '), 1250000);
    });
    test('montos con formato colombiano', () {
      expect(parsePesos('50.000'), 50000);
      expect(parsePesos('\$1.250.000'), 1250000);
      expect(parsePesos('\$50.000,50'), 50000);
    });
    test('sin monto válido', () {
      expect(parsePesos(null), isNull);
      expect(parsePesos(''), isNull);
      expect(parsePesos('0'), isNull);
      expect(parsePesos('-5'), isNull);
      expect(parsePesos('abc'), isNull);
    });
  });

  test('formatPesos usa punto de miles', () {
    expect(formatPesos(0), '0');
    expect(formatPesos(950), '950');
    expect(formatPesos(1000), '1.000');
    expect(formatPesos(50000), '50.000');
    expect(formatPesos(1250000), '1.250.000');
  });

  group('voz del pago', () {
    test('frase en español con el monto', () {
      expect(paymentVoiceText(50000), 'Recibiste 50000 pesos');
    });
    test('usa la frase del servidor si viene', () {
      expect(
        paymentVoiceFromData({'voice': 'Recibiste 7000 pesos', 'amount': '1'}),
        'Recibiste 7000 pesos',
      );
    });
    test('servidor viejo: la arma con el monto', () {
      expect(paymentVoiceFromData({'amount': '50000', 'bank': 'Nequi'}),
          'Recibiste 50000 pesos');
    });
    test('sin monto no dice nada', () {
      expect(paymentVoiceFromData({'amount': ''}), '');
      expect(paymentVoiceFromData({}), '');
    });
  });

  test('texto visible del pago', () {
    final n = paymentNotificationText(
        {'amount': '50000', 'bank': 'Nequi', 'payer_name': 'Ana'});
    expect(n.title, '💰 Pago recibido — Nequi');
    expect(n.body, '\$50.000 · Ana');
    final sinBanco = paymentNotificationText({'amount': '50000'});
    expect(sinBanco.title, '💰 Pago Bre-B recibido');
    expect(sinBanco.body, '\$50.000');
  });

  test('el canal de pagos es distinto al de pedidos QR', () {
    expect(kPaymentChannelId, isNot('qr_orders_v7'));
    expect(kPaymentSoundRaw, isNot('qr_alert'));
  });
}
