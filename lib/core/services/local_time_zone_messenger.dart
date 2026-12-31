import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:login_signup/core/utils/business_time_zone.dart';

/// Binding de la app: el de Flutter con [LocalTimeZoneMessenger].
class AppBinding extends WidgetsFlutterBinding {
  static bool _created = false;

  static WidgetsBinding ensureInitialized() {
    if (!_created) {
      _created = true;
      AppBinding();
    }
    return WidgetsBinding.instance;
  }

  @override
  BinaryMessenger createBinaryMessenger() =>
      LocalTimeZoneMessenger(super.createBinaryMessenger());
}

/// Entrega la base de zonas horarias desde la memoria de la app.
///
/// `SfCalendar` pide el recurso [assetKey] **cada vez que se monta** (abrir
/// la agenda, cambiar de vista o de día) y no pinta ninguna cita hasta
/// tenerlo. En la web es una descarga de 443 KB que tardaba segundos: la cita
/// recién creada "no aparecía". La app ya lleva esa misma base compilada
/// (`BusinessTimeZone`), así que se responde con ella, también sin conexión.
/// El resto de mensajes pasa tal cual.
class LocalTimeZoneMessenger implements BinaryMessenger {
  static const assetKey = 'packages/timezone/data/latest_all.tzf';
  static const _assetsChannel = 'flutter/assets';

  final BinaryMessenger _inner;
  final ByteData Function() _database;
  ByteData? _cached;

  LocalTimeZoneMessenger(this._inner,
      {ByteData Function() database = BusinessTimeZone.databaseBytes})
      : _database = database;

  @override
  Future<ByteData?>? send(String channel, ByteData? message) {
    if (channel == _assetsChannel &&
        message != null &&
        utf8.decode(Uint8List.sublistView(message), allowMalformed: true) ==
            assetKey) {
      return Future.value(_cached ??= _database());
    }
    return _inner.send(channel, message);
  }

  @override
  void setMessageHandler(String channel, MessageHandler? handler) =>
      _inner.setMessageHandler(channel, handler);

  @override
  // ignore: deprecated_member_use
  Future<void> handlePlatformMessage(String channel, ByteData? data,
          ui.PlatformMessageResponseCallback? callback) =>
      // ignore: deprecated_member_use
      _inner.handlePlatformMessage(channel, data, callback);
}
