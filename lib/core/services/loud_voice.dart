import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:volume_controller/volume_controller.dart';

/// Dice algo "a todo volumen" en Android. Copia de Menú Plat (D.11c); el
/// lado nativo es `LoudSpeaker.kt` (canal `agendity/loud_voice`).
///
/// La voz del pago ("Recibiste 50000 pesos") sale por el volumen de
/// MULTIMEDIA del celular, no por el de timbre/notificaciones: con el
/// timbre arriba y multimedia a medias se oía bajito. Aquí se sube
/// multimedia al máximo SOLO mientras se habla y se devuelve a como
/// estaba. Si el equipo no deja tocar el volumen, se habla igual.
///
/// Las frases van una detrás de otra (dos pagos seguidos no se pisan ni
/// dejan el volumen arriba).
abstract final class LoudVoice {
  static Future<void> _queue = Future<void>.value();

  /// Solo para pruebas: reemplazan al control real del volumen.
  @visibleForTesting
  static Future<double> Function()? readVolume;
  @visibleForTesting
  static Future<void> Function(double)? writeVolume;
  @visibleForTesting
  static bool? enabledOverride;

  static bool get _enabled =>
      enabledOverride ??
      (!kIsWeb && defaultTargetPlatform == TargetPlatform.android);

  static Future<double> _read() async {
    final custom = readVolume;
    if (custom != null) return custom();
    return VolumeController.instance.getVolume();
  }

  static Future<void> _write(double v) async {
    final custom = writeVolume;
    if (custom != null) return custom(v);
    final vc = VolumeController.instance;
    vc.showSystemUI = false; // sin mostrar la barra de volumen
    await vc.setVolume(v);
  }

  /// Cuánto se amplifica la voz por encima del volumen máximo, en
  /// milibelios (900 = +9 dB, casi el triple de fuerte). El sistema la
  /// limita para que no distorsione.
  static const int boostGainMb = 900;

  static const MethodChannel _native = MethodChannel('agendity/loud_voice');

  /// Solo para pruebas: reemplaza la voz nativa amplificada.
  @visibleForTesting
  static Future<bool> Function(String text)? boostedOverride;

  /// Dice [text] con la voz AMPLIFICADA de Android (más fuerte que el
  /// volumen máximo). `false` si no se pudo (otra plataforma, app cerrada,
  /// equipo sin soporte): quien llama habla entonces con la voz de siempre.
  static Future<bool> speakBoosted(String text) async {
    final custom = boostedOverride;
    if (custom != null) return custom(text);
    if (!_enabled) return false;
    try {
      await _native
          .invokeMethod<bool>('speak', {'text': text, 'gainMb': boostGainMb})
          // Si el equipo nunca avisa que terminó, no se queda esperando (y
          // no se repite la frase: ya la dijo o la está diciendo).
          .timeout(const Duration(seconds: 20), onTimeout: () => true);
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Ejecuta [speak] (que debe terminar cuando la voz termina) con el
  /// volumen al máximo y lo restaura después, pase lo que pase.
  static Future<void> say(Future<void> Function() speak) {
    final next = _queue.catchError((_) {}).then((_) => _run(speak));
    _queue = next.catchError((_) {});
    return next;
  }

  static Future<void> _run(Future<void> Function() speak) async {
    double? previous;
    if (_enabled) {
      try {
        final current = await _read();
        if (current < 0.99) {
          await _write(1.0);
          previous = current;
        }
      } catch (_) {
        previous = null;
      }
    }
    try {
      await speak();
    } finally {
      if (previous != null) {
        try {
          await _write(previous);
        } catch (_) {}
      }
    }
  }
}
