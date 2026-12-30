import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:login_signup/core/config/theme_config.dart';
import 'package:login_signup/core/errors/failures.dart';
import 'package:login_signup/core/utils/formatters.dart';
import 'package:login_signup/core/widgets/error_state.dart';
import 'package:login_signup/features/breb/domain/entities/breb_received_email.dart';
import 'package:login_signup/features/breb/domain/failures/breb_failures.dart';
import 'package:login_signup/features/breb/domain/usecases/get_breb_inbound_address_usecase.dart';
import 'package:login_signup/features/breb/domain/usecases/get_recent_breb_emails_usecase.dart';
import 'package:login_signup/features/breb/domain/usecases/preview_breb_qr_usecase.dart';
import 'package:login_signup/features/breb/presentation/controllers/breb_settings_controller.dart';
import 'package:login_signup/features/breb/presentation/screens/breb_settings_screen.dart';
import 'package:login_signup/features/breb/presentation/widgets/breb_qr_dialog.dart';
import 'package:login_signup/features/breb/presentation/widgets/breb_recent_emails_sheet.dart';
import 'package:login_signup/features/settings/domain/entities/business_settings.dart';
import 'package:login_signup/features/settings/domain/repositories/settings_repository.dart';
import 'package:login_signup/features/settings/domain/usecases/breb_settings_rules.dart';
import 'package:login_signup/features/settings/domain/usecases/get_breb_settings_usecase.dart';
import 'package:login_signup/features/settings/domain/usecases/update_breb_settings_usecase.dart';

import 'breb_fakes.dart';

/// Solo lo que usa la pantalla de Bre-B; el use case de guardar es el real
/// (recorta, descarta filas vacías y valida).
class FakeSettingsRepository implements SettingsRepository {
  BrebSettings breb;
  Failure? getFailure;
  Failure? updateFailure;
  final updates = <BrebSettings>[];
  int loads = 0;

  FakeSettingsRepository(this.breb);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<Either<Failure, BrebSettings>> getBrebSettings() async {
    loads++;
    final failure = getFailure;
    return failure != null ? Left(failure) : Right(breb);
  }

  @override
  Future<Either<Failure, BusinessSettings>> updateBreb(
      BrebSettings settings) async {
    updates.add(settings);
    final failure = updateFailure;
    if (failure != null) return Left(failure);
    breb = settings;
    return Right(BusinessSettings(timeZone: 'America/Bogota', breb: settings));
  }
}

const nequi = BrebLlave(
    id: 'k1',
    label: 'Nequi',
    llave: '@cejasluna',
    qrTemplate: '000201010211-PLANTILLA-DE-NEQUI');
const bancolombia = BrebLlave(id: 'k2', label: 'Bancolombia', llave: '3001234567');

