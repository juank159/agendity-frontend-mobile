import 'dart:convert';

import 'package:login_signup/core/utils/plain_text.dart';
import 'package:login_signup/features/clients/domain/entities/client_entity.dart';

/// Lee un archivo de contactos (`.vcf`, vCard 2.1, 3.0 y 4.0): el que exportan
/// iPhone, iCloud, Android y Google. Un archivo puede traer toda la agenda.
///
/// Devuelve los contactos con teléfono, como clientes sin `id` (los use cases
/// los validan y normalizan), ordenados por nombre y sin repetir número.
abstract final class VCardParser {
  /// Bytes del archivo: UTF-8 (lo normal), UTF-16 con marca o Latin-1.
  static List<ClientEntity> parseBytes(List<int> bytes) =>
      parse(_decode(bytes));

  static List<ClientEntity> parse(String content) {
    final found = <ClientEntity>[];
    final phones = <String>{};
    _Card? card;
    for (final line in _lines(content)) {
      final property = _Property.tryParse(line);
      if (property == null) continue;
      if (property.name == 'BEGIN') {
        card = _Card();
      } else if (property.name == 'END') {
        final client = card?.toClient();
        card = null;
        if (client != null && phones.add(_phoneKey(client.phone))) {
          found.add(client);
        }
      } else {
        card?.add(property);
      }
    }
    return found
      ..sort((a, b) {
        // Los que no tienen nombre, al final.
        final named = hasLetters(a.name);
        if (named != hasLetters(b.name)) return named ? -1 : 1;
        return a.fullName.compareTo(b.fullName);
      });
  }

  static String _decode(List<int> bytes) {
    if (bytes.length >= 2) {
      final little = bytes[0] == 0xFF && bytes[1] == 0xFE;
      final big = bytes[0] == 0xFE && bytes[1] == 0xFF;
      if (little || big) {
        return String.fromCharCodes([
          for (var i = 2; i + 1 < bytes.length; i += 2)
            little
                ? bytes[i] | bytes[i + 1] << 8
                : bytes[i] << 8 | bytes[i + 1],
        ]);
      }
    }
    try {
      return utf8.decode(bytes);
    } on FormatException {
      return latin1.decode(bytes);
    }
  }

  /// Líneas completas: une las partidas (las que siguen con un espacio y las
  /// de quoted-printable que acaban en `=`). Las fotos se descartan sin
  /// juntarlas: ocupan casi todo el archivo.
  static Iterable<String> _lines(String content) sync* {
    final text = content.startsWith('\uFEFF') ? content.substring(1) : content;
    final buffer = StringBuffer();
    var hasLine = false;
    var skipping = false;
    var quoted = false;
    var softBreak = false;
    for (final raw in const LineSplitter().convert(text)) {
      if (softBreak) {
        softBreak = raw.endsWith('=');
        buffer.write(softBreak ? raw.substring(0, raw.length - 1) : raw);
        continue;
      }
      if (raw.startsWith(' ') || raw.startsWith('\t')) {
        if (!skipping && hasLine) buffer.write(raw.substring(1));
        continue;
      }
      if (hasLine) yield buffer.toString();
      buffer.clear();
      hasLine = false;
      skipping = _binary.hasMatch(raw);
      if (skipping || raw.isEmpty) continue;
      hasLine = true;
      quoted = _quotedPrintable.hasMatch(raw);
      softBreak = quoted && raw.endsWith('=');
      buffer.write(softBreak ? raw.substring(0, raw.length - 1) : raw);
    }
    if (hasLine) yield buffer.toString();
  }

  static final _binary =
      RegExp(r'^(?:[\w-]+\.)?(?:PHOTO|LOGO|SOUND|KEY)[;:]', caseSensitive: false);
  static final _quotedPrintable =
      RegExp(r'^[^:]*QUOTED-PRINTABLE[^:]*:', caseSensitive: false);

  /// Los últimos 10 dígitos: `+57 300 123 4567` y `3001234567` son el mismo.
  static String _phoneKey(String phone) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    return digits.length > 10 ? digits.substring(digits.length - 10) : digits;
  }
}

