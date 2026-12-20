import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:login_signup/core/services/payment_alert_rules.dart';
import 'package:login_signup/firebase_options.dart';

/// Guardias de los avisos web (D.11c). Los límites conocidos de Menú Plat:
/// - la versión del SDK de JavaScript del service worker debe ser la misma
///   que usa FlutterFire en la página (`firebase_core_web`);
/// - el service worker y la app deben hablar del mismo proyecto de Firebase.
void main() {
  final worker = File('web/firebase-messaging-sw.js').readAsStringSync();
  final config = File('web/firebase-config.js').readAsStringSync();

  String? configValue(String key) =>
      RegExp("$key:\\s*'([^']*)'").firstMatch(config)?.group(1);

  test('firebase-config.js = sección web de firebase_options.dart', () {
    const web = DefaultFirebaseOptions.web;
    expect(configValue('apiKey'), web.apiKey);
    expect(configValue('appId'), web.appId);
    expect(configValue('messagingSenderId'), web.messagingSenderId);
    expect(configValue('projectId'), web.projectId);
    expect(configValue('authDomain'), web.authDomain);
    expect(configValue('storageBucket'), web.storageBucket);
  });

  test('la clave VAPID no va en los archivos web (llega por --dart-define)',
      () {
    expect(config.contains('vapidKey:'), isFalse);
  });

  test('el SDK de JS del service worker es el de firebase_core_web', () {
    final packages = jsonDecode(
            File('.dart_tool/package_config.json').readAsStringSync())
        as Map<String, dynamic>;
    final core = (packages['packages'] as List)
        .cast<Map<String, dynamic>>()
        .firstWhere((p) => p['name'] == 'firebase_core_web');
    // `rootUri` es absoluto (caché de pub) o relativo a `.dart_tool/`.
    var root = core['rootUri'] as String;
    if (!root.endsWith('/')) root = '$root/';
    final source = File.fromUri(Directory('.dart_tool')
            .absolute
            .uri
            .resolve(root)
            .resolve('lib/src/firebase_sdk_version.dart'))
        .readAsStringSync();
    final expected = RegExp("supportedFirebaseJsSdkVersion = '([^']+)'")
        .firstMatch(source)!
        .group(1);
    final used = RegExp("FIREBASE_SDK_VERSION = '([^']+)'")
        .firstMatch(worker)!
        .group(1);
    expect(used, expected,
        reason: 'subir FIREBASE_SDK_VERSION en web/firebase-messaging-sw.js');
  });

  test('el service worker carga la config y usa los mismos nombres que Dart',
      () {
    expect(worker, contains("'firebase-config.js'"));
    expect(worker, contains('self.AGENDITY_FIREBASE'));
    expect(config, contains('self.AGENDITY_FIREBASE'));
    // Mismo tipo de mensaje y mismo aviso a la página que espera Dart
    // (`payment_alert_rules.dart`, `web_push_bridge_web.dart`).
    expect(worker, contains("'$kPaymentConfirmedType'"));
    expect(worker, contains("type: 'agendity-voice'"));
    expect(
        File('lib/core/services/browser/web_push_bridge_web.dart')
            .readAsStringSync(),
        contains("'agendity-voice'"));
  });

  test('Android: el canal y el sonido de pagos existen con el mismo nombre',
      () {
    final kotlin = File(
            'android/app/src/main/kotlin/com/example/login_signup/MainApplication.kt')
        .readAsStringSync();
    expect(kotlin, contains('"$kPaymentChannelId"'));
    expect(kotlin, contains('R.raw.$kPaymentSoundRaw'));
    expect(
        File('android/app/src/main/res/raw/$kPaymentSoundRaw.wav').existsSync(),
        isTrue);
    expect(
        File('android/app/src/main/AndroidManifest.xml').readAsStringSync(),
        contains('android:name=".MainApplication"'));
    expect(File('assets/sounds/$kPaymentSoundRaw.wav').existsSync(), isTrue);
  });
}
