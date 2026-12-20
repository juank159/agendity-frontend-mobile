import 'package:flutter_test/flutter_test.dart';
import 'package:login_signup/core/services/payment_alert_rules.dart';

/// Lo propio de Agendity sobre las reglas copiadas de Menú Plat: el aviso ya
/// leído (`PaymentAlert`) y a qué cita corresponde.
void main() {
  group('paymentTargetId', () {
    test('el cuerpo de Menú Plat (order_id) y el propio (appointment_id)', () {
      expect(paymentTargetId({'order_id': 'cita-1'}), 'cita-1');
      expect(paymentTargetId({'appointment_id': 'cita-2'}), 'cita-2');
      expect(
          paymentTargetId({'appointment_id': 'cita-2', 'order_id': 'cita-1'}),
          'cita-2');
    });

    test('ausente o vacío → cadena vacía', () {
      expect(paymentTargetId({}), '');
      expect(paymentTargetId({'order_id': '  ', 'appointment_id': null}), '');
    });
  });

  test('isPaymentConfirmed: solo el tipo de pago confirmado', () {
    expect(isPaymentConfirmed({'type': kPaymentConfirmedType}), isTrue);
    expect(isPaymentConfirmed({'type': kPaymentVoiceType}), isFalse);
    expect(isPaymentConfirmed({}), isFalse);
  });

  group('PaymentAlert.fromData', () {
    test('pago de un cobro abierto', () {
      final alert = PaymentAlert.fromData({
        'type': kPaymentConfirmedType,
        'order_id': 'cita-1',
        'payer_name': ' Ana Ruiz ',
        'amount': '50000.00',
        'bank': 'Nequi',
        'voice': 'Recibiste 50000 pesos',
      });
      expect(alert.targetId, 'cita-1');
      expect(alert.payerName, 'Ana Ruiz');
      expect(alert.amount, 50000);
      expect(alert.title, contains('Nequi'));
      expect(alert.body, '\$50.000 · Ana Ruiz');
      expect(alert.voice, 'Recibiste 50000 pesos');
    });

    test('"que suene todo pago" sin cobro abierto ni voz del servidor', () {
      final alert = PaymentAlert.fromData(
          {'type': kPaymentConfirmedType, 'amount': 12000});
      expect(alert.targetId, '');
      expect(alert.payerName, '');
      expect(alert.amount, 12000);
      expect(alert.voice, paymentVoiceText(12000));
      expect(alert.body, '\$12.000');
    });

    test('sin monto válido: sin voz ni monto', () {
      final alert =
          PaymentAlert.fromData({'type': kPaymentConfirmedType, 'amount': 'x'});
      expect(alert.amount, isNull);
      expect(alert.voice, '');
    });
  });
}
