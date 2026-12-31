import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:login_signup/core/services/local_time_zone_messenger.dart';
import 'package:login_signup/core/utils/business_time_zone.dart';
import 'package:timezone/timezone.dart' as tz;

class _Inner implements BinaryMessenger {
  final sent = <String>[];

  @override
  Future<ByteData?>? send(String channel, ByteData? message) {
    sent.add(channel);
    return Future.value();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

ByteData _key(String key) => ByteData.sublistView(utf8.encode(key));

void main() {
  test('la base de zonas sale de la memoria, completa y una sola vez',
      () async {
    final inner = _Inner();
    var built = 0;
    final messenger = LocalTimeZoneMessenger(inner, database: () {
      built++;
      return BusinessTimeZone.databaseBytes();
    });
    BusinessTimeZone.ensureInitialized();
    final before = tz.timeZoneDatabase.locations.length;

    final data = await messenger.send(
        'flutter/assets', _key(LocalTimeZoneMessenger.assetKey));
    await messenger.send(
        'flutter/assets', _key(LocalTimeZoneMessenger.assetKey));
    expect(inner.sent, isEmpty);
    expect(built, 1);

    // Así la carga el calendario: no se pierde ninguna zona ni sus horas.
    tz.initializeDatabase(data!.buffer.asUint8List());
    expect(tz.timeZoneDatabase.locations.length, before);
    expect(
        BusinessTimeZone.toInstant(DateTime(2030, 1, 9, 8)),
        DateTime.utc(2030, 1, 9, 13));
  });

  test('los demás recursos y canales pasan tal cual', () async {
    final inner = _Inner();
    final messenger = LocalTimeZoneMessenger(inner);
    await messenger.send('flutter/assets', _key('assets/images/logo.png'));
    await messenger.send('flutter/platform', null);
    expect(inner.sent, ['flutter/assets', 'flutter/platform']);
  });
}
