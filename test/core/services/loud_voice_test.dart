import 'package:flutter_test/flutter_test.dart';
import 'package:login_signup/core/services/loud_voice.dart';

void main() {
  late double volume;
  late List<String> log;

  setUp(() {
    volume = 0.4;
    log = [];
    LoudVoice.enabledOverride = true;
    LoudVoice.readVolume = () async => volume;
    LoudVoice.writeVolume = (v) async {
      volume = v;
      log.add('vol ${v.toStringAsFixed(1)}');
    };
  });

  tearDown(() {
    LoudVoice.enabledOverride = null;
    LoudVoice.readVolume = null;
    LoudVoice.writeVolume = null;
    LoudVoice.boostedOverride = null;
  });

  test('voz amplificada: si el equipo la tiene se usa; si no, la de siempre', () async {
    Future<void> hablar() => LoudVoice.say(() async {
          if (!await LoudVoice.speakBoosted('Recibiste 50000 pesos')) {
            log.add('voz normal');
          }
        });
    LoudVoice.boostedOverride = (t) async {
      log.add('amplificada: $t');
      return true;
    };
    await hablar();
    LoudVoice.boostedOverride = (_) async => false;
    await hablar();
    expect(log, [
      'vol 1.0',
      'amplificada: Recibiste 50000 pesos',
      'vol 0.4',
      'vol 1.0',
      'voz normal',
      'vol 0.4',
    ]);
  });

  test('sube al máximo para hablar y vuelve a como estaba', () async {
    await LoudVoice.say(() async {
      log.add('habla a ${volume.toStringAsFixed(1)}');
    });
    expect(log, ['vol 1.0', 'habla a 1.0', 'vol 0.4']);
    expect(volume, 0.4);
  });

  test('ya estaba al máximo: no toca nada', () async {
    volume = 1.0;
    await LoudVoice.say(() async => log.add('habla'));
    expect(log, ['habla']);
  });

  test('si hablar falla, igual devuelve el volumen', () async {
    await expectLater(
      LoudVoice.say(() async => throw StateError('sin voz')),
      throwsStateError,
    );
    expect(volume, 0.4);
  });

  test('dos pagos seguidos: uno detrás del otro y el volumen termina como estaba', () async {
    final a = LoudVoice.say(() async {
      log.add('A empieza');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      log.add('A termina');
    });
    final b = LoudVoice.say(() async => log.add('B'));
    await Future.wait([a, b]);
    expect(log, ['vol 1.0', 'A empieza', 'A termina', 'vol 0.4', 'vol 1.0', 'B', 'vol 0.4']);
    expect(volume, 0.4);
  });

  test('si el equipo no deja tocar el volumen, se habla igual', () async {
    LoudVoice.writeVolume = (_) async => throw StateError('no permitido');
    await LoudVoice.say(() async => log.add('habla'));
    expect(log, ['habla']);
  });

  test('fuera de Android no toca el volumen', () async {
    LoudVoice.enabledOverride = false;
    await LoudVoice.say(() async => log.add('habla'));
    expect(log, ['habla']);
    expect(volume, 0.4);
  });
}
