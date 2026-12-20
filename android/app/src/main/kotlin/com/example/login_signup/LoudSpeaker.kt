package com.example.login_signup

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.audiofx.LoudnessEnhancer
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import io.flutter.plugin.common.MethodChannel
import java.util.Locale

/**
 * Dice el pago ("Recibiste 50000 pesos") MÁS FUERTE que el volumen máximo
 * del celular.
 *
 * El motor de voz de Android no pasa del volumen de multimedia. Aquí la voz
 * sale por una sesión de audio propia con un amplificador del sistema
 * (`LoudnessEnhancer`, que además limita para no distorsionar). Si el equipo
 * no lo permite, se responde con error y la app habla como siempre
 * (`flutter_tts`): nunca queda en silencio por culpa de esto.
 */
class LoudSpeaker(private val context: Context) {
    private val main = Handler(Looper.getMainLooper())
    private var tts: TextToSpeech? = null
    private var ready = false
    private var enhancer: LoudnessEnhancer? = null
    private var pending: MethodChannel.Result? = null

    fun speak(text: String, gainMb: Int, result: MethodChannel.Result) {
        main.post {
            if (text.isBlank()) {
                result.error("empty", "Sin texto", null)
                return@post
            }
            if (pending != null) {
                result.error("busy", "Ya hay una frase sonando", null)
                return@post
            }
            pending = result
            ensureEngine { ok -> if (ok) doSpeak(text, gainMb) else finish(false) }
        }
    }

    fun shutdown() {
        main.post {
            releaseEnhancer()
            try {
                tts?.shutdown()
            } catch (_: Throwable) {
            }
            tts = null
            ready = false
        }
    }

    private fun ensureEngine(done: (Boolean) -> Unit) {
        if (ready && tts != null) {
            done(true)
            return
        }
        try {
            tts = TextToSpeech(context.applicationContext) { status ->
                main.post {
                    ready = status == TextToSpeech.SUCCESS
                    if (ready) configure()
                    done(ready)
                }
            }
        } catch (_: Throwable) {
            done(false)
        }
    }

    private fun configure() {
        val engine = tts ?: return
        try {
            val colombia = Locale("es", "CO")
            engine.language =
                if (engine.isLanguageAvailable(colombia) >= TextToSpeech.LANG_AVAILABLE) colombia
                else Locale("es", "ES")
            // Misma velocidad que la voz de siempre (flutter_tts 0.48 = 0.96 aquí).
            engine.setSpeechRate(0.96f)
            engine.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                    .build()
            )
            engine.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                override fun onStart(utteranceId: String?) {}

                override fun onDone(utteranceId: String?) {
                    main.post { finish(true) }
                }

                @Deprecated("Deprecated in Java")
                override fun onError(utteranceId: String?) {
                    main.post { finish(false) }
                }

                override fun onError(utteranceId: String?, errorCode: Int) {
                    main.post { finish(false) }
                }
            })
        } catch (_: Throwable) {
        }
    }

    private fun doSpeak(text: String, gainMb: Int) {
        val engine = tts
        if (engine == null) {
            finish(false)
            return
        }
        try {
            val params = Bundle()
            params.putFloat(TextToSpeech.Engine.KEY_PARAM_VOLUME, 1.0f)
            val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
            val session = audio.generateAudioSessionId()
            if (session > 0) {
                params.putInt(TextToSpeech.Engine.KEY_PARAM_SESSION_ID, session)
                releaseEnhancer()
                try {
                    enhancer = LoudnessEnhancer(session).apply {
                        setTargetGain(gainMb.coerceIn(0, 1500))
                        enabled = true
                    }
                } catch (_: Throwable) {
                    // Equipo sin amplificador: suena al volumen normal.
                    enhancer = null
                }
            }
            val started = engine.speak(
                text,
                TextToSpeech.QUEUE_FLUSH,
                params,
                "pago-" + System.currentTimeMillis()
            )
            if (started != TextToSpeech.SUCCESS) finish(false)
        } catch (_: Throwable) {
            finish(false)
        }
    }

    private fun releaseEnhancer() {
        try {
            enhancer?.release()
        } catch (_: Throwable) {
        }
        enhancer = null
    }

    private fun finish(ok: Boolean) {
        releaseEnhancer()
        val result = pending
        pending = null
        try {
            if (ok) result?.success(true) else result?.error("tts", "No se pudo hablar", null)
        } catch (_: Throwable) {
        }
    }
}
