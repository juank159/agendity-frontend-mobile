import 'package:get/get.dart';
import 'package:login_signup/features/clients/domain/entities/client_entity.dart';
import 'package:login_signup/features/clients/domain/usecases/client_rules.dart';

import 'device_contacts.dart';

/// Búsqueda en vivo en los contactos del teléfono, sin importarlos: al
/// escribir en un buscador de clientes se ofrecen también los contactos que
/// coinciden y aún no son clientes; al elegir uno se crea el cliente.
///
/// En la app ([DeviceContactsMode.list]) la agenda se lee una vez y se filtra
/// en memoria. En la web ([DeviceContactsMode.picker]) solo existe [pick].
class DeviceContactsSearch {
  static const maxMatches = 15;

  final DeviceContactsMode mode;
  final Future<bool> Function() _hasPermission;
  final Future<List<ClientEntity>?> Function() _read;
  final Future<List<ClientEntity>?> Function({bool multiple}) _pick;

  DeviceContactsSearch({
    required this.mode,
    required Future<bool> Function() hasPermission,
    required Future<List<ClientEntity>?> Function() read,
    required Future<List<ClientEntity>?> Function({bool multiple}) pick,
  })  : _hasPermission = hasPermission,
        _read = read,
        _pick = pick;

  /// La del dispositivo en que corre la app.
  factory DeviceContactsSearch.device() => DeviceContactsSearch(
        mode: deviceContactsMode,
        hasPermission: hasDeviceContactsPermission,
        read: readDeviceContacts,
        pick: pickDeviceContacts,
      );

  /// Sin contactos (pruebas y computador).
  factory DeviceContactsSearch.none() => DeviceContactsSearch(
        mode: DeviceContactsMode.none,
        hasPermission: () async => false,
        read: () async => null,
        pick: ({bool multiple = false}) async => null,
      );

  final contacts = <ClientEntity>[].obs;

  /// La agenda ya está en memoria.
  final isReady = false.obs;

  /// Falta el permiso: la UI ofrece "Buscar también en mis contactos".
  final needsPermission = false.obs;

  bool get canList => mode == DeviceContactsMode.list;
  bool get canPick => mode == DeviceContactsMode.picker;

  /// Lee la agenda si ya hay permiso; si no, deja [needsPermission].
  Future<void> loadIfAllowed() async {
    if (!canList || isReady.value) return;
    try {
      if (await _hasPermission()) {
        await _load();
      } else {
        needsPermission.value = true;
      }
    } catch (_) {
      needsPermission.value = true;
    }
  }

  /// Pide el permiso y lee la agenda. `false` si el usuario no lo dio.
  Future<bool> requestAndLoad() async {
    if (!canList) return false;
    try {
      return await _load();
    } catch (_) {
      return false;
    }
  }

  Future<bool> _load() async {
    final read = await _read();
    if (read == null) {
      needsPermission.value = true;
      return false;
    }
    contacts.assignAll(read.map(ClientRules.normalize));
    needsPermission.value = false;
    isReady.value = true;
    return true;
  }

  /// Selector del navegador. Vacío si canceló o no hay selector.
  Future<List<ClientEntity>> pick({bool multiple = false}) async {
    if (!canPick) return const [];
    try {
      return (await _pick(multiple: multiple) ?? const [])
          .map(ClientRules.normalize)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// Contactos que coinciden con [query] (nombre o teléfono) y cuyo teléfono
  /// no es el de ninguno de [known]. Sin texto no se ofrece ninguno: la
  /// agenda entera no es una lista de clientes.
  List<ClientEntity> matches(String query, Iterable<ClientEntity> known) {
    final text = _fold(query);
    if (text.isEmpty || !isReady.value) return const [];
    final digits = query.replaceAll(RegExp(r'\D'), '');
    final knownPhones = {for (final client in known) _phoneKey(client.phone)};
    final seen = <String>{};
    final found = <ClientEntity>[];
    for (final contact in contacts) {
      final key = _phoneKey(contact.phone);
      if (key.isEmpty || knownPhones.contains(key)) continue;
      final byName = _fold(contact.fullName).contains(text);
      final byPhone = digits.length >= 3 && key.contains(digits);
      if (!byName && !byPhone) continue;
      if (!seen.add(key)) continue;
      found.add(contact);
      if (found.length == maxMatches) break;
    }
    return found;
  }

  /// Los últimos 10 dígitos: `+57 300 123 4567` y `3001234567` son el mismo.
  static String _phoneKey(String phone) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    return digits.length > 10 ? digits.substring(digits.length - 10) : digits;
  }

  static const _accents = {
    'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u', 'ü': 'u', 'ñ': 'n',
  };

  static String _fold(String text) => text
      .trim()
      .toLowerCase()
      .split('')
      .map((char) => _accents[char] ?? char)
      .join();
}
