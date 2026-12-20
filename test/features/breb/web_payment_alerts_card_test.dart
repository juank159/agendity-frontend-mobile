import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:login_signup/core/config/theme_config.dart';
import 'package:login_signup/core/services/web_push_rules.dart';
import 'package:login_signup/features/breb/presentation/widgets/web_payment_alerts_card.dart';

void main() {
  late List<String> spoken;
  late int enableCalls;
  late Completer<WebPushStatus> enabling;

  setUp(() {
    Get.testMode = true;
    spoken = [];
    enableCalls = 0;
  });
  tearDown(Get.reset);

  Future<void> pumpCard(WidgetTester tester, WebPushStatus? status,
      {bool compact = false, ThemeData? theme}) async {
    // Dentro de la prueba: un Completer creado en `setUp` vive en otra zona
    // y `pump` no entregaría su respuesta.
    enabling = Completer<WebPushStatus>();
    await tester.pumpWidget(GetMaterialApp(
      theme: theme ?? ThemeConfig.lightTheme,
      home: Scaffold(
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: WebPaymentAlertsCard(
            compact: compact,
            debugStatus: status,
            enable: () {
              enableCalls++;
              return enabling.future;
            },
            speak: (voice) async => spoken.add(voice),
          ),
        ),
      ),
    ));
  }

  Future<void> expireSnackbar(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  }

  testWidgets('en la app instalada (no web) no pinta nada', (tester) async {
    // Sin estado fijo lee el del equipo: las pruebas no corren en un
    // navegador.
    await pumpCard(tester, null);

    expect(find.byKey(WebPaymentAlertsCard.cardKey), findsNothing);
  });

  testWidgets('se puede activar: pide el permiso dentro del toque y, al '
      'activarse, lo dice y prueba la voz', (tester) async {
    await pumpCard(tester, WebPushStatus.canAsk);
    final copy = webPushCopy(WebPushStatus.canAsk);
    expect(find.text(copy.title), findsOneWidget);
    expect(find.text(copy.body), findsOneWidget);
    expect(find.text('Activar avisos de pago'), findsOneWidget);

    await tester.tap(find.byKey(WebPaymentAlertsCard.enableKey));
    // Ya se llamó, sin esperar a ningún cuadro.
    expect(enableCalls, 1);
    await tester.pump();

    // Mientras responde el navegador, un segundo toque no vuelve a pedirlo.
    await tester.tap(find.byKey(WebPaymentAlertsCard.enableKey),
        warnIfMissed: false);
    expect(enableCalls, 1);

    enabling.complete(WebPushStatus.enabled);
    await tester.pump();
    await tester.pump();

    expect(find.text('Avisos de pago activados'), findsWidgets);
    expect(find.text('Te avisaremos cada pago Bre-B en este navegador.'),
        findsOneWidget);
    expect(spoken, ['Recibiste 50000 pesos']);
    expect(find.text('Probar la voz'), findsOneWidget);
    await expireSnackbar(tester);
  });

  testWidgets('si el usuario lo bloquea, explica cómo permitirlo',
      (tester) async {
    await pumpCard(tester, WebPushStatus.canAsk);

    await tester.tap(find.byKey(WebPaymentAlertsCard.enableKey));
    enabling.complete(WebPushStatus.blocked);
    await tester.pump();
    await tester.pump();

    expect(find.text('Avisos bloqueados'), findsWidgets);
    expect(
        find.text('Para activarlos, permite las notificaciones de esta página '
            'en el navegador.'),
        findsOneWidget);
    expect(find.text(webPushCopy(WebPushStatus.blocked).body), findsOneWidget);
    expect(find.byKey(WebPaymentAlertsCard.enableKey), findsNothing);
    expect(spoken, isEmpty);
    await expireSnackbar(tester);
  });

  testWidgets('activados: "Probar la voz" dice un pago de ejemplo',
      (tester) async {
    await pumpCard(tester, WebPushStatus.enabled);

    await tester.tap(find.byKey(WebPaymentAlertsCard.testVoiceKey));
    await tester.pump();

    expect(spoken, ['Recibiste 50000 pesos']);
    expect(enableCalls, 0);
  });

  for (final status in [
    WebPushStatus.blocked,
    WebPushStatus.iosNeedsInstall,
    WebPushStatus.notConfigured,
    WebPushStatus.unsupported,
  ]) {
    testWidgets('${status.name}: explica el estado, sin botón',
        (tester) async {
      await pumpCard(tester, status);
      final copy = webPushCopy(status);

      expect(find.text(copy.title), findsOneWidget);
      expect(find.text(copy.body), findsOneWidget);
      expect(find.byKey(WebPaymentAlertsCard.enableKey), findsNothing);
      expect(find.byKey(WebPaymentAlertsCard.testVoiceKey), findsNothing);
    });
  }

  group('franja del cobro (compact)', () {
    testWidgets('se puede activar: texto corto y "Activar"', (tester) async {
      await pumpCard(tester, WebPushStatus.canAsk, compact: true);

      expect(
          find.text('Activa los avisos para enterarte del pago aunque '
              'cierres la app.'),
          findsOneWidget);

      await tester.tap(find.text('Activar'));
      await tester.pump();
      expect(enableCalls, 1);
      expect(find.text('Activando…'), findsOneWidget);

      // Ya activados, la franja desaparece para no estorbar.
      enabling.complete(WebPushStatus.enabled);
      await tester.pump();
      await tester.pump();
      expect(find.byKey(WebPaymentAlertsCard.cardKey), findsNothing);
      await expireSnackbar(tester);
    });

    testWidgets('iPhone sin instalar: pide instalarla, sin botón',
        (tester) async {
      await pumpCard(tester, WebPushStatus.iosNeedsInstall, compact: true);

      expect(
          find.text('En iPhone, instala la app en la pantalla de inicio para '
              'recibir avisos de pago.'),
          findsOneWidget);
      expect(find.text('Activar'), findsNothing);
    });

    for (final status in [
      WebPushStatus.enabled,
      WebPushStatus.blocked,
      WebPushStatus.notConfigured,
      WebPushStatus.unsupported,
      WebPushStatus.notWeb,
    ]) {
      testWidgets('${status.name}: no aparece', (tester) async {
        await pumpCard(tester, status, compact: true);

        expect(find.byKey(WebPaymentAlertsCard.cardKey), findsNothing);
      });
    }
  });

  testWidgets('se pinta en oscuro y en alto contraste', (tester) async {
    for (final theme in [
      ThemeConfig.darkTheme,
      ThemeConfig.highContrastTheme,
    ]) {
      await pumpCard(tester, WebPushStatus.canAsk, theme: theme);
      expect(find.text('Activar avisos de pago'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }
  });
}
