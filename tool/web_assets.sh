#!/usr/bin/env bash
# Prepara lo que la base local (drift) necesita en la web y que no va en git:
#   web/drift_worker.js  compilado de tool/drift_worker.dart
#   web/sqlite3.wasm     del release de sqlite3.dart, en la MISMA versión que
#                        fija pubspec.lock (otra versión no es compatible)
# Lo ejecuta el despliegue (.github/workflows/deploy-web.yml) y hay que
# ejecutarlo una vez antes de `flutter run -d chrome` o `flutter build web`.
set -euo pipefail
cd "$(dirname "$0")/.."

version=$(awk '/^  sqlite3:$/{f=1} f && /^    version:/{gsub(/"/,"",$2); print $2; exit}' pubspec.lock)
if [ -z "$version" ]; then
  echo "No se encontró la versión de sqlite3 en pubspec.lock" >&2
  exit 1
fi

echo "sqlite3.wasm $version"
curl -fsSL --retry 3 -o web/sqlite3.wasm \
  "https://github.com/simolus3/sqlite3.dart/releases/download/sqlite3-$version/sqlite3.wasm"

echo "drift_worker.js"
dart compile js -O4 -o web/drift_worker.js tool/drift_worker.dart
rm -f web/drift_worker.js.deps web/drift_worker.js.map
