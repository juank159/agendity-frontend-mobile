import 'package:dartz/dartz.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:login_signup/core/errors/failures.dart';
import 'package:login_signup/core/network/api_client.dart';
import 'package:login_signup/core/usecases/usecase.dart';
import 'package:login_signup/core/utils/business_time_zone.dart';
import 'package:login_signup/features/breb/data/datasources/breb_remote_datasource.dart';
import 'package:login_signup/features/breb/data/repositories/breb_repository_impl.dart';
import 'package:login_signup/features/breb/domain/entities/breb_charge.dart';
import 'package:login_signup/features/breb/domain/failures/breb_failures.dart';
import 'package:login_signup/features/breb/domain/usecases/assign_breb_payment_usecase.dart';
import 'package:login_signup/features/breb/domain/usecases/breb_rules.dart';
import 'package:login_signup/features/breb/domain/usecases/cancel_breb_charge_usecase.dart';
import 'package:login_signup/features/breb/domain/usecases/create_breb_charge_usecase.dart';
import 'package:login_signup/features/breb/domain/usecases/get_breb_charge_status_usecase.dart';
import 'package:login_signup/features/breb/domain/usecases/get_breb_inbound_address_usecase.dart';
import 'package:login_signup/features/breb/domain/usecases/get_recent_breb_emails_usecase.dart';
import 'package:login_signup/features/breb/domain/usecases/get_unassigned_breb_payments_usecase.dart';
import 'package:login_signup/features/breb/domain/usecases/preview_breb_qr_usecase.dart';

import '../../core/network/fake_http_client_adapter.dart';
import '../../core/session/memory_token_store.dart';
import 'breb_models_test.dart';

Failure? leftOf(Either<Failure, Object?> result) =>
    result.fold((f) => f, (_) => null);

T rightOf<T>(Either<Failure, T> result) =>
    result.getOrElse(() => throw StateError('Left: ${leftOf(result)}'));

Map<String, dynamic> backendError(int status, String code, String message,
        [String? reason]) =>
    {
      'statusCode': status,
      'code': code,
      'message': message,
      if (reason != null) 'details': {'reason': reason},
    };

