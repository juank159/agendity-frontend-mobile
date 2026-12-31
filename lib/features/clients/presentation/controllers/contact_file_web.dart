import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

bool get contactFileSupported => true;

/// Pide un archivo `.vcf` y devuelve sus bytes; `null` si se cancela. Hay que
/// llamarlo desde un toque, sin esperas antes: iPhone no abre el selector si
/// no.
Future<List<int>?> pickContactFile() {
  final done = Completer<List<int>?>();
  final input = web.document.createElement('input') as web.HTMLInputElement
    ..type = 'file'
    ..accept = '.vcf,.vcard,text/vcard,text/x-vcard,text/directory';
  input.style.display = 'none';

  void finish(List<int>? bytes) {
    input.remove();
    if (!done.isCompleted) done.complete(bytes);
  }

  Future<void> read() async {
    final file = input.files?.item(0);
    if (file == null) return finish(null);
    try {
      finish((await file.arrayBuffer().toDart).toDart.asUint8List());
    } catch (error, stack) {
      input.remove();
      if (!done.isCompleted) done.completeError(error, stack);
    }
  }

  void onChange(web.Event event) => read().ignore();
  void onCancel(web.Event event) => finish(null);
  input.addEventListener('change', onChange.toJS);
  input.addEventListener('cancel', onCancel.toJS);
  web.document.body?.appendChild(input);
  input.click();
  return done.future;
}
