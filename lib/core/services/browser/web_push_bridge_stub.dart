import '../web_push_rules.dart';

WebPushEnv readWebPushEnv({required bool configured}) =>
    const WebPushEnv(isWeb: false);

Future<String> requestWebNotificationPermission() async => 'unsupported';

void installWebSpeechUnlock() {}

void listenServiceWorkerVoice(void Function(String voice, String key, int? sentAtMs) onVoice) {}

Future<bool> speakInBrowser(String text) async => false;
