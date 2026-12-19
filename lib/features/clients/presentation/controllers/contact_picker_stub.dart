/// Selector de contactos del navegador: fuera de la web no existe.
bool get contactPickerSupported => false;

/// Ver `contact_picker_web.dart`.
Future<List<Map<String, String?>>?> pickBrowserContacts(
        {bool multiple = false}) async =>
    null;
