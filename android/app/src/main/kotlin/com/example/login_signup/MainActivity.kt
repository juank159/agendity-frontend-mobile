package com.example.login_signup

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var speaker: LoudSpeaker? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Voz del pago Bre-B amplificada (ver LoudSpeaker; D.11c, réplica de
        // Menú Plat). Solo con la app abierta; con la app cerrada la voz la
        // dice flutter_tts como siempre.
        val loud = LoudSpeaker(applicationContext)
        speaker = loud
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "agendity/loud_voice")
            .setMethodCallHandler { call, result ->
                if (call.method == "speak") {
                    loud.speak(
                        call.argument<String>("text") ?: "",
                        call.argument<Int>("gainMb") ?: 900,
                        result
                    )
                } else {
                    result.notImplemented()
                }
            }
    }

    override fun onDestroy() {
        speaker?.shutdown()
        speaker = null
        super.onDestroy()
    }
}
