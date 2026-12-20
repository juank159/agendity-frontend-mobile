import 'package:flutter_test/flutter_test.dart';
import 'package:login_signup/core/utils/business_time_zone.dart';
import 'package:login_signup/features/breb/data/models/breb_models.dart';
import 'package:login_signup/features/breb/domain/entities/breb_charge.dart';
import 'package:login_signup/features/breb/domain/entities/breb_received_email.dart';

/// Respuestas del backend (`src/breb/breb.service.ts`). Las exportan también
/// los tests del repositorio.
Map<String, dynamic> backendCharge({
  Object? amount = 49997,
  Object? requestedAmount = 50000,
}) =>
    {
      'chargeId': 'c0a8-charge',
      'amount': amount,
      'requestedAmount': requestedAmount,
      'llaves': [
        {
          'id': 'k1',
          'label': 'Nequi',
          'llave': '@milocal',
          'qrPayload': '000201010212…6304ABCD',
        },
        {'id': 'k2', 'label': 'Bancolombia', 'llave': '3001234567', 'qrPayload': null},
      ],
      'expiresAt': '2026-12-20T10:15:00.000-05:00',
    };

const backendUnassigned = [
  {
    'id': 'e1',
    'amount': 50000,
    'payerName': 'ANA RUIZ',
    'bankLabel': 'Nequi',
    'reference': 'M123',
    'receivedAt': '2026-12-20T09:58:00.000-05:00',
  },
  {
    'id': 'e2',
    'amount': 12000.5,
    'payerName': null,
    'bankLabel': null,
    'reference': null,
    'receivedAt': '2026-12-20T09:40:00.000-05:00',
  },
];

Map<String, dynamic> backendEmail({
  String reason = 'no_pending_match',
  String body = 'Recibiste \$50.000 de ANA RUIZ',
  Object? rawAmount = '50000.00',
}) =>
    {
      'id': 'e1',
      'tenant_id': 't1',
      'raw_amount': rawAmount,
      'raw_reference': 'M123',
      'raw_payer_name': 'ANA RUIZ',
      'raw_body': body,
      'reason': reason,
      'bank_label': 'Nequi',
      'llave': '@milocal',
      'resolved_charge_id': null,
      'resolved_at': null,
      'created_at': '2026-12-20T09:58:00.000-05:00',
    };

