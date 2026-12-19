// Worker de drift para la web (PWA). `tool/web_assets.sh` lo compila a
// `web/drift_worker.js`; lo carga `LocalDatabaseHolder` (DriftWebOptions).
import 'package:drift/wasm.dart';

void main() {
  WasmDatabase.workerMainForOpen();
}
