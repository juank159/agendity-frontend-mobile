import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// La voz de los pagos en la PWA quedaba muda en iPhone: se intentaba
/// desbloquear en `pointerdown`, que con el dedo no cuenta como gesto del
/// usuario, y se daba por desbloqueada sin comprobarlo. El archivo usa
/// `package:web` y no carga en la VM: se vigila el texto.
void main() {
  final src = File('lib/core/services/browser/web_push_bridge_web.dart')
      .readAsStringSync();
  final events = RegExp(r"_speechUnlockEvents = \[([^\]]*)\]").firstMatch(src)?.group(1) ?? '';

  test('la voz se desbloquea al levantar el dedo, no al apoyarlo', () {
    expect(events, contains("'touchend'"));
    expect(events, contains("'click'"));
    expect(events, isNot(contains('pointerdown')));
    expect(events, isNot(contains('touchstart')));
  });

  test('solo se da por desbloqueada cuando el navegador lo confirma', () {
    expect(RegExp(r'_speechUnlocked = true').allMatches(src), hasLength(1));
    expect(src, contains('u.onstart = ok;'));
  });
}
