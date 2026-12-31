import 'package:flutter/foundation.dart';
import 'package:flutter_contacts/flutter_contacts.dart';
import 'package:login_signup/features/clients/domain/entities/client_entity.dart';
import 'package:permission_handler/permission_handler.dart';

import 'contact_picker_stub.dart'
    if (dart.library.js_interop) 'contact_picker_web.dart';

/// Cómo se llega a los contactos del dispositivo.
enum DeviceContactsMode {
  /// Android y iPhone (app): se leen todos y se busca en ellos al escribir.
  list,

  /// Web con selector de contactos (Chrome en Android): el usuario elige en
  /// la hoja del sistema; el navegador no deja leer la agenda completa.
  picker,

  /// Sin contactos: computador (Windows, Mac) y navegadores sin selector.
  none,
}

DeviceContactsMode get deviceContactsMode {
  if (kIsWeb) {
    return contactPickerSupported
        ? DeviceContactsMode.picker
        : DeviceContactsMode.none;
  }
  return switch (defaultTargetPlatform) {
    TargetPlatform.android || TargetPlatform.iOS => DeviceContactsMode.list,
    _ => DeviceContactsMode.none,
  };
}

/// `true` si ya hay permiso para leer los contactos, todos o los que el
/// usuario eligió compartir (iOS 18). No lo pide.
Future<bool> hasDeviceContactsPermission() async {
  if (deviceContactsMode != DeviceContactsMode.list) return false;
  final status = await Permission.contacts.status;
  return status.isGranted || status.isLimited;
}

/// Contactos del teléfono con al menos un número, como clientes sin `id`
/// (los use cases los validan y normalizan). Pide el permiso si falta.
/// `null` sin permiso o donde no se puede leer la agenda.
Future<List<ClientEntity>?> readDeviceContacts() async {
  if (deviceContactsMode != DeviceContactsMode.list) return null;
  if (!await FlutterContacts.requestPermission(readonly: true)) return null;
  final contacts =
      await FlutterContacts.getContacts(withProperties: true, withPhoto: false);
  return [
    for (final contact in contacts)
      if (contact.phones.isNotEmpty)
        ClientEntity(
          name: contact.name.first.isEmpty && contact.name.last.isEmpty
              ? contact.displayName
              : contact.name.first,
          lastname: contact.name.last,
          email: contact.emails.isEmpty ? null : contact.emails.first.address,
          phone: contact.phones.first.number,
          isFromDevice: true,
          deviceContactId: contact.id,
        ),
  ];
}

/// Abre el selector de contactos del navegador ([DeviceContactsMode.picker])
/// y devuelve los elegidos que tienen teléfono. `null` si no hay selector;
/// vacío si el usuario canceló.
Future<List<ClientEntity>?> pickDeviceContacts({bool multiple = false}) async {
  final picked = await pickBrowserContacts(multiple: multiple);
  if (picked == null) return null;
  return [
    for (final contact in picked)
      if ((contact['phone'] ?? '').trim().isNotEmpty)
        ClientEntity(
          name: (contact['name'] ?? '').trim(),
          email: contact['email'],
          phone: contact['phone']!,
          isFromDevice: true,
        ),
  ];
}
