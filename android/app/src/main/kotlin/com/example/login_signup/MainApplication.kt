package com.example.login_signup

import android.app.Application
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.media.AudioAttributes
import android.net.Uri
import android.os.Build

/**
 * Crea el canal de notificaciones de PAGOS Bre-B (D.11c, réplica de Menú
 * Plat): suena una caja registradora (`res/raw/caja_registradora.wav`) y NO
 * vibra. La voz con el monto la dice Flutter (mensaje solo-datos
 * `breb_payment_voice`).
 *
 * Se crea aquí, en `Application.onCreate()`, para que exista antes de que el
 * SDK de FCM muestre la notificación con la app cerrada. Se crea UNA SOLA VEZ
 * (solo si no existe): Android fija sonido y vibración la primera vez que
 * crea un canal en el dispositivo y nunca los actualiza. Para cambiarlos hay
 * que subir la versión del id (`breb_payments_v2`) aquí, en Dart
 * (`payment_alert_rules.dart`) y en el servidor.
 *
 * El sonido va como URI armada con el ID de recurso compilado
 * (`R.raw.caja_registradora`), no con el nombre como texto: con el nombre, el
 * proceso del SDK de FCM no lograba resolverlo y el canal quedaba mudo.
 */
class MainApplication : Application() {

    override fun onCreate() {
        super.onCreate()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            setupPaymentChannel()
        }
    }

    private fun setupPaymentChannel() {
        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (manager.getNotificationChannel(PAYMENT_CHANNEL_ID) != null) return

        val soundUri = Uri.parse(
            "android.resource://$packageName/${R.raw.caja_registradora}"
        )
        val audioAttributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()

        val channel = NotificationChannel(
            PAYMENT_CHANNEL_ID,
            "Pagos Bre-B",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "Avisos de pagos recibidos por Bre-B: suena una caja registradora y se dice el monto."
            enableVibration(false)
            vibrationPattern = null
            setSound(soundUri, audioAttributes)
            enableLights(true)
            lightColor = 0xFF4CAF50.toInt()
        }
        manager.createNotificationChannel(channel)
    }

    companion object {
        const val PAYMENT_CHANNEL_ID = "breb_payments_v1"
    }
}