void main() {
  late FakeHttpClientAdapter adapter;
  late BrebRepositoryImpl repository;
  late int paidCalls;

  setUp(() {
    BusinessTimeZone.use('America/Bogota');
    paidCalls = 0;
    adapter = FakeHttpClientAdapter((_) => jsonBody(200, backendCharge()));
    repository = BrebRepositoryImpl(
      BrebRemoteDataSourceImpl(buildApiClient(
          baseUrl: 'http://api.test/api',
          tokenStore: MemoryTokenStore('jwt'),
          httpClientAdapter: adapter,
          retryDelay: (_) => Duration.zero,
          enableLogs: false)),
      onPaid: () => paidCalls++,
    );
  });

  tearDown(BusinessTimeZone.reset);

  group('abrir un cobro (POST /payments/breb/charge)', () {
    test('envía la cita y el monto; devuelve llaves, monto exacto y vencimiento',
        () async {
      final charge = rightOf(await CreateBrebChargeUseCase(repository)(
          const CreateBrebChargeParams(
              appointmentId: ' cita-1 ', amount: 50000)));
      final request = adapter.requests.single;
      expect(request.method, 'POST');
      expect(request.uri.path, '/api/payments/breb/charge');
      expect(request.data, {'appointmentId': 'cita-1', 'amount': 50000.0});
      expect(request.headers['Authorization'], 'Bearer jwt');
      expect(charge.id, 'c0a8-charge');
      expect(charge.amount, 49997);
      expect(charge.adjustment, 3);
      expect(charge.keys, hasLength(2));
      expect(paidCalls, 0);
    });

    test('monto o cita inválidos → failure sin llamar al servidor', () async {
      for (final params in const [
        CreateBrebChargeParams(appointmentId: 'cita-1', amount: 0),
        CreateBrebChargeParams(appointmentId: 'cita-1', amount: -5),
        CreateBrebChargeParams(appointmentId: 'cita-1', amount: 10.005),
        CreateBrebChargeParams(appointmentId: 'cita-1', amount: double.nan),
        CreateBrebChargeParams(appointmentId: '  ', amount: 100),
      ]) {
        expect(leftOf(await CreateBrebChargeUseCase(repository)(params)),
            isA<InvalidBrebDataFailure>(),
            reason: '${params.appointmentId} ${params.amount}');
      }
      expect(adapter.requests, isEmpty);
      expect(BrebRules.checkAmount(10.5), isNull);
      expect(BrebRules.checkAmount(0.01), isNull);
    });

    test('sin conexión → BrebNeedsInternetFailure (cobrar con otro método)',
        () async {
      adapter.handler = connectionError;
      final failure = leftOf(await CreateBrebChargeUseCase(repository)(
          const CreateBrebChargeParams(appointmentId: 'c', amount: 100)));
      expect(failure, isA<BrebNeedsInternetFailure>());
      expect(failure, isA<NetworkFailure>());
      expect(failure!.message, contains('Bre-B necesita internet'));
      expect(adapter.requests, hasLength(1),
          reason: 'un POST no se reintenta');
    });

    test('servidor sin Bre-B (409 CONFLICT + BREB_NOT_CONFIGURED)', () async {
      adapter.handler = (_) => jsonBody(
          409,
          backendError(
              409,
              'CONFLICT',
              'Los pagos con Bre-B no están configurados en el servidor',
              'BREB_NOT_CONFIGURED'));
      final failure = leftOf(await CreateBrebChargeUseCase(repository)(
          const CreateBrebChargeParams(appointmentId: 'c', amount: 100)));
      expect(failure, isA<BrebNotConfiguredFailure>());
      expect(failure, isA<ConflictFailure>());
      expect(failure!.code, ApiErrorCode.conflict);
    });

    test('demasiados cobros parecidos (400 + motivo) conserva el texto',
        () async {
      adapter.handler = (_) => jsonBody(
          400,
          backendError(400, 'BAD_REQUEST', 'Hay demasiados cobros pendientes',
              'BREB_TOO_MANY_SIMILAR_CHARGES'));
      final failure = leftOf(await CreateBrebChargeUseCase(repository)(
          const CreateBrebChargeParams(appointmentId: 'c', amount: 100)));
      expect(
          failure,
          isA<BrebRejectedFailure>().having((f) => f.reason, 'reason',
              BrebErrorReason.tooManySimilarCharges));
      expect(failure!.message, 'Hay demasiados cobros pendientes');
    });

    test('errores de la cita quedan genéricos, con el texto del servidor',
        () async {
      adapter.handler = (_) => jsonBody(
          409,
          backendError(409, 'PAYMENT_ALREADY_EXISTS',
              'La cita ya está pagada'));
      final paid = leftOf(await CreateBrebChargeUseCase(repository)(
          const CreateBrebChargeParams(appointmentId: 'c', amount: 100)));
      expect(paid.runtimeType, ConflictFailure);
      expect(paid!.code, ApiErrorCode.paymentAlreadyExists);

      adapter.handler = (_) => jsonBody(400,
          backendError(400, 'BAD_REQUEST', 'El monto supera el saldo'));
      final over = leftOf(await CreateBrebChargeUseCase(repository)(
          const CreateBrebChargeParams(appointmentId: 'c', amount: 100)));
      expect(over.runtimeType, ValidationFailure);
      expect(over!.message, 'El monto supera el saldo');
    });

    test('Employee (403) → ForbiddenFailure', () async {
      adapter.handler = (_) =>
          jsonBody(403, backendError(403, 'FORBIDDEN', 'Sin permiso'));
      expect(
          leftOf(await CreateBrebChargeUseCase(repository)(
              const CreateBrebChargeParams(appointmentId: 'c', amount: 100))),
          isA<ForbiddenFailure>());
    });

    test('respuesta sin id de cobro → ServerFailure', () async {
      adapter.handler = (_) => jsonBody(200, {'amount': 1});
      expect(
          leftOf(await CreateBrebChargeUseCase(repository)(
              const CreateBrebChargeParams(appointmentId: 'c', amount: 100))),
          isA<ServerFailure>());
    });
  });

  group('estado del cobro (GET /payments/breb/status/:id)', () {
    test('pendiente: no avisa de pago', () async {
      adapter.handler = (_) => jsonBody(200, {
            'status': 'pending',
            'payerName': null,
            'expiresAt': '2026-12-20T15:15:00.000Z',
          });
      final state =
          rightOf(await GetBrebChargeStatusUseCase(repository)(' ch-1 '));
      expect(adapter.requests.single.method, 'GET');
      expect(adapter.requests.single.uri.path,
          '/api/payments/breb/status/ch-1');
      expect(state.status, BrebChargeStatus.pending);
      expect(paidCalls, 0);
    });

    test('pagado: avisa UNA vez por cobro (para sincronizar la cita)',
        () async {
      adapter.handler =
          (_) => jsonBody(200, {'status': 'matched', 'payerName': 'ANA RUIZ'});
      final usecase = GetBrebChargeStatusUseCase(repository);
      final state = rightOf(await usecase('ch-1'));
      expect(state.status.isPaid, isTrue);
      expect(state.payerName, 'ANA RUIZ');
      await usecase('ch-1');
      expect(paidCalls, 1);
      await usecase('ch-2');
      expect(paidCalls, 2);
    });

    test('sin conexión → NetworkFailure (quien consulta lo ignora)',
        () async {
      adapter.handler = connectionError;
      expect(leftOf(await GetBrebChargeStatusUseCase(repository)('ch-1')),
          isA<NetworkFailure>());
    });

    test('cobro de otro negocio (404) → NotFoundFailure', () async {
      adapter.handler = (_) =>
          jsonBody(404, backendError(404, 'NOT_FOUND', 'Cobro no encontrado'));
      expect(leftOf(await GetBrebChargeStatusUseCase(repository)('ch-1')),
          isA<NotFoundFailure>());
    });

    test('sin id → failure sin red', () async {
      expect(leftOf(await GetBrebChargeStatusUseCase(repository)(' ')),
          isA<InvalidBrebDataFailure>());
      expect(adapter.requests, isEmpty);
    });
  });

  test('cancelar (POST /payments/breb/cancel/:id)', () async {
    adapter.handler = (_) => jsonBody(200, {'success': true});
    expect(rightOf(await CancelBrebChargeUseCase(repository)('ch-1')), unit);
    expect(adapter.requests.single.method, 'POST');
    expect(adapter.requests.single.uri.path, '/api/payments/breb/cancel/ch-1');
    expect(leftOf(await CancelBrebChargeUseCase(repository)('')),
        isA<InvalidBrebDataFailure>());
    expect(adapter.requests, hasLength(1));
  });

  test('pagos sin asignar (GET /payments/breb/unassigned)', () async {
    adapter.handler = (_) => jsonBody(200, backendUnassigned);
    final payments =
        rightOf(await GetUnassignedBrebPaymentsUseCase(repository)(NoParams()));
    expect(adapter.requests.single.uri.path, '/api/payments/breb/unassigned');
    expect(payments.map((p) => p.id), ['e1', 'e2']);
  });

  group('asignar a mano (POST /payments/breb/assign)', () {
    test('envía el cobro y el pago; avisa de pago', () async {
      adapter.handler = (_) => jsonBody(200, {'success': true});
      rightOf(await AssignBrebPaymentUseCase(repository)(
          const AssignBrebPaymentParams(chargeId: 'ch-1', paymentId: 'e1')));
      final request = adapter.requests.single;
      expect(request.method, 'POST');
      expect(request.uri.path, '/api/payments/breb/assign');
      expect(request.data, {'chargeId': 'ch-1', 'emailId': 'e1'});
      expect(paidCalls, 1);
    });

    test('ya lo asignó otra persona → BrebRejectedFailure con su motivo',
        () async {
      for (final reason in const [
        BrebErrorReason.emailAlreadyAssigned,
        BrebErrorReason.emailNotAssignable,
        BrebErrorReason.chargeAlreadyPaid,
        BrebErrorReason.chargeNotActive,
        BrebErrorReason.registrationFailed,
      ]) {
        adapter.handler = (_) => jsonBody(400,
            backendError(400, 'BAD_REQUEST', 'No se pudo', reason.apiValue));
        final failure = leftOf(await AssignBrebPaymentUseCase(repository)(
            const AssignBrebPaymentParams(chargeId: 'ch-1', paymentId: 'e1')));
        expect(failure,
            isA<BrebRejectedFailure>().having((f) => f.reason, 'reason', reason));
        expect(failure, isA<ValidationFailure>());
      }
      expect(paidCalls, 0);
    });

    test('sin cobro abierto o sin pago → failure sin red', () async {
      final noCharge = leftOf(await AssignBrebPaymentUseCase(repository)(
          const AssignBrebPaymentParams(chargeId: '', paymentId: 'e1')));
      expect(noCharge, isA<InvalidBrebDataFailure>());
      expect(noCharge!.message, 'No hay un cobro activo');
      expect(
          leftOf(await AssignBrebPaymentUseCase(repository)(
              const AssignBrebPaymentParams(chargeId: 'ch-1', paymentId: ' '))),
          isA<InvalidBrebDataFailure>());
      expect(adapter.requests, isEmpty);
    });
  });

  group('probar una plantilla de QR (POST /payments/breb/qr-preview)', () {
    const template = '00020101021126360014CO.COM.BREB0114@milocal5204000053031705802CO';

    test('monto de prueba por defecto; devuelve el texto del QR', () async {
      adapter.handler = (_) => jsonBody(200, {'payload': '0002…6304ABCD'});
      final payload = rightOf(await PreviewBrebQrUseCase(repository)(
          const PreviewBrebQrParams(template: '  $template ')));
      expect(payload, '0002…6304ABCD');
      final request = adapter.requests.single;
      expect(request.uri.path, '/api/payments/breb/qr-preview');
      expect(request.data, {'template': template, 'amount': 1000.0});
    });

    test('plantilla vacía o corta → failure sin red', () async {
      final empty = leftOf(await PreviewBrebQrUseCase(repository)(
          const PreviewBrebQrParams(template: '  ')));
      expect(empty!.message, 'Pega primero el texto del QR.');
      expect(
          leftOf(await PreviewBrebQrUseCase(repository)(
              const PreviewBrebQrParams(template: '0002'))),
          isA<InvalidBrebDataFailure>());
      expect(adapter.requests, isEmpty);
    });

    test('plantilla inválida (400 + BREB_INVALID_QR_TEMPLATE)', () async {
      adapter.handler = (_) => jsonBody(
          400,
          backendError(400, 'BAD_REQUEST', 'La plantilla no trae el campo 54',
              'BREB_INVALID_QR_TEMPLATE'));
      final failure = leftOf(await PreviewBrebQrUseCase(repository)(
          const PreviewBrebQrParams(template: template)));
      expect(
          failure,
          isA<BrebRejectedFailure>().having(
              (f) => f.reason, 'reason', BrebErrorReason.invalidQrTemplate));
      expect(failure!.message, 'La plantilla no trae el campo 54');
    });

    test('respuesta sin QR → ServerFailure', () async {
      adapter.handler = (_) => jsonBody(200, {'payload': ''});
      expect(
          leftOf(await PreviewBrebQrUseCase(repository)(
              const PreviewBrebQrParams(template: template))),
          isA<ServerFailure>());
    });
  });

  group('dirección de correo (GET /payments/breb/inbound-address)', () {
    test('devuelve la dirección', () async {
      adapter.handler = (_) => jsonBody(
          200, {'email': 'pagos-ag0a1b@pagos.test', 'slug': 'ag0a1b'});
      final address =
          rightOf(await GetBrebInboundAddressUseCase(repository)(NoParams()));
      expect(adapter.requests.single.uri.path,
          '/api/payments/breb/inbound-address');
      expect(address.email, 'pagos-ag0a1b@pagos.test');
    });

    test('servidor sin Bre-B → BrebNotConfiguredFailure', () async {
      adapter.handler = (_) => jsonBody(
          409, backendError(409, 'CONFLICT', 'x', 'BREB_NOT_CONFIGURED'));
      expect(
          leftOf(await GetBrebInboundAddressUseCase(repository)(NoParams())),
          isA<BrebNotConfiguredFailure>());
    });
  });

  test('correos recibidos (GET /payments/breb/recent-emails)', () async {
    adapter.handler = (_) => jsonBody(200, [backendEmail()]);
    final emails =
        rightOf(await GetRecentBrebEmailsUseCase(repository)(NoParams()));
    expect(adapter.requests.single.uri.path,
        '/api/payments/breb/recent-emails');
    expect(emails.single.payerName, 'ANA RUIZ');
  });

  group('refineBrebFailure', () {
    test('todos los motivos del backend', () {
      for (final reason in BrebErrorReason.values) {
        expect(BrebErrorReason.fromApi(reason.apiValue), reason);
        expect(BrebErrorReason.fromApi(reason.apiValue.toLowerCase()), reason);
      }
      expect(BrebErrorReason.fromApi('OTRO'), isNull);
      expect(BrebErrorReason.fromApi(null), isNull);
    });

    test('sin motivo o con uno desconocido, el failure no cambia', () {
      const plain = ValidationFailure(message: 'x');
      expect(identical(refineBrebFailure(plain), plain), isTrue);
      const unknown = ConflictFailure(message: 'x', info: {'reason': 'OTRO'});
      expect(identical(refineBrebFailure(unknown), unknown), isTrue);
    });
  });
}
