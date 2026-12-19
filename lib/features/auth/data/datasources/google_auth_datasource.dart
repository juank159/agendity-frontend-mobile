import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:google_sign_in/google_sign_in.dart';

/// Solo el SDK de Google: obtiene el ID token que valida el backend
/// (`POST /auth/google`). Nunca guarda nada: la sesión es el JWT de Agendity.
abstract class GoogleAuthDataSource {
  /// ID token de la cuenta elegida; `null` si el usuario canceló. Lanza
  /// `StateError` si Google no dio un ID token.
  Future<String?> obtainIdToken();

  /// Cierra la sesión de Google en el dispositivo (para poder elegir otra
  /// cuenta la próxima vez).
  Future<void> signOut();
}

class GoogleAuthDataSourceImpl implements GoogleAuthDataSource {
  final GoogleSignIn? _injected;

  /// Se crea al primer uso: en la web el constructor de `GoogleSignIn` ya
  /// inicializa el plugin (y falla sin `clientId`).
  late final GoogleSignIn _googleSignIn =
      _injected ?? GoogleSignIn(scopes: ['email', 'profile']);

  GoogleAuthDataSourceImpl({GoogleSignIn? googleSignIn})
      : _injected = googleSignIn;

  /// En la web (PWA) no hay cliente OAuth web configurado: el plugin sin
  /// `clientId` falla en cualquier llamada, así que no se le llama (el botón
  /// de Google tampoco se muestra).
  static const _unsupported = kIsWeb;

  @override
  Future<String?> obtainIdToken() async {
    if (_unsupported) {
      throw StateError('Google Sign-In no está disponible en la web');
    }
    // Sin una sesión anterior de Google: siempre se muestra el selector.
    await _googleSignIn.signOut();
    final account = await _googleSignIn.signIn();
    if (account == null) return null;
    final idToken = (await account.authentication).idToken;
    if (idToken == null || idToken.isEmpty) {
      throw StateError('Google no devolvió un ID token');
    }
    return idToken;
  }

  @override
  Future<void> signOut() async {
    if (_unsupported) return;
    await _googleSignIn.signOut();
  }
}
