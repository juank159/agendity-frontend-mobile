/* Service worker de AVISOS (Firebase Cloud Messaging) de Agendity web / PWA.
 * Copia del de Menú Plat (D.11c).
 *
 * Lo registra el SDK de Firebase de la página al pedir el token, en
 * /firebase-messaging-sw.js con alcance /firebase-cloud-messaging-push-scope:
 * no controla las páginas de la app ni guarda nada en caché (la app se
 * compila con --pwa-strategy=none a propósito).
 *
 * Qué hace:
 *  - App cerrada, en otra pestaña o celular bloqueado: el SDK muestra la
 *    notificación que manda el servidor en `webpush.notification` (título,
 *    "Recibiste $50.000 de Ana por Bre-B", ícono, etiqueta por pago,
 *    renotify, requireInteraction). Suena el tono de notificaciones del
 *    sistema; un service worker NO puede reproducir audio ni hablar.
 *  - App abierta y visible: el SDK NO muestra nada y le pasa el mensaje a la
 *    página, que dice el monto en voz alta (sin duplicar).
 *  - Tocar la notificación: abre o enfoca la app.
 *
 * Versión del SDK FIJA: la misma que usa FlutterFire en la página
 * (firebase_core_web 2.24.1 -> JS SDK 11.9.1). Si se sube firebase_core_web,
 * subir también este número (lo vigila test/web/firebase_web_files_test.dart).
 */
'use strict';

const FIREBASE_SDK_VERSION = '11.9.1';

// Va ANTES de cargar el SDK para que corra primero: el del SDK solo abre la
// app si el mensaje trae `fcmOptions.link`; este la abre siempre.
self.addEventListener('notificationclick', (event) => {
  event.stopImmediatePropagation();
  event.notification.close();
  const fcm = (event.notification.data && event.notification.data.FCM_MSG) || {};
  const link =
    (fcm.fcmOptions && fcm.fcmOptions.link) ||
    (fcm.notification && fcm.notification.click_action) ||
    self.location.origin + '/';
  event.waitUntil(openOrFocus(link));
});

async function openOrFocus(link) {
  const target = new URL(link, self.location.href);
  const windows = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
  for (const client of windows) {
    if (new URL(client.url).host === target.host && 'focus' in client) {
      return client.focus();
    }
  }
  return self.clients.openWindow(target.href);
}

self.addEventListener('install', () => self.skipWaiting());
self.addEventListener('activate', (event) => event.waitUntil(self.clients.claim()));

importScripts(
  `https://www.gstatic.com/firebasejs/${FIREBASE_SDK_VERSION}/firebase-app-compat.js`,
  `https://www.gstatic.com/firebasejs/${FIREBASE_SDK_VERSION}/firebase-messaging-compat.js`,
  'firebase-config.js',
);

const settings = self.AGENDITY_FIREBASE || {};
const config = settings.config;

if (config && config.apiKey && config.projectId && config.messagingSenderId && config.appId) {
  firebase.initializeApp(config);
  const messaging = firebase.messaging();
  // Los avisos traen bloque `notification`: el SDK ya los muestra solo (no se
  // muestra nada extra para no duplicar). Además, si la app está ABIERTA en
  // otra pestaña o minimizada (la caja en el computador), se le pide a esa
  // pestaña que diga el monto: el service worker no puede hablar, la página
  // sí. Con el celular bloqueado la página está congelada: recibe esto al
  // desbloquear y lo descarta por viejo (`sentAt`, ver web_push_rules.dart).
  messaging.onBackgroundMessage(async (payload) => {
    const data = (payload && payload.data) || {};
    if (data.type !== 'breb_payment_confirmed' || !data.voice) return;
    const windows = await self.clients.matchAll({ type: 'window', includeUncontrolled: true });
    // Una sola pestaña habla (no en coro): la que tenga el foco, si no la primera.
    const target = windows.find((w) => w.focused) || windows[0];
    if (target) {
      target.postMessage({
        type: 'agendity-voice',
        voice: data.voice,
        // Lo cobrado es una cita; el servidor replica el cuerpo de Menú Plat
        // (`order_id`). Misma regla que `paymentTargetId` en Dart.
        key: data.appointment_id || data.order_id || '',
        sentAt: Date.now(),
      });
    }
  });
}

// Solo para probar en el equipo del desarrollador (localhost): simula la
// llegada de un push con el formato de FCM sin pasar por Firebase. En
// producción no hace nada.
if (['localhost', '127.0.0.1'].includes(self.location.hostname)) {
  self.addEventListener('message', (event) => {
    if (!event.data || event.data.type !== 'agendity-test-push') return;
    try {
      self.dispatchEvent(new PushEvent('push', { data: JSON.stringify(event.data.payload) }));
    } catch (e) {
      // waitUntil en un evento sintético lanza InvalidStateError, pero el
      // manejador del SDK ya arrancó; no hay nada que hacer.
    }
  });
}
