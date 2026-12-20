import 'package:flutter_test/flutter_test.dart';
import 'package:login_signup/core/services/web_push_rules.dart';

void main() {
  const chromeAndroid = WebPushEnv(
    isWeb: true,
    hasNotificationApi: true,
    hasPushApi: true,
    hasServiceWorker: true,
    configured: true,
  );

  WebPushEnv env({
    bool isWeb = true,
    bool push = true,
    bool configured = true,
    String permission = 'default',
    bool ios = false,
    bool standalone = false,
  }) =>
      WebPushEnv(
        isWeb: isWeb,
        hasNotificationApi: push,
        hasPushApi: push,
        hasServiceWorker: push,
        configured: configured,
        permission: permission,
        isIos: ios,
        standalone: standalone,
      );

  group('webPushStatus', () {
    test('app nativa: nada', () {
      expect(webPushStatus(env(isWeb: false)), WebPushStatus.notWeb);
    });

    test('Chrome sin preguntar todavía: se puede activar', () {
      expect(webPushStatus(chromeAndroid), WebPushStatus.canAsk);
    });

    test('permiso dado: activado', () {
      expect(webPushStatus(env(permission: 'granted')), WebPushStatus.enabled);
    });

    test('bloqueado manda aunque falte la config', () {
      expect(webPushStatus(env(permission: 'denied', configured: false)),
          WebPushStatus.blocked);
    });

    test('sin config de Firebase/VAPID: pendiente (no se ofrece el botón)', () {
      expect(webPushStatus(env(configured: false)), WebPushStatus.notConfigured);
      expect(webPushCopy(WebPushStatus.notConfigured).action, isNull);
    });

    test('iPhone en Safari normal: pedir instalarla en pantalla de inicio', () {
      expect(webPushStatus(env(ios: true, push: false)),
          WebPushStatus.iosNeedsInstall);
      expect(webPushCopy(WebPushStatus.iosNeedsInstall).body,
          contains('pantalla de inicio'));
      expect(webPushCopy(WebPushStatus.iosNeedsInstall).body, contains('16.4'));
    });

    test('iPhone instalada (16.4+): igual que Chrome', () {
      expect(webPushStatus(env(ios: true, standalone: true)),
          WebPushStatus.canAsk);
    });

    test('iPhone instalada pero iOS viejo (sin PushManager): sin soporte', () {
      expect(webPushStatus(env(ios: true, standalone: true, push: false)),
          WebPushStatus.unsupported);
    });

    test('navegador sin push: sin soporte', () {
      expect(webPushStatus(env(push: false)), WebPushStatus.unsupported);
    });
  });

  group('textos', () {
    test('botón y promesa honesta (voz solo con la app abierta)', () {
      final ask = webPushCopy(WebPushStatus.canAsk);
      expect(ask.action, 'Activar avisos de pago');
      expect(ask.body, contains('celular bloqueado'));
      final on = webPushCopy(WebPushStatus.enabled);
      expect(on.body, contains('la voz con el monto solo se oye con la app abierta'));
      expect(on.action, 'Probar la voz');
    });

    test('todos los estados web tienen título en español', () {
      for (final s in WebPushStatus.values.where((s) => s != WebPushStatus.notWeb)) {
        expect(webPushCopy(s).title, isNotEmpty, reason: '$s');
      }
    });
  });

  group('pickSpanishVoice', () {
    test('prefiere Colombia, luego Latinoamérica, luego cualquier español', () {
      expect(pickSpanishVoice(['en-US', 'es-ES', 'es-CO']), 'es-CO');
      expect(pickSpanishVoice(['es-ES', 'es-US', 'en-GB']), 'es-US');
      expect(pickSpanishVoice(['es_MX', 'es-ES']), 'es_MX');
      expect(pickSpanishVoice(['en-US', 'es-ES']), 'es-ES');
      expect(pickSpanishVoice(['en-US', 'fr-FR']), isNull);
      expect(pickSpanishVoice([]), isNull);
    });
  });

  group('SpokenPaymentGuard', () {
    test('un pago se dice una vez aunque lleguen push y consulta', () {
      final g = SpokenPaymentGuard();
      final t = DateTime(2026, 11, 19, 10);
      expect(g.shouldSpeak('o1', t), isTrue);
      expect(g.shouldSpeak('o1', t.add(const Duration(seconds: 3))), isFalse);
      expect(g.shouldSpeak('o2', t.add(const Duration(seconds: 3))), isTrue);
    });

    test('pasada la ventana, un pago nuevo del mismo pedido sí suena', () {
      final g = SpokenPaymentGuard(window: const Duration(seconds: 30));
      final t = DateTime(2026, 11, 19, 10);
      expect(g.shouldSpeak('o1', t), isTrue);
      expect(g.shouldSpeak('o1', t.add(const Duration(seconds: 31))), isTrue);
    });

    test('sin clave no se bloquea', () {
      final g = SpokenPaymentGuard();
      final t = DateTime(2026, 11, 19, 10);
      expect(g.shouldSpeak('', t), isTrue);
      expect(g.shouldSpeak('', t), isTrue);
    });
  });

  group('isFreshSwVoice', () {
    test('solo pedidos recientes del service worker', () {
      const now = 1000000;
      expect(isFreshSwVoice(now - 2000, now), isTrue);
      expect(isFreshSwVoice(now - 20000, now), isTrue);
      expect(isFreshSwVoice(now - 20001, now), isFalse, reason: 'celular desbloqueado tarde');
      expect(isFreshSwVoice(null, now), isFalse);
      expect(isFreshSwVoice(now + 3000, now), isTrue, reason: 'relojes casi iguales');
      expect(isFreshSwVoice(now + 60000, now), isFalse);
    });
  });
}
