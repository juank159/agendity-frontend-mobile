# PWA de Agendity: compila Flutter web dentro de Dokploy en cada push a main
# y la sirve con nginx (mismo esquema que la web de Menú Plat).

FROM ghcr.io/cirruslabs/flutter:3.41.8 AS build
WORKDIR /app

# Solo los manifests primero: si cambia lib/ pero no las dependencias,
# Docker reutiliza esta capa y no vuelve a bajar los paquetes.
COPY pubspec.yaml pubspec.lock ./
RUN flutter pub get

COPY . .

# `.env` es un asset de la app y no está en git: se crea aquí. La URL del
# servidor llega como build arg desde Dokploy (Build-time Arguments).
ARG API_URL="https://agendity-api.baudity.com/api"
RUN printf 'API_URL=%s\nAPI_VERSION=v1\nCONNECTION_TIMEOUT=15\nRECEIVE_TIMEOUT=15\n' "$API_URL" > .env

# Base local en la web (drift): sqlite3.wasm y drift_worker.js.
RUN ./tool/web_assets.sh

# Baudity Ops (reporte de errores): vacío = reporter apagado.
ARG OPS_URL=""
ARG OPS_KEY=""
ARG OPS_RELEASE=""
# Avisos de pago Bre-B en el navegador (D.11c): clave PÚBLICA de push web de
# Firebase (Cloud Messaging > Certificados push web). Vacía = avisos web
# apagados, sin errores.
ARG FIREBASE_VAPID_KEY=""
RUN flutter build web --release --no-wasm-dry-run --pwa-strategy=none \
    --dart-define=OPS_URL=$OPS_URL --dart-define=OPS_KEY=$OPS_KEY \
    --dart-define=OPS_RELEASE=$OPS_RELEASE \
    --dart-define=FIREBASE_VAPID_KEY=$FIREBASE_VAPID_KEY

# Páginas legales en la misma dirección de la app.
RUN cp privacidad.html terminos.html build/web/

# Cache-busting: el navegador baja main.dart.js nuevo en cada versión aunque
# nginx lo sirva con caché "immutable".
RUN VERSION=$(date +%s) && \
    sed -i "s|\"mainJsPath\":\"main.dart.js\"|\"mainJsPath\":\"main.dart.js?v=$VERSION\"|g" build/web/flutter_bootstrap.js && \
    sed -i "s|src=\"flutter_bootstrap.js\"|src=\"flutter_bootstrap.js?v=$VERSION\"|g" build/web/index.html && \
    sed -i "s|href=\"main.dart.js\"|href=\"main.dart.js?v=$VERSION\"|g" build/web/index.html

# Precomprimir (nginx los sirve con gzip_static).
RUN find build/web -type f \( -name '*.js' -o -name '*.wasm' -o -name '*.json' -o -name '*.html' -o -name '*.svg' -o -name '*.otf' -o -name '*.ttf' \) -size +1k -exec gzip -9 -k {} \;

FROM nginx:1.27-alpine
COPY --from=build /app/build/web /usr/share/nginx/html
COPY nginx.conf /etc/nginx/conf.d/default.conf

EXPOSE 80
CMD ["nginx", "-g", "daemon off;"]
