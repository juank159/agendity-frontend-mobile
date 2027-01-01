import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:login_signup/features/clients/domain/usecases/vcard_parser.dart';

void main() {
  test('archivo de iPhone: varios contactos, etiquetas y foto', () {
    final photo = List.filled(400, ' ${'A' * 74}').join('\r\n');
    final contacts = VCardParser.parse('BEGIN:VCARD\r\nVERSION:3.0\r\n'
        'PRODID:-//Apple Inc.//iPhone OS 26.1//EN\r\n'
        'N:Pérez;Ana;María;;\r\nFN:Ana María Pérez\r\n'
        'item1.EMAIL;type=INTERNET;type=pref:ana@mail.com\r\n'
        'TEL;type=HOME;type=VOICE:607 571 2233\r\n'
        'TEL;type=CELL;type=VOICE;type=pref:+57 300 123 4567\r\n'
        'PHOTO;ENCODING=b;TYPE=JPEG:/9j/4AAQ\r\n$photo\r\n'
        'END:VCARD\r\n'
        'BEGIN:VCARD\r\nVERSION:3.0\r\nN:;;;;\r\nFN:Taller El Sol\r\n'
        'ORG:Taller El Sol;\r\nTEL;type=IPHONE:3105550000\r\nEND:VCARD\r\n'
        'BEGIN:VCARD\r\nVERSION:3.0\r\nN:Sin;Teléfono;;;\r\nEND:VCARD\r\n');
    expect(contacts, hasLength(2));
    expect(contacts.first.name, 'ANA MARIA');
    expect(contacts.first.lastname, 'PEREZ');
    expect(contacts.first.phone, '+57 300 123 4567');
    expect(contacts.first.email, 'ana@mail.com');
    expect(contacts.first.isFromDevice, isTrue);
    expect(contacts.last.fullName, 'TALLER EL SOL');
  });

  test('Android antiguo (2.1): quoted-printable partido en dos líneas', () {
    final contacts = VCardParser.parse('BEGIN:VCARD\nVERSION:2.1\n'
        'N;CHARSET=UTF-8;ENCODING=QUOTED-PRINTABLE:G=C3=B3mez;Mar=\n=C3=ADa;;;\n'
        'TEL;CELL:300-123-4567\nEND:VCARD\n');
    expect(contacts.single.fullName, 'MARIA GOMEZ');
  });

  test('versión 4.0: teléfono como tel: y comas escapadas', () {
    final contacts = VCardParser.parse('BEGIN:VCARD\nVERSION:4.0\n'
        r'N:Ruiz\, hijo;Luis;;;'
        '\nTEL;VALUE=uri;TYPE="voice,cell":tel:+573109998877;ext=1\nEND:VCARD');
    expect(contacts.single.lastname, 'RUIZ, HIJO');
    expect(contacts.single.phone, '+573109998877');
  });

  test('no repite un número con y sin +57, y ordena por nombre', () {
    String card(String name, String phone) =>
        'BEGIN:VCARD\nN:;$name;;;\nTEL:$phone\nEND:VCARD\n';
    final contacts = VCardParser.parse(card('Zoe', '3001112233') +
        card('Ana', '3004445566') +
        card('Zoe 2', '+57 300 111 2233'));
    expect(contacts.map((c) => c.name), ['ANA', 'ZOE']);
  });

  test('otras codificaciones y archivos que no son de contactos', () {
    const card = 'BEGIN:VCARD\nN:;Iván;;;\nTEL:3001112233\nEND:VCARD';
    expect(VCardParser.parseBytes(latin1.encode(card)).single.name, 'IVAN');
    expect(VCardParser.parseBytes([0xEF, 0xBB, 0xBF, ...utf8.encode(card)]),
        hasLength(1));
    expect(VCardParser.parseBytes([0xFF, 0xFE, for (final c in card.codeUnits) ...[c & 0xFF, c >> 8]])
        .single.name, 'IVAN');
    expect(VCardParser.parse(''), isEmpty);
    expect(VCardParser.parse('nombre,telefono\nAna,300'), isEmpty);
    expect(VCardParser.parse('BEGIN:VCARD\nTEL:3001112233'), isEmpty);
  });
}