void main() {
  setUp(() => BusinessTimeZone.use('America/Bogota'));
  tearDown(BusinessTimeZone.reset);

  group('BrebChargeModel', () {
    test('cobro con llaves, QR y vencimiento como instante UTC', () {
      final charge = BrebChargeModel.fromJson(backendCharge(), requested: 50000);
      expect(charge.id, 'c0a8-charge');
      expect(charge.amount, 49997);
      expect(charge.requestedAmount, 50000);
      expect(charge.adjustment, 3);
      expect(charge.keys, const [
        BrebChargeKey(
            id: 'k1',
            label: 'Nequi',
            llave: '@milocal',
            qrPayload: '000201010212…6304ABCD'),
        BrebChargeKey(id: 'k2', label: 'Bancolombia', llave: '3001234567'),
      ]);
      expect(charge.keys.first.hasQr, isTrue);
      expect(charge.keys.last.hasQr, isFalse);
      expect(charge.expiresAt, DateTime.utc(2026, 12, 20, 15, 15));
      expect(charge.expiresAt!.isUtc, isTrue);
    });

    test('montos como texto (decimales de Postgres)', () {
      final charge = BrebChargeModel.fromJson(
          backendCharge(amount: '49997.00', requestedAmount: '50000.00'),
          requested: 1);
      expect(charge.amount, 49997);
      expect(charge.requestedAmount, 50000);
    });

    test('sin montos se cobra lo pedido y no hay ajuste', () {
      final charge = BrebChargeModel.fromJson(
          {'chargeId': 'c1', 'llaves': null, 'expiresAt': 'mañana'},
          requested: 30000);
      expect(charge.amount, 30000);
      expect(charge.requestedAmount, 30000);
      expect(charge.adjustment, 0);
      expect(charge.keys, isEmpty);
      expect(charge.expiresAt, isNull);
    });

    test('una llave sin texto se descarta; sin nombre se llama "Llave"', () {
      final charge = BrebChargeModel.fromJson({
        'chargeId': 'c1',
        'llaves': [
          {'id': 'k1', 'label': '', 'llave': '@a'},
          {'id': 'k2', 'label': 'Vacía', 'llave': ' '},
          'basura',
        ],
      }, requested: 1);
      expect(charge.keys.single.label, 'Llave');
      expect(charge.keys.single.llave, '@a');
    });

    test('sin chargeId → FormatException', () {
      for (final json in [null, <String, dynamic>{}, {'chargeId': ' '}]) {
        expect(() => BrebChargeModel.fromJson(json, requested: 1),
            throwsFormatException);
      }
    });

    test('secondsLeft: cuenta atrás contra el reloj del equipo', () {
      final charge = BrebChargeModel.fromJson(backendCharge(), requested: 50000);
      expect(charge.secondsLeft(DateTime.utc(2026, 12, 20, 15, 14, 30)), 30);
      expect(charge.secondsLeft(DateTime.utc(2026, 12, 20, 15, 16)), 0);
      expect(
          const BrebCharge(id: 'c', amount: 1, requestedAmount: 1)
              .secondsLeft(DateTime.utc(2026)),
          0);
    });
  });

  group('BrebChargeStateModel', () {
    test('los cuatro estados', () {
      for (final status in BrebChargeStatus.values) {
        expect(
            BrebChargeStateModel.fromJson({'status': status.apiValue}).status,
            status);
      }
      expect(BrebChargeStatus.matched.isPaid, isTrue);
      expect(BrebChargeStatus.expired.isOver, isTrue);
      expect(BrebChargeStatus.cancelled.isOver, isTrue);
      expect(BrebChargeStatus.pending.isOver, isFalse);
    });

    test('pagado con el nombre de quien pagó', () {
      final state = BrebChargeStateModel.fromJson({
        'status': 'matched',
        'payerName': 'ANA RUIZ',
        'expiresAt': '2026-12-20T15:15:00.000Z',
      });
      expect(
          state,
          BrebChargeState(
              status: BrebChargeStatus.matched,
              payerName: 'ANA RUIZ',
              expiresAt: DateTime.utc(2026, 12, 20, 15, 15)));
    });

    test('estado desconocido o ausente = seguir esperando', () {
      for (final json in [null, <String, dynamic>{}, {'status': 'matching'}]) {
        final state = BrebChargeStateModel.fromJson(json);
        expect(state.status, BrebChargeStatus.pending);
        expect(state.payerName, '');
      }
    });
  });

  test('BrebReceivedPaymentModel: lista, nulos y hora del negocio', () {
    final payments = BrebReceivedPaymentModel.listFromJson([
      ...backendUnassigned,
      {'amount': 1},
      'basura',
    ]);
    expect(payments, hasLength(2));
    expect(payments.first.id, 'e1');
    expect(payments.first.amount, 50000);
    expect(payments.first.payerName, 'ANA RUIZ');
    expect(payments.first.bankLabel, 'Nequi');
    expect(payments.first.reference, 'M123');
    expect(payments.first.receivedAt, DateTime(2026, 12, 20, 9, 58));
    expect(payments.last.amount, 12000.5);
    expect(payments.last.payerName, isNull);
    expect(BrebReceivedPaymentModel.listFromJson(null), isEmpty);
  });

  test('la hora de un pago recibido sale en la zona del negocio', () {
    BusinessTimeZone.use('America/Caracas');
    expect(
        BrebReceivedPaymentModel.listFromJson(backendUnassigned)
            .first
            .receivedAt,
        DateTime(2026, 12, 20, 10, 58));
  });

  test('BrebInboundAddressModel', () {
    final address = BrebInboundAddressModel.fromJson(
        {'email': 'pagos-ag0a1b2c3d4e5f@pagos.test', 'slug': 'ag0a1b2c3d4e5f'});
    expect(address.email, 'pagos-ag0a1b2c3d4e5f@pagos.test');
    expect(address.slug, 'ag0a1b2c3d4e5f');
    expect(() => BrebInboundAddressModel.fromJson({'slug': 'x'}),
        throwsFormatException);
  });

  group('BrebReceivedEmailModel', () {
    test('fila de breb_unmatched_emails', () {
      final email = BrebReceivedEmailModel.fromJson(backendEmail());
      expect(email.id, 'e1');
      expect(email.reason, BrebEmailReason.noPendingMatch);
      expect(email.reason!.isAssignable, isTrue);
      expect(email.amount, 50000);
      expect(email.reference, 'M123');
      expect(email.payerName, 'ANA RUIZ');
      expect(email.bankLabel, 'Nequi');
      expect(email.llave, '@milocal');
      expect(email.isResolved, isFalse);
      expect(email.createdAt, DateTime(2026, 12, 20, 9, 58));
      expect(email.body, 'Recibiste \$50.000 de ANA RUIZ');
      expect(email.diagnostic, '');
      expect(email.isUnverified, isFalse);
    });

    test('sin monto (no era un pago) y motivo que la app no conoce', () {
      final email = BrebReceivedEmailModel.fromJson(
          backendEmail(reason: 'motivo_nuevo', rawAmount: null));
      expect(email.amount, isNull);
      expect(email.reason, isNull);
      expect(email.rawReason, 'motivo_nuevo');
    });

    test('todos los motivos del backend; los asignables', () {
      const assignable = {
        'no_pending_match',
        'multiple_matches',
        'registration_failed',
        'already_claimed',
      };
      for (final reason in BrebEmailReason.values) {
        expect(BrebEmailReason.fromApi(reason.apiValue), reason);
        expect(reason.isAssignable, assignable.contains(reason.apiValue),
            reason: reason.apiValue);
      }
    });

    test('el dato técnico del servidor va aparte del correo', () {
      final email = BrebReceivedEmailModel.fromJson(backendEmail(
          reason: 'not_approved',
          body: 'Confirma el reenvío: https://mail.google.com/mail/vf-abc. '
              'O copia https://mail.google.com/mail/vf-abc, gracias\n\n'
              '[DIAGNÓSTICO] remitente SIN VERIFICAR (dkim=fail)'));
      expect(email.body, endsWith('gracias'));
      expect(email.diagnostic, 'remitente SIN VERIFICAR (dkim=fail)');
      expect(email.isUnverified, isTrue);
      expect(email.links, ['https://mail.google.com/mail/vf-abc']);
    });

    test('lista: ignora lo que no es un objeto', () {
      expect(
          BrebReceivedEmailModel.listFromJson([backendEmail(), 3]), hasLength(1));
      expect(BrebReceivedEmailModel.listFromJson(null), isEmpty);
    });
  });
}