/// `item1.TEL;TYPE=CELL:+57 300…` → nombre `TEL`, parámetros y valor.
class _Property {
  final String name;
  final String params;
  final String value;

  const _Property(this.name, this.params, this.value);

  static _Property? tryParse(String line) {
    final colon = _colon(line);
    if (colon <= 0) return null;
    final head = line.substring(0, colon);
    final semicolon = head.indexOf(';');
    var name = semicolon < 0 ? head : head.substring(0, semicolon);
    name = name.substring(name.lastIndexOf('.') + 1).trim().toUpperCase();
    final params =
        semicolon < 0 ? '' : head.substring(semicolon + 1).toUpperCase();
    var value = line.substring(colon + 1);
    if (params.contains('QUOTED-PRINTABLE')) value = _unquote(value);
    return _Property(name, params, value);
  }

  /// Los dos puntos que separan el valor (no los de un parámetro entre
  /// comillas).
  static int _colon(String line) {
    var inQuotes = false;
    for (var i = 0; i < line.length; i++) {
      final char = line[i];
      if (char == '"') inQuotes = !inQuotes;
      if (char == ':' && !inQuotes) return i;
    }
    return -1;
  }

  static String _unquote(String value) {
    final bytes = <int>[];
    for (var i = 0; i < value.length; i++) {
      final code = value[i] == '=' && i + 2 < value.length
          ? int.tryParse(value.substring(i + 1, i + 3), radix: 16)
          : null;
      if (code != null) {
        bytes.add(code);
        i += 2;
      } else {
        bytes.addAll(utf8.encode(value[i]));
      }
    }
    return utf8.decode(bytes, allowMalformed: true);
  }

  /// Partes separadas por `;` sin escapar, ya sin barras.
  List<String> get parts {
    final parts = <String>[];
    final part = StringBuffer();
    for (var i = 0; i < value.length; i++) {
      final char = value[i];
      if (char == r'\' && i + 1 < value.length) {
        final next = value[++i];
        part.write(next == 'n' || next == 'N' ? ' ' : next);
      } else if (char == ';') {
        parts.add(part.toString().trim());
        part.clear();
      } else {
        part.write(char);
      }
    }
    return parts..add(part.toString().trim());
  }

  String get text => parts.join(' ').trim();
}

class _Card {
  static const _minDigits = 10;

  List<String> _name = const [];
  String _fullName = '';
  String _company = '';
  String? _email;
  String? _phone;
  int _phoneRank = 0;

  void add(_Property property) {
    switch (property.name) {
      case 'N':
        _name = property.parts;
      case 'FN':
        _fullName = property.text;
      case 'ORG':
        _company = property.parts.first;
      case 'EMAIL':
        if (property.text.isNotEmpty) _email ??= property.text;
      case 'TEL':
        _addPhone(property);
    }
  }

  /// Se queda con el celular; si no hay, con un número completo; si no, con
  /// el primero (quien importa verá por qué no sirve).
  void _addPhone(_Property property) {
    // En 4.0 puede venir como `tel:+57…;ext=1`: sirve lo de antes del `;`.
    var phone = property.parts.first;
    if (phone.toLowerCase().startsWith('tel:')) phone = phone.substring(4);
    final digits = phone.replaceAll(RegExp(r'\D'), '').length;
    if (digits == 0) return;
    final mobile = property.params.contains('CELL') ||
        property.params.contains('IPHONE');
    final rank = digits < _minDigits ? 1 : (mobile ? 3 : 2);
    if (rank <= _phoneRank) return;
    _phone = phone;
    _phoneRank = rank;
  }

  String _part(int index) => index < _name.length ? _name[index] : '';

  ClientEntity? toClient() {
    final phone = _phone;
    if (phone == null) return null;
    var name = clientName('${_part(1)} ${_part(2)}');
    var lastname = clientName(_part(0));
    if (name.isEmpty) {
      name = [lastname, _fullName, _company, phone]
          .map(clientName)
          .firstWhere((option) => option.isNotEmpty, orElse: () => phone);
      lastname = '';
    }
    return ClientEntity(
      name: name,
      lastname: lastname,
      email: _email,
      phone: phone,
      isFromDevice: true,
    );
  }
}
