import 'package:flutter_test/flutter_test.dart';
import 'package:login_signup/features/clients/domain/entities/client_entity.dart';
import 'package:login_signup/features/clients/presentation/controllers/device_contacts.dart';
import 'package:login_signup/features/clients/presentation/controllers/device_contacts_search.dart';

void main() {
  const agenda = [
    ClientEntity(name: 'María', lastname: 'Gómez', phone: '+57 300 123 4567'),
    ClientEntity(name: 'Mario', lastname: 'Ruiz', phone: '310 555 0000'),
    ClientEntity(name: 'Mario', lastname: 'Ruiz', phone: '3105550000'),
    ClientEntity(name: 'Ana', phone: '3207778899'),
  ];

  DeviceContactsSearch search({
    bool granted = true,
    List<ClientEntity>? contacts = agenda,
    DeviceContactsMode mode = DeviceContactsMode.list,
  }) =>
      DeviceContactsSearch(
        mode: mode,
        hasPermission: () async => granted,
        read: () async => contacts,
        pick: ({bool multiple = false}) async => contacts,
      );

  test('sin permiso no lee la agenda y ofrece pedirlo', () async {
    var reads = 0;
    final contacts = DeviceContactsSearch(
      mode: DeviceContactsMode.list,
      hasPermission: () async => false,
      read: () async {
        reads++;
        return agenda;
      },
      pick: ({bool multiple = false}) async => null,
    );
    await contacts.loadIfAllowed();
    expect(reads, 0);
    expect(contacts.needsPermission.value, isTrue);
    expect(contacts.matches('mar', const []), isEmpty);

    expect(await contacts.requestAndLoad(), isTrue);
    expect(contacts.needsPermission.value, isFalse);
    expect(contacts.matches('mar', const []), hasLength(2));
  });

  test('el usuario niega el permiso', () async {
    final contacts = search(granted: false, contacts: null);
    expect(await contacts.requestAndLoad(), isFalse);
    expect(contacts.isReady.value, isFalse);
  });

  test('busca por nombre sin tildes ni mayúsculas y por teléfono', () async {
    final contacts = search();
    await contacts.loadIfAllowed();
    expect(contacts.matches('MARIA', const []).single.phone, '+573001234567');
    expect(contacts.matches('gomez', const []), hasLength(1));
    expect(contacts.matches('320 777', const []).single.name, 'Ana');
    expect(contacts.matches('', const []), isEmpty);
    expect(contacts.matches('zzz', const []), isEmpty);
  });

  test('no repite teléfonos ni ofrece a quien ya es cliente', () async {
    final contacts = search();
    await contacts.loadIfAllowed();
    expect(contacts.matches('mario', const []), hasLength(1));
    const known = [ClientEntity(id: '1', name: 'Mari', phone: '3001234567')];
    expect(contacts.matches('mar', known).map((c) => c.name), ['Mario']);
  });

  test('en computador no hay contactos', () async {
    final contacts = search(mode: DeviceContactsMode.none);
    await contacts.loadIfAllowed();
    expect(contacts.needsPermission.value, isFalse);
    expect(await contacts.requestAndLoad(), isFalse);
    expect(await contacts.pick(), isEmpty);
  });

  test('en la web solo hay selector del sistema', () async {
    final contacts = search(mode: DeviceContactsMode.picker);
    await contacts.loadIfAllowed();
    expect(contacts.isReady.value, isFalse);
    expect(await contacts.pick(multiple: true), hasLength(4));
  });
}
