import 'dart:js_interop';
import 'dart:js_interop_unsafe';

/// Contact Picker API (`navigator.contacts.select`). Hoy solo la tiene Chrome
/// en Android; en iPhone y en computador no existe.
JSObject? get _contacts {
  final navigator = globalContext.getProperty<JSObject?>('navigator'.toJS);
  if (navigator == null || !navigator.has('contacts')) return null;
  if (!globalContext.has('ContactsManager')) return null;
  return navigator.getProperty<JSObject?>('contacts'.toJS);
}

bool get contactPickerSupported => _contacts != null;

/// Abre el selector de contactos del sistema. Devuelve `name`, `phone` y
/// `email` de cada contacto elegido; `null` si no hay selector; vacío si el
/// usuario canceló. El navegador solo entrega lo que el usuario elige.
Future<List<Map<String, String?>>?> pickBrowserContacts(
    {bool multiple = false}) async {
  final contacts = _contacts;
  if (contacts == null) return null;
  final options = JSObject()..setProperty('multiple'.toJS, multiple.toJS);
  JSArray<JSObject> picked;
  try {
    picked = await _select(contacts, ['name', 'tel', 'email'], options);
  } catch (_) {
    // Algún navegador no ofrece `email`: se pide lo mínimo.
    try {
      picked = await _select(contacts, ['name', 'tel'], options);
    } catch (_) {
      return const [];
    }
  }
  return [
    for (final contact in picked.toDart)
      {
        'name': _first(contact, 'name'),
        'phone': _first(contact, 'tel'),
        'email': _first(contact, 'email'),
      },
  ];
}

Future<JSArray<JSObject>> _select(
        JSObject contacts, List<String> properties, JSObject options) =>
    contacts
        .callMethod<JSPromise<JSArray<JSObject>>>('select'.toJS,
            [for (final p in properties) p.toJS].toJS, options)
        .toDart;

String? _first(JSObject contact, String property) {
  if (!contact.has(property)) return null;
  final values = contact.getProperty<JSArray<JSString>?>(property.toJS);
  if (values == null) return null;
  final list = values.toDart;
  return list.isEmpty ? null : list.first.toDart;
}
