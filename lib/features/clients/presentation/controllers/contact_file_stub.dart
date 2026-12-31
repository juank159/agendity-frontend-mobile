/// Abrir un archivo de contactos: solo en la web (las apps de Android y iPhone
/// leen la agenda directamente).
bool get contactFileSupported => false;

/// Ver `contact_file_web.dart`.
Future<List<int>?> pickContactFile() async => null;
