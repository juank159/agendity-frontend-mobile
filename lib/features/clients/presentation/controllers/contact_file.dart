import 'package:login_signup/features/clients/domain/entities/client_entity.dart';
import 'package:login_signup/features/clients/domain/usecases/vcard_parser.dart';

import 'contact_file_stub.dart'
    if (dart.library.js_interop) 'contact_file_web.dart';

/// Lee un archivo de contactos elegido por el usuario. `null` si canceló;
/// vacío si el archivo no trae contactos con teléfono.
typedef ContactFileReader = Future<List<ClientEntity>?> Function();

/// La de este dispositivo; `null` donde no se ofrece (apps instaladas).
ContactFileReader? get deviceContactFileReader =>
    contactFileSupported ? _readContactFile : null;

Future<List<ClientEntity>?> _readContactFile() async {
  final bytes = await pickContactFile();
  return bytes == null ? null : VCardParser.parseBytes(bytes);
}
