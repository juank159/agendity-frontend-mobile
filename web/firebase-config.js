// Configuración WEB de Firebase para el service worker de avisos de pago
// (firebase-messaging-sw.js la carga con importScripts). La app NO la lee de
// aquí: usa `lib/firebase_options.dart` (sección `web`), y los dos deben
// decir lo mismo (lo vigila test/web/firebase_web_files_test.dart).
//
// Son datos PÚBLICOS (van en el JavaScript que baja cualquier navegador): no
// son secretos. La clave VAPID no va aquí: el service worker no la necesita;
// la app la recibe con --dart-define=FIREBASE_VAPID_KEY.
self.AGENDITY_FIREBASE = {
  config: {
    apiKey: 'AIzaSyCcvFVDsVU6hz1fjVU2Nm62fZmd4zhGwkQ',
    authDomain: 'test-project-639e0.firebaseapp.com',
    projectId: 'test-project-639e0',
    storageBucket: 'test-project-639e0.firebasestorage.app',
    messagingSenderId: '1072553956634',
    appId: '1:1072553956634:web:c415509fcc491f7f9508a3',
  },
};
