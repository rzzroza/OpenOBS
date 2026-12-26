package com.openobs.stream

import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat

/**
 * Foreground service that owns the MediaProjection consent. Android 14+
 * requires a mediaProjection foreground service before getMediaProjection().
 */
class ScreenCaptureService : Service() {
    companion object {
        const val EXTRA_RESULT_CODE = "resultCode"
        const val EXTRA_DATA = "data"
        private const val CHANNEL_ID = "openobs_screen_capture"
        private const val NOTIFICATION_ID = 4102
        private const val ACTION_STOP = "com.openobs.stream.SCREEN_STOP"

        /** Set by the plugin; invoked on the main thread once the projection exists. */
        var onProjectionReady: ((MediaProjection) -> Unit)? = null

        /** Set by the plugin; invoked when the projection cannot be created. */
        var onProjectionFailed: ((String) -> Unit)? = null

        /** Set by the plugin; invoked when the system rejects the mic type. */
        var onMicDropped: (() -> Unit)? = null

        /** Set by the plugin; invoked on the main thread when the user taps Stop. */
        var onStopRequested: (() -> Unit)? = null
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onDestroy() {
        onProjectionReady = null
        onProjectionFailed = null
        onMicDropped = null
        super.onDestroy()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            onStopRequested?.invoke()
            stopSelf()
            return START_NOT_STICKY
        }
        val manager = getSystemService(NOTIFICATION_SERVICE) as? NotificationManager
        if (manager != null && Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_ID,
                    "Screen capture",
                    NotificationManager.IMPORTANCE_LOW,
                ),
            )
        }
        val stopIntent = PendingIntent.getService(
            this,
            2,
            Intent(this, ScreenCaptureService::class.java).setAction(ACTION_STOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val notification: Notification = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_menu_camera)
            .setContentTitle("OpenOBS")
            .setContentText("Berbagi layar aktif")
            .setOngoing(true)
            .addAction(android.R.drawable.ic_media_pause, "Stop", stopIntent)
            .build()
        if (!startForegroundSafely(notification)) {
            // Gagal dua kali: jangan biarkan service ini mematikan proses.
            fail("Foreground service ditolak sistem")
            return START_NOT_STICKY
        }

        val resultCode = intent?.getIntExtra(EXTRA_RESULT_CODE, Activity.RESULT_CANCELED)
            ?: Activity.RESULT_CANCELED
        val data: Intent? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent?.getParcelableExtra(EXTRA_DATA, Intent::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent?.getParcelableExtra(EXTRA_DATA)
        }
        if (resultCode != Activity.RESULT_OK || data == null) {
            fail("Izin rekam layar tidak diberikan")
            return START_NOT_STICKY
        }
        val projectionManager =
            getSystemService(MEDIA_PROJECTION_SERVICE) as? MediaProjectionManager
        val projection = try {
            projectionManager?.getMediaProjection(resultCode, data)
        } catch (_: Exception) {
            // Token kedaluwarsa/dipakai ulang: jangan mematikan proses.
            null
        }
        if (projection == null) {
            fail("Proyeksi layar tidak tersedia")
            return START_NOT_STICKY
        }
        onProjectionReady?.invoke(projection)
        return START_NOT_STICKY
    }

    /**
     * Starts this service in the foreground with the mediaProjection type
     * (plus microphone when granted). Returns false when every attempt fails.
     * Never throws: an uncaught error here would kill the process.
     */
    private fun startForegroundSafely(notification: Notification): Boolean {
        // Typed startForeground hanya ada di API 29+; di bawah itu cukup
        // overload tanpa tipe (penegakan tipe FGS mulai Android 14).
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            return try {
                startForeground(NOTIFICATION_ID, notification)
                true
            } catch (_: Throwable) {
                false
            }
        }
        // Android 11+ membisukan mic saat berbagi layar kecuali service
        // dideklarasikan dengan tipe microphone. Tipe itu hanya valid bila
        // izin RECORD_AUDIO sudah diberikan saat startForeground.
        val micType = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R &&
            checkSelfPermission(android.Manifest.permission.RECORD_AUDIO) ==
            android.content.pm.PackageManager.PERMISSION_GRANTED
        ) {
            ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
        } else {
            0
        }
        return try {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION or micType,
            )
            true
        } catch (_: Throwable) {
            if (micType == 0) return false
            // Mic ditolak sistem (mis. sedang dipakai panggilan): coba tanpa
            // mic sebelum menyerah, dan kabarkan agar UI bisa memberi tahu.
            try {
                startForeground(
                    NOTIFICATION_ID,
                    notification,
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION,
                )
                onMicDropped?.invoke()
                true
            } catch (_: Throwable) {
                false
            }
        }
    }

    private fun fail(message: String) {
        onProjectionFailed?.invoke(message)
        stopSelf()
    }
}
