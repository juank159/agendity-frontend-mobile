import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:login_signup/core/config/theme_config.dart';
import 'package:login_signup/core/errors/failures.dart';
import 'package:login_signup/core/session/session_repository.dart';
import 'package:login_signup/core/session/session_service.dart';
import 'package:login_signup/core/utils/formatters.dart';
import 'package:login_signup/features/breb/domain/entities/breb_charge.dart';
import 'package:login_signup/features/breb/domain/usecases/assign_breb_payment_usecase.dart';
import 'package:login_signup/features/breb/domain/usecases/cancel_breb_charge_usecase.dart';
import 'package:login_signup/features/breb/domain/usecases/create_breb_charge_usecase.dart';
import 'package:login_signup/features/breb/domain/usecases/get_breb_charge_status_usecase.dart';
import 'package:login_signup/features/breb/domain/usecases/get_unassigned_breb_payments_usecase.dart';
import 'package:login_signup/features/breb/presentation/controllers/breb_payment_controller.dart';
import 'package:login_signup/features/breb/presentation/widgets/breb_payment_dialog.dart';
import 'package:login_signup/features/payments/domain/failures/payment_failures.dart';
import 'package:login_signup/features/payments/domain/usecases/create_payment_usecase.dart';
import 'package:login_signup/features/payments/domain/usecases/get_active_custom_payment_methods_usecase.dart';
import 'package:login_signup/features/payments/presentation/controllers/payment_controller.dart';
import 'package:login_signup/features/payments/presentation/widgets/payment_dialog.dart';
import 'package:login_signup/features/settings/domain/entities/business_settings.dart';
import 'package:login_signup/features/settings/domain/repositories/settings_repository.dart';
import 'package:login_signup/features/settings/domain/usecases/get_business_settings_usecase.dart';
import 'package:login_signup/shared/controllers/session_controller.dart';

import '../../core/session/jwt_helper.dart';
import '../../core/session/memory_token_store.dart';
import '../breb/breb_fakes.dart';
import 'payment_dialog_test.dart' as base;

/// Solo la configuración del negocio (de ahí sale si tiene llaves Bre-B).
class FakeSettingsRepository implements SettingsRepository {
  Either<Failure, BusinessSettings> settings;

  FakeSettingsRepository(this.settings);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<Either<Failure, BusinessSettings>> getSettings() async => settings;
}

const withLlaves = BusinessSettings(
  timeZone: 'America/Bogota',
  breb: BrebSettings(llaves: [
    BrebLlave(id: 'k1', label: 'Nequi', llave: '@cejasluna'),
  ]),
);
const withoutLlaves = BusinessSettings(timeZone: 'America/Bogota');