void main() {
  late FakeSettingsRepository settings;
  late FakeBrebRepository breb;
  late ClipboardSpy clipboard;
  late List<Uri> opened;
  late bool linkOpens;

  setUpAll(() => initializeDateFormatting('es'));

  setUp(() {
    Get.testMode = true;
    settings = FakeSettingsRepository(
        const BrebSettings(llaves: [nequi, bancolombia]));
    breb = FakeBrebRepository();
    clipboard = ClipboardSpy()..install();
    opened = [];
    linkOpens = true;
  });

  tearDown(() {
    clipboard.remove();
    Get.reset();
  });

  BrebSettingsController buildController() => BrebSettingsController(
        getBrebSettingsUseCase: GetBrebSettingsUseCase(settings),
        updateBrebSettingsUseCase: UpdateBrebSettingsUseCase(settings),
        getBrebInboundAddressUseCase: GetBrebInboundAddressUseCase(breb),
        previewBrebQrUseCase: PreviewBrebQrUseCase(breb),
        getRecentBrebEmailsUseCase: GetRecentBrebEmailsUseCase(breb),
        openLink: (uri) async {
          opened.add(uri);
          return linkOpens;
        },
      );

  Future<BrebSettingsController> pumpScreen(WidgetTester tester,
      {ThemeData? theme}) async {
    tester.view.physicalSize = const Size(1000, 3600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(GetMaterialApp(
      theme: theme ?? ThemeConfig.lightTheme,
      initialRoute: '/breb',
      getPages: [
        GetPage(
          name: '/breb',
          page: () => const BrebSettingsScreen(),
          binding: BindingsBuilder(
              () => Get.lazyPut<BrebSettingsController>(buildController)),
        ),
      ],
    ));
    await tester.pumpAndSettle();
    return Get.find<BrebSettingsController>();
  }

  Future<void> tapKey(WidgetTester tester, Key key) async {
    await tester.ensureVisible(find.byKey(key));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(key));
    await tester.pumpAndSettle();
  }

  Future<void> expireSnackbar(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  }

  String fieldText(WidgetTester tester, Key key) =>
      tester.widget<TextField>(find.byKey(key)).controller!.text;

  group('cargar', () {
    testWidgets('muestra la dirección de correo, las llaves y el interruptor',
        (tester) async {
      await pumpScreen(tester);

      expect(find.text('Bre-B'), findsOneWidget);
      expect(find.text('1. Reenvía los avisos de tu banco acá'),
          findsOneWidget);
      expect(find.text('pagos-ag0123456789ab@pagos.agendity.co'),
          findsOneWidget);
      expect(find.text('2. Tus llaves Bre-B'), findsOneWidget);
      expect(fieldText(tester, BrebSettingsScreen.labelKey('k1')), 'Nequi');
      expect(
          fieldText(tester, BrebSettingsScreen.llaveKey('k1')), '@cejasluna');
      expect(fieldText(tester, BrebSettingsScreen.qrTemplateKey('k1')),
          '000201010211-PLANTILLA-DE-NEQUI');
      expect(
          fieldText(tester, BrebSettingsScreen.llaveKey('k2')), '3001234567');
      expect(find.text('3. ¿Cuándo debe sonar un pago?'), findsOneWidget);
      expect(
          tester
              .widget<SwitchListTile>(
                  find.byKey(BrebSettingsScreen.notifyAllKey))
              .value,
          isFalse);
      expect(
          find.text('Como siempre: solo suena el pago del cobro que abriste '
              'en la app.'),
          findsOneWidget);
      expect(find.byKey(BrebSettingsScreen.saveKey), findsOneWidget);
    });

    testWidgets('si falla, muestra el error y "Reintentar" vuelve a cargar',
        (tester) async {
      settings.getFailure = const NetworkFailure(message: 'Sin conexión');
      await pumpScreen(tester);

      expect(find.byType(ErrorState), findsOneWidget);
      expect(find.text('Sin conexión'), findsOneWidget);
      // Sin datos no se puede guardar.
      expect(find.byKey(BrebSettingsScreen.saveKey), findsNothing);

      settings.getFailure = null;
      await tester.tap(find.text('Reintentar'));
      await tester.pumpAndSettle();

      expect(settings.loads, 2);
      expect(fieldText(tester, BrebSettingsScreen.labelKey('k1')), 'Nequi');
    });

    testWidgets('servidor sin Bre-B configurado: lo dice en vez de la pantalla',
        (tester) async {
      breb.address = const Left(BrebNotConfiguredFailure());
      await pumpScreen(tester);

      expect(find.text(BrebNotConfiguredFailure.defaultMessage),
          findsOneWidget);
      expect(find.text('2. Tus llaves Bre-B'), findsNothing);
    });

    testWidgets('el Employee no tiene acceso: sin reintento', (tester) async {
      settings.getFailure =
          const ForbiddenFailure(message: 'Solo el dueño puede ver esto');
      await pumpScreen(tester);

      expect(find.text('Sin acceso'), findsOneWidget);
      expect(find.text('Reintentar'), findsNothing);
    });
  });

  group('llaves', () {
    testWidgets('agregar, editar y guardar: se envía la lista completa',
        (tester) async {
      final controller = await pumpScreen(tester);

      await tapKey(tester, BrebSettingsScreen.addLlaveKey);
      expect(controller.llaves, hasLength(3));
      final added = controller.llaves.last.id;
      await tester.enterText(
          find.byKey(BrebSettingsScreen.labelKey(added)), '  Daviplata ');
      await tester.enterText(
          find.byKey(BrebSettingsScreen.llaveKey(added)), ' @daviluna ');
      await tester.enterText(
          find.byKey(BrebSettingsScreen.llaveKey('k2')), '3009998877');

      await tapKey(tester, BrebSettingsScreen.saveKey);

      expect(find.text('Guardado'), findsOneWidget);
      expect(find.text('Tu configuración de Bre-B quedó actualizada.'),
          findsOneWidget);
      expect(settings.updates.single.llaves, [
        nequi,
        const BrebLlave(id: 'k2', label: 'Bancolombia', llave: '3009998877'),
        BrebLlave(id: added, label: 'Daviplata', llave: '@daviluna'),
      ]);
      expect(settings.updates.single.notifyAllPayments, isFalse);
      await expireSnackbar(tester);
    });

    testWidgets('quitar una llave la saca de lo que se guarda',
        (tester) async {
      await pumpScreen(tester);

      await tapKey(tester, BrebSettingsScreen.removeKey('k1'));

      expect(find.byKey(BrebSettingsScreen.llaveKey('k1')), findsNothing);
      expect(find.byKey(BrebSettingsScreen.llaveKey('k2')), findsOneWidget);

      await tapKey(tester, BrebSettingsScreen.saveKey);
      expect(settings.updates.single.llaves, [bancolombia]);
      await expireSnackbar(tester);
    });

    testWidgets('una fila sin llave no se guarda y sin nombre se llama '
        '"Llave"', (tester) async {
      settings.breb = const BrebSettings();
      final controller = await pumpScreen(tester);

      await tapKey(tester, BrebSettingsScreen.addLlaveKey);
      await tapKey(tester, BrebSettingsScreen.addLlaveKey);
      final first = controller.llaves.first.id;
      await tester.enterText(
          find.byKey(BrebSettingsScreen.llaveKey(first)), '3001112233');

      await tapKey(tester, BrebSettingsScreen.saveKey);

      expect(settings.updates.single.llaves,
          [BrebLlave(id: first, label: 'Llave', llave: '3001112233')]);
      await expireSnackbar(tester);
    });

    testWidgets('tope: con el máximo de llaves no deja agregar más',
        (tester) async {
      settings.breb = BrebSettings(llaves: [
        for (var i = 0; i < BrebSettingsRules.maxLlaves - 1; i++)
          BrebLlave(id: 'k$i', label: 'Banco $i', llave: '30000000$i'),
      ]);
      final controller = await pumpScreen(tester);
      expect(find.byKey(BrebSettingsScreen.maxLlavesKey), findsNothing);

      await tapKey(tester, BrebSettingsScreen.addLlaveKey);

      expect(controller.llaves, hasLength(BrebSettingsRules.maxLlaves));
      expect(
          tester
              .widget<OutlinedButton>(
                  find.byKey(BrebSettingsScreen.addLlaveKey))
              .onPressed,
          isNull);
      expect(find.text('Llegaste al máximo de 20 llaves.'), findsOneWidget);

      // Ni tocándolo ni llamando al controller se pasa del tope.
      controller.addLlave();
      await tester.pumpAndSettle();
      expect(controller.llaves, hasLength(BrebSettingsRules.maxLlaves));
    });

    testWidgets('error al guardar: lo avisa y conserva lo escrito',
        (tester) async {
      settings.updateFailure =
          const ServerFailure(message: 'No se pudo guardar la configuración');
      await pumpScreen(tester);
      await tester.enterText(
          find.byKey(BrebSettingsScreen.llaveKey('k2')), '3009998877');

      await tapKey(tester, BrebSettingsScreen.saveKey);

      expect(find.text('Error al guardar'), findsOneWidget);
      expect(find.text('No se pudo guardar la configuración'), findsOneWidget);
      expect(
          fieldText(tester, BrebSettingsScreen.llaveKey('k2')), '3009998877');
      await expireSnackbar(tester);
    });

    testWidgets('un dato fuera de las reglas no llega al servidor',
        (tester) async {
      await pumpScreen(tester);
      // El campo corta al máximo; el texto largo se fuerza por el controller.
      Get.find<BrebSettingsController>()
          .llaves
          .first
          .labelController
          .text = 'x' * (BrebSettingsRules.maxLabelLength + 1);

      await tapKey(tester, BrebSettingsScreen.saveKey);

      expect(settings.updates, isEmpty);
      expect(find.text('Error al guardar'), findsOneWidget);
      await expireSnackbar(tester);
    });
  });

  group('probar QR', () {
    testWidgets('sin plantilla pide pegarla y no llama al servidor',
        (tester) async {
      await pumpScreen(tester);

      await tapKey(tester, BrebSettingsScreen.testQrKey('k2'));

      expect(find.text('Sin plantilla'), findsOneWidget);
      expect(find.text('Pega primero el texto del QR.'), findsOneWidget);
      expect(breb.previews, isEmpty);
      await expireSnackbar(tester);
    });

    testWidgets('plantilla válida: muestra el QR de prueba de \$ 1.000',
        (tester) async {
      await pumpScreen(tester);

      await tapKey(tester, BrebSettingsScreen.testQrKey('k1'));

      expect(breb.previews, [
        (template: '000201010211-PLANTILLA-DE-NEQUI', amount: 1000.0),
      ]);
      expect(find.byType(BrebQrDialog), findsOneWidget);
      expect(find.text('QR de prueba'), findsOneWidget);
      expect(
          find.text(
              'Monto de prueba: ${formatCop(1000)} (no se cobra nada)'),
          findsOneWidget);
      expect(find.byKey(BrebQrDialog.qrKey), findsOneWidget);

      await tester.tap(find.text('Cerrar'));
      await tester.pumpAndSettle();
      expect(find.byType(BrebQrDialog), findsNothing);
    });

    testWidgets('plantilla inválida: muestra el motivo del servidor',
        (tester) async {
      breb.preview = const Left(BrebRejectedFailure(
        reason: BrebErrorReason.invalidQrTemplate,
        message: 'El texto no es un QR de Bre-B válido',
      ));
      await pumpScreen(tester);

      await tapKey(tester, BrebSettingsScreen.testQrKey('k1'));

      expect(find.text('Plantilla inválida'), findsOneWidget);
      expect(find.text('El texto no es un QR de Bre-B válido'), findsOneWidget);
      expect(find.byType(BrebQrDialog), findsNothing);
      await expireSnackbar(tester);
    });
  });

  group('correo de los avisos', () {
    testWidgets('tocar la dirección la copia', (tester) async {
      await pumpScreen(tester);

      await tapKey(tester, BrebSettingsScreen.emailKey);

      expect(clipboard.text, 'pagos-ag0123456789ab@pagos.agendity.co');
      expect(find.text('Copiado'), findsOneWidget);
      expect(find.text('Dirección copiada al portapapeles'), findsOneWidget);
      await expireSnackbar(tester);
    });

    testWidgets('si no se puede copiar, lo dice', (tester) async {
      clipboard.denied = true;
      await pumpScreen(tester);

      await tapKey(tester, BrebSettingsScreen.emailKey);

      expect(clipboard.text, isNull);
      expect(find.text('No se pudo copiar'), findsOneWidget);
      await expireSnackbar(tester);
    });

    testWidgets('la dirección se puede seleccionar a mano', (tester) async {
      await pumpScreen(tester);

      expect(
        find.widgetWithText(
            SelectableText, 'pagos-ag0123456789ab@pagos.agendity.co'),
        findsOneWidget,
      );
    });

    testWidgets('correos recibidos: motivo, código de Gmail y enlace de '
        'confirmación', (tester) async {
      final received = DateTime(2030, 1, 1, 9, 30);
      breb.emails = Right([
        BrebReceivedEmail(
          id: 'm1',
          rawReason: 'not_approved',
          reason: BrebEmailReason.notApproved,
          rawBody: 'Código de confirmación: 123456789\n'
              'Confirma en https://mail.google.com/mail/vf-abc123.',
          createdAt: received,
        ),
        const BrebReceivedEmail(
          id: 'm2',
          rawReason: 'no_pending_match',
          reason: BrebEmailReason.noPendingMatch,
          rawBody: 'Recibiste \$45.000 de ANA\n'
              '[DIAGNÓSTICO] SIN VERIFICAR dkim=none',
        ),
        const BrebReceivedEmail(id: 'm3', rawReason: 'motivo_nuevo'),
      ]);
      await pumpScreen(tester);

      await tapKey(tester, BrebSettingsScreen.recentEmailsKey);

      expect(find.text('Correos recibidos'), findsOneWidget);
      expect(
          find.text('Remitente no reconocido (ej. confirmación de reenvío de '
              'Gmail)'),
          findsOneWidget);
      expect(find.text('${formatDate(received)} · ${formatTime(received)}'),
          findsOneWidget);
      // El cuerpo del correo se puede leer (ahí está el código de Gmail).
      expect(find.textContaining('Código de confirmación: 123456789'),
          findsOneWidget);
      expect(find.text('No había ningún cobro esperando ese monto'),
          findsOneWidget);
      expect(
          find.text('No sonó: este correo llegó sin la firma del banco '
              'comprobada.'),
          findsOneWidget);
      expect(find.text('Dato para soporte: SIN VERIFICAR dkim=none'),
          findsOneWidget);
      // Un motivo que esta versión no conoce se muestra tal cual.
      expect(find.text('motivo_nuevo'), findsOneWidget);

      await tester.tap(find.text('Abrir enlace de confirmación'));
      await tester.pumpAndSettle();
      expect(opened, [Uri.parse('https://mail.google.com/mail/vf-abc123')]);
    });

    testWidgets('si el enlace no abre, pide copiarlo', (tester) async {
      linkOpens = false;
      breb.emails = const Right([
        BrebReceivedEmail(
            id: 'm1',
            rawReason: 'not_approved',
            reason: BrebEmailReason.notApproved,
            rawBody: 'Confirma en https://mail.google.com/mail/vf-abc123'),
      ]);
      await pumpScreen(tester);
      await tapKey(tester, BrebSettingsScreen.recentEmailsKey);

      await tester.tap(find.text('Abrir enlace de confirmación'));
      await tester.pump();

      expect(find.text('No se pudo abrir'), findsOneWidget);
      expect(find.text('Copia el link manualmente.'), findsOneWidget);
      await expireSnackbar(tester);
    });

    testWidgets('sin correos lo dice; "Actualizar" vuelve a pedirlos',
        (tester) async {
      await pumpScreen(tester);
      await tapKey(tester, BrebSettingsScreen.recentEmailsKey);

      expect(find.text('Todavía no llegó ningún correo a tu dirección Bre-B.'),
          findsOneWidget);

      breb.emails = const Right([
        BrebReceivedEmail(
            id: 'm1',
            rawReason: 'parse_error',
            reason: BrebEmailReason.parseError),
      ]);
      await tester.tap(find.byKey(BrebRecentEmailsSheet.refreshKey));
      await tester.pumpAndSettle();

      expect(breb.emailLoads, 2);
      expect(find.text('No se pudo leer el formato'), findsOneWidget);
    });

    testWidgets('si no cargan, muestra el error', (tester) async {
      breb.emails = const Left(NetworkFailure(message: 'Sin conexión'));
      await pumpScreen(tester);
      await tapKey(tester, BrebSettingsScreen.recentEmailsKey);

      expect(find.text('Sin conexión'), findsOneWidget);
    });
  });

  group('que suene todo pago', () {
    testWidgets('al activarlo explica qué pasa y se guarda', (tester) async {
      await pumpScreen(tester);

      await tapKey(tester, BrebSettingsScreen.notifyAllKey);

      expect(
          find.textContaining('Suena y dice el monto cada vez que te pagan '
              'por Bre-B'),
          findsOneWidget);
      expect(
          find.textContaining('Un pago que llegue sin cobro abierto NO se '
              'suma solo a ninguna cita.'),
          findsOneWidget);

      await tapKey(tester, BrebSettingsScreen.saveKey);
      expect(settings.updates.single.notifyAllPayments, isTrue);
      expect(settings.updates.single.llaves, [nequi, bancolombia]);
      await expireSnackbar(tester);
    });

    testWidgets('carga activado si el negocio ya lo tenía', (tester) async {
      settings.breb =
          const BrebSettings(llaves: [nequi], notifyAllPayments: true);
      await pumpScreen(tester);

      expect(
          tester
              .widget<SwitchListTile>(
                  find.byKey(BrebSettingsScreen.notifyAllKey))
              .value,
          isTrue);
    });
  });

  testWidgets('se pinta en oscuro y en alto contraste', (tester) async {
    for (final theme in [
      ThemeConfig.darkTheme,
      ThemeConfig.highContrastTheme,
    ]) {
      await pumpScreen(tester, theme: theme);
      expect(find.text('2. Tus llaves Bre-B'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      Get.reset();
      Get.testMode = true;
    }
  });
}