void main() {
  late base.FakePaymentRepository payments;
  late FakeBrebRepository breb;
  late FakeSettingsRepository settings;
  late bool? dialogResult;

  Future<SessionController> sessionOf(String role) async {
    final tokens = MemoryTokenStore(fakeJwt({'id': 'u1', 'roles': role}));
    final session = SessionController(SessionService(
      tokenStore: tokens,
      repository: SessionRepository(tokens),
      timeZoneStore: MemoryTimeZoneStore(),
    ));
    await session.reload();
    return session;
  }

  Future<PaymentController> register({
    String role = 'Owner',
    bool withSettings = true,
  }) async {
    final session = await sessionOf(role);
    // Con el tipo explícito: en un `return` de una función async GetX
    // inferiría `FutureOr<PaymentController>` y nadie lo encontraría.
    return Get.put<PaymentController>(
      PaymentController(
        createPaymentUseCase: CreatePaymentUseCase(payments),
        getActiveCustomPaymentMethodsUseCase:
            GetActiveCustomPaymentMethodsUseCase(payments),
        getBusinessSettingsUseCase:
            withSettings ? GetBusinessSettingsUseCase(settings) : null,
        session: session,
      ),
      permanent: true,
    );
  }

  setUp(() {
    Get.testMode = true;
    payments = base.FakePaymentRepository();
    breb = FakeBrebRepository()
      ..charges = [
        Right(BrebCharge(
          id: 'chg-1',
          amount: 45000,
          requestedAmount: 45000,
          keys: const [
            BrebChargeKey(id: 'k1', label: 'Nequi', llave: '@cejasluna'),
          ],
          expiresAt: DateTime.now().toUtc().add(const Duration(minutes: 10)),
        )),
      ];
    settings = FakeSettingsRepository(const Right(withLlaves));
    dialogResult = null;
    Get.lazyPut<BrebPaymentController>(
      () => BrebPaymentController(
        createBrebChargeUseCase: CreateBrebChargeUseCase(breb),
        getBrebChargeStatusUseCase: GetBrebChargeStatusUseCase(breb),
        cancelBrebChargeUseCase: CancelBrebChargeUseCase(breb),
        getUnassignedBrebPaymentsUseCase:
            GetUnassignedBrebPaymentsUseCase(breb),
        assignBrebPaymentUseCase: AssignBrebPaymentUseCase(breb),
      ),
      fenix: true,
    );
  });
  tearDown(Get.reset);

  /// Abre "Registrar pago" como el detalle de la cita: pregunta al
  /// controller si se ofrece Bre-B.
  Future<void> openDialog(WidgetTester tester, {double? balanceDue}) async {
    await tester.pumpWidget(GetMaterialApp(
      theme: ThemeConfig.lightTheme,
      home: Scaffold(
        body: TextButton(
          onPressed: () async {
            final offerBreb =
                await Get.find<PaymentController>().canChargeWithBreb();
            dialogResult = await PaymentDialog.show(base.appointment,
                balanceDue: balanceDue, offerBreb: offerBreb);
          },
          child: const Text('abrir'),
        ),
      ),
    ));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
  }

  Finder amountField() => find.descendant(
      of: find.byKey(const Key('payment-amount')),
      matching: find.byType(TextField));

  Future<void> tapKey(WidgetTester tester, Key key) async {
    // Un campo recién enfocado se desplaza solo para mostrarse: se espera a
    // que termine antes de buscar el botón.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.ensureVisible(find.byKey(key));
    await tester.pump();
    await tester.tap(find.byKey(key));
    // Con el cobro abierto hay una ruedita: no se usa `pumpAndSettle`.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  group('cuándo se ofrece Bre-B', () {
    testWidgets('Owner con llaves: aparece el método "Bre-B"', (tester) async {
      await register();
      await openDialog(tester);

      expect(find.byKey(PaymentDialog.brebChipKey), findsOneWidget);
      expect(find.text('Bre-B'), findsOneWidget);
      // Sin elegirlo, el diálogo es el de siempre.
      expect(find.text('Confirmar pago'), findsOneWidget);
      expect(find.byKey(PaymentDialog.brebNoteKey), findsNothing);
    });

    testWidgets('sin llaves configuradas no se ofrece', (tester) async {
      settings.settings = const Right(withoutLlaves);
      await register();
      await openDialog(tester);

      expect(find.byKey(PaymentDialog.brebChipKey), findsNothing);
      expect(find.text('Efectivo'), findsOneWidget);
    });

    testWidgets('el Employee no lo ve aunque el negocio tenga llaves',
        (tester) async {
      await register(role: 'Employee');
      await openDialog(tester);

      expect(find.byKey(PaymentDialog.brebChipKey), findsNothing);
    });

    testWidgets('si la configuración no se puede leer, no se ofrece',
        (tester) async {
      settings.settings = const Left(ServerFailure(message: 'falló'));
      await register();
      await openDialog(tester);

      expect(find.byKey(PaymentDialog.brebChipKey), findsNothing);
    });

    test('sin el use case de configuración (otras pantallas) no se ofrece',
        () async {
      final controller = await register(withSettings: false);

      expect(await controller.canChargeWithBreb(), isFalse);
    });
  });

  group('cobrar con Bre-B', () {
    testWidgets('al elegirlo explica el flujo y el botón pasa a "Cobrar con '
        'Bre-B"; volver a otro método lo deshace', (tester) async {
      await register();
      await openDialog(tester);

      await tapKey(tester, PaymentDialog.brebChipKey);

      expect(
          find.text('Le muestras la llave Bre-B al cliente y transfiere desde '
              'su banco. Se confirma solo.'),
          findsOneWidget);
      expect(find.text('Cobrar con Bre-B'), findsOneWidget);
      expect(find.text('Confirmar pago'), findsNothing);
      expect(
          tester
              .widget<ChoiceChip>(find.descendant(
                  of: find.byKey(PaymentDialog.brebChipKey),
                  matching: find.byType(ChoiceChip)))
              .selected,
          isTrue);
      expect(
          tester
              .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Efectivo'))
              .selected,
          isFalse);

      await tester.tap(find.text('Transferencia'));
      await tester.pumpAndSettle();
      expect(find.text('Confirmar pago'), findsOneWidget);
      expect(find.byKey(PaymentDialog.brebNoteKey), findsNothing);
      // La transferencia a mano sí pide su referencia; Bre-B no.
      expect(find.byKey(const Key('payment-transaction')), findsOneWidget);
    });

    testWidgets('abre el cobro por el saldo pendiente y, al confirmarse, '
        'cierra "Registrar pago" como pagado sin registrar un pago a mano',
        (tester) async {
      await register();
      await openDialog(tester);
      await tapKey(tester, PaymentDialog.brebChipKey);

      await tapKey(tester, PaymentDialog.confirmKey);

      expect(find.byType(BrebPaymentDialog), findsOneWidget);
      expect(breb.created, [(appointmentId: 'apt-1', amount: 45000.0)]);
      expect(find.text('@cejasluna'), findsOneWidget);

      Get.find<BrebPaymentController>().markConfirmed(payer: 'Ana');
      await tester.pump();
      await tester.pump();
      expect(find.text('¡Pago confirmado!'), findsOneWidget);
      await tapKey(tester, BrebPaymentDialog.doneKey);
      await tester.pumpAndSettle();

      expect(find.byType(BrebPaymentDialog), findsNothing);
      expect(find.byType(PaymentDialog), findsNothing);
      expect(dialogResult, isTrue);
      // El pago lo registra el servidor cuando el banco confirma.
      expect(payments.sent, isEmpty);
      expect(breb.cancelled, isEmpty);
    });

    testWidgets('cobra el monto escrito (anticipo, tras confirmarlo)',
        (tester) async {
      await register();
      await openDialog(tester);
      await tester.enterText(amountField(), '20000');
      await tapKey(tester, PaymentDialog.brebChipKey);

      await tapKey(tester, PaymentDialog.confirmKey);
      expect(find.text('¿Registrar un anticipo?'), findsOneWidget);
      expect(breb.created, isEmpty);

      await tester.tap(find.text('Registrar anticipo'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(breb.created, [(appointmentId: 'apt-1', amount: 20000.0)]);

      await tapKey(tester, BrebPaymentDialog.closeKey);
      await tester.pumpAndSettle();
    });

    testWidgets('con anticipos previos el monto propuesto es el saldo',
        (tester) async {
      await register();
      await openDialog(tester, balanceDue: 15000);
      await tapKey(tester, PaymentDialog.brebChipKey);

      await tapKey(tester, PaymentDialog.confirmKey);

      expect(breb.created, [(appointmentId: 'apt-1', amount: 15000.0)]);
      expect(find.text(formatCop(15000)), findsWidgets);

      await tapKey(tester, BrebPaymentDialog.closeKey);
      await tester.pumpAndSettle();
    });

    testWidgets('si se cancela el cobro, "Registrar pago" sigue abierto para '
        'cobrar con otro método', (tester) async {
      await register();
      await openDialog(tester);
      await tapKey(tester, PaymentDialog.brebChipKey);
      await tapKey(tester, PaymentDialog.confirmKey);

      await tapKey(tester, BrebPaymentDialog.cancelKey);
      await tester.pumpAndSettle();

      expect(find.byType(BrebPaymentDialog), findsNothing);
      expect(find.byType(PaymentDialog), findsOneWidget);
      expect(breb.cancelled, ['chg-1']);
      expect(dialogResult, isNull);

      // Y un segundo intento abre un cobro nuevo, con un controller limpio.
      await tapKey(tester, PaymentDialog.confirmKey);
      expect(breb.created, hasLength(2));
      await tapKey(tester, BrebPaymentDialog.closeKey);
      await tester.pumpAndSettle();
    });

    testWidgets('un monto vacío o mayor que el saldo no abre el cobro',
        (tester) async {
      await register();
      await openDialog(tester);
      await tapKey(tester, PaymentDialog.brebChipKey);

      await tester.enterText(amountField(), '');
      await tapKey(tester, PaymentDialog.confirmKey);
      await tester.pumpAndSettle();
      expect(find.text(InvalidPaymentAmountFailure.notPositiveMessage),
          findsOneWidget);

      await tester.enterText(amountField(), '50000');
      await tapKey(tester, PaymentDialog.confirmKey);
      await tester.pumpAndSettle();
      expect(
          find.text('El monto no puede superar el saldo pendiente '
              '(${formatCop(45000)})'),
          findsOneWidget);

      expect(breb.created, isEmpty);
      expect(find.byType(BrebPaymentDialog), findsNothing);
    });
  });
}
