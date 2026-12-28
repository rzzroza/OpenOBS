package com.openobs.stream

import android.Manifest
import android.app.Activity
import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.view.SurfaceHolder
import android.view.SurfaceView
import android.view.View
import androidx.annotation.RequiresApi
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import com.pedro.common.ConnectChecker
import com.pedro.common.VideoCodec
import com.pedro.encoder.input.gl.render.filters.BaseFilterRender
import com.pedro.encoder.input.gl.render.filters.BlurFilterRender
import com.pedro.encoder.input.gl.render.filters.BrightnessFilterRender
import com.pedro.encoder.input.gl.render.filters.CartoonFilterRender
import com.pedro.encoder.input.gl.render.filters.ChromaFilterRender
import com.pedro.encoder.input.gl.render.filters.ContrastFilterRender
import com.pedro.encoder.input.gl.render.filters.ExposureFilterRender
import com.pedro.encoder.input.gl.render.filters.GammaFilterRender
import com.pedro.encoder.input.gl.render.filters.GreyScaleFilterRender
import com.pedro.encoder.input.gl.render.filters.NegativeFilterRender
import com.pedro.encoder.input.gl.render.filters.PixelatedFilterRender
import com.pedro.encoder.input.gl.render.filters.SaturationFilterRender
import com.pedro.encoder.input.gl.render.filters.SepiaFilterRender
import com.pedro.encoder.input.gl.render.filters.SharpnessFilterRender
import com.pedro.encoder.input.gl.render.filters.`object`.ImageFilterRender
import com.pedro.encoder.input.gl.render.filters.`object`.TextFilterRender
import com.pedro.encoder.input.sources.video.Camera1Source
import com.pedro.encoder.input.sources.video.Camera2Source
import com.pedro.encoder.input.sources.video.NoVideoSource
import com.pedro.encoder.input.sources.video.ScreenSource
import com.pedro.encoder.input.video.CameraHelper
import com.pedro.encoder.utils.gl.TranslateTo
import com.pedro.library.base.recording.RecordController
import com.pedro.library.generic.GenericStream
import com.pedro.library.view.TakePhotoCallback
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/** Camera + mic RTMP stream for the M0 spike, using RootEncoder. */
class OpenObsStreamPlugin : FlutterPlugin, MethodChannel.MethodCallHandler, ActivityAware {
    private companion object {
        const val REQUEST_CODE = 4101
        const val SCREEN_REQUEST_CODE = 4102
        const val OVERLAY_REQUEST_CODE = 4103
        const val CHROMA_REQUEST_CODE = 4104
        val RECORDING_EXTS = listOf(".mp4")
        // Adaptive bitrate: 20% steps, 300 kbps floor, 30s stable before raising.
        const val BITRATE_FLOOR = 300 * 1024
        const val BITRATE_STEP_MS = 5000L
        const val BITRATE_STABLE_MS = 30000L
    }

    private lateinit var channel: MethodChannel
    private var appContext: Context? = null
    private var activityBinding: ActivityPluginBinding? = null
    private val activity: Activity? get() = activityBinding?.activity
    private var stream: GenericStream? = null
    private var preview: SurfaceView? = null
    private var prepared = false
    /** Permintaan start yang menunggu izin/proyeksi. */
    private data class PendingStart(
        val url: String,
        val retries: Int,
        val result: MethodChannel.Result,
    )

    private var pendingStart: PendingStart? = null
    private var mediaProjection: MediaProjection? = null
    private var projectionCallback: MediaProjection.Callback? = null
    private var pendingScreen: PendingStart? = null
    private var isStreaming = false
    private var screenActive = false
    private var resolutionPreset = 1 // 0: 480p, 1: 720p, 2: 1080p
    private var recordRequested = false
    private var videoBitrate = 2500 * 1024
    // Adaptive bitrate (OBS-style dynamic bitrate) runtime state, guarded by adaptiveLock.
    private val adaptiveLock = Any()
    private var adaptiveBitrate = false
    private var initialBitrate = 0
    private var currentBitrate = 0
    private var lastLowerAt = 0L
    private var lastRaiseAt = 0L
    private var lastDroppedFrames = 0L
    private var audioVolume = 100 // percent
    private var audioMuted = false
    private var micFilters = true
    private var echoCanceler = true
    private var noiseSuppressor = true
    private var customAudioBitrate = 128 * 1024
    private var overlayBitmap: Bitmap? = null
    private var overlayFilter: ImageFilterRender? = null
    private var textFilter: TextFilterRender? = null
    private var overlayText = ""
    private var textSize = 24
    private var textColor = Color.WHITE
    private var textBgColor = Color.argb(140, 0, 0, 0)
    private var overlayRotation = 0
    private var overlayOpacity = 1f
    private var pendingOverlay: MethodChannel.Result? = null
    private var chromaFilter: ChromaFilterRender? = null
    private var chromaBitmap: Bitmap? = null
    private var chromaSensitivity = 0.8f
    private var pendingChroma: MethodChannel.Result? = null
    // Effect filters, kept in insertion order and rebuilt before the overlays.
    private val videoFilterNames = mutableListOf<String>()
    private val videoFilterRenders = mutableListOf<BaseFilterRender>()
    private var cameraSource: Camera2Source? = null
    private var micSource: RmsAudioSource? = null
    private var internalSource: InternalAudioSource? = null
    private var internalAudio = false
    private var overlayCorner = "topRight"
    private var overlayScale = 18
    private var useHevc = false
    private var videoFps = 30
    private var maxRetries = 3
    private var retriesLeft = 0
    private var lastUrl = ""
    private val statsHandler = android.os.Handler(android.os.Looper.getMainLooper())
    private val mainHandler = android.os.Handler(android.os.Looper.getMainLooper())
    private var statsRun: Runnable? = null
    private var lastSentFrames = 0L
    private var lastStatsAt = 0L
    private var lastFps = 0
    private var currentRecordPath = ""
    private var recordingPaused = false
    private var autoSplitMinutes = 0
    private var gameBoosterDnd = false
    private var previousInterruptionFilter: Int? = null
    private var rmsLevel = 0.0f
    private var lastLevelAt = 0L
    private val splitRunnable = object : Runnable {
        override fun run() {
            val minutes = autoSplitMinutes
            val s = stream ?: return
            if (minutes <= 0 || (!isStreaming && !s.isRecording)) return
            if (s.isRecording) {
                try {
                    s.stopRecord()
                    appContext?.let { startRecording(s, it) }
                    notify("autosplit: rotated")
                } catch (e: Exception) {
                    notify("autosplit failed: ${e.message}")
                }
            }
            statsHandler.postDelayed(this, minutes * 60_000L)
        }
    }

    private val recordListener = object : RecordController.Listener {
        override fun onStatusChange(status: RecordController.Status) = notify("record: $status")
        override fun onError(e: Exception?) {
            val msg = e?.message.orEmpty()
            // Batas penyimpanan penuh muncul sebagai IOException dengan
            // pesan "No space left on device" — terjemahkan, jangan generik.
            notify(
                if (msg.contains("space", true) || msg.contains("ENOSPC", true)) {
                    "record error: penyimpanan penuh"
                } else {
                    "record error: $msg"
                },
            )
        }
    }

    private val permissionListener =
        object : PluginRegistry.RequestPermissionsResultListener {
            override fun onRequestPermissionsResult(
                requestCode: Int,
                permissions: Array<out String>,
                grantResults: IntArray,
            ): Boolean {
                if (requestCode != REQUEST_CODE) return false
                val granted = grantResults.isNotEmpty() &&
                    grantResults.all { it == PackageManager.PERMISSION_GRANTED }
                pendingStart?.let { pending ->
                    pendingStart = null
                    if (granted) {
                        startStream(pending.url, pending.retries, pending.result)
                    } else {
                        pending.result.error(
                            "PERMISSION_DENIED",
                            "Camera and microphone permission required",
                            null,
                        )
                    }
                    return true
                }
                pendingScreen?.let { pending ->
                    if (granted) {
                        requestScreenProjection(pending.url, pending.retries, pending.result)
                    } else {
                        pendingScreen = null
                        pending.result.error(
                            "PERMISSION_DENIED",
                            "Microphone permission required",
                            null,
                        )
                    }
                }
                return true
            }
        }

    private val activityResultListener =
        object : PluginRegistry.ActivityResultListener {
            @RequiresApi(Build.VERSION_CODES.LOLLIPOP)
            override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
                if (requestCode == OVERLAY_REQUEST_CODE) {
                    val pending = pendingOverlay
                    pendingOverlay = null
                    val uri = data?.data
                    val act = activity
                    if (resultCode != Activity.RESULT_OK || uri == null || act == null) {
                        pending?.success(false)
                        return true
                    }
                    try {
                        val bmp = act.contentResolver.openInputStream(uri)
                            ?.use { BitmapFactory.decodeStream(it) }
                        if (bmp == null) {
                            pending?.success(false)
                        } else {
                            overlayBitmap = downscale(bmp)
                            rebuildFilterChain()
                            pending?.success(true)
                        }
                    } catch (e: Exception) {
                        pending?.error("OVERLAY_FAILED", e.message, null)
                    }
                    return true
                }
                if (requestCode == CHROMA_REQUEST_CODE) {
                    val pending = pendingChroma
                    pendingChroma = null
                    val uri = data?.data
                    val act = activity
                    if (resultCode != Activity.RESULT_OK || uri == null || act == null) {
                        pending?.success(false)
                        return true
                    }
                    try {
                        val bmp = act.contentResolver.openInputStream(uri)
                            ?.use { BitmapFactory.decodeStream(it) }
                        if (bmp == null) {
                            pending?.success(false)
                        } else {
                            chromaBitmap = downscale(bmp)
                            rebuildFilterChain()
                            pending?.success(true)
                        }
                    } catch (e: Exception) {
                        pending?.error("CHROMA_FAILED", e.message, null)
                    }
                    return true
                }
                if (requestCode != SCREEN_REQUEST_CODE) return false
                val pending = pendingScreen
                val act = activity
                if (resultCode != Activity.RESULT_OK || data == null || pending == null || act == null) {
                    pendingScreen = null
                    pending?.result?.error("SCREEN_DENIED", "Screen capture permission denied", null)
                    return true
                }
                ScreenCaptureService.onProjectionReady = { projection ->
                    mediaProjection = projection
                    // Android 14 (target SDK 34+) menolak createVirtualDisplay
                    // bila belum ada MediaProjection.Callback terdaftar.
                    val callback = object : MediaProjection.Callback() {
                        override fun onStop() {
                            // Pengguna mencabut berbagi layar dari panel
                            // notifikasi, atau sistem mencabutnya: hentikan
                            // sesi rapi dan finalisasi MP4, jangan biarkan
                            // stream hidup tanpa sumber gambar.
                            mainHandler.post {
                                if (screenActive || isStreaming) {
                                    val error = stopStreamInternal()
                                    notify(if (error == null) "stopped" else "stop error: $error")
                                } else {
                                    stopScreenProjection()
                                }
                            }
                        }
                    }
                    val registered = try {
                        projection.registerCallback(callback, mainHandler)
                        projectionCallback = callback
                        true
                    } catch (_: Exception) {
                        false
                    }
                    mainHandler.post {
                        val p = pendingScreen
                        pendingScreen = null
                        when {
                            !registered -> {
                                // Callback gagal: gagal cepat, jangan lanjut ke
                                // createVirtualDisplay yang pasti ditolak sistem.
                                p?.result?.error(
                                    "PROJECTION_CALLBACK_FAILED",
                                    "MediaProjection callback gagal didaftarkan",
                                    null,
                                )
                                stopScreenProjection()
                            }
                            p == null -> {
                                // Izin batal/berganti saat dialog: jangan tinggalkan
                                // proyeksi dan service tanpa pemakai.
                                stopScreenProjection()
                            }
                            else -> startScreenStream(projection, p.url, p.retries, p.result)
                        }
                    }
                }
                // Gagal membuat proyeksi: selesaikan future Dart agar tidak
                // menggantung dan bersihkan service.
                ScreenCaptureService.onProjectionFailed = { message ->
                    mainHandler.post {
                        val p = pendingScreen
                        pendingScreen = null
                        p?.result?.error("SCREEN_PROJECTION_FAILED", message, null)
                        stopScreenProjection()
                    }
                }
                ScreenCaptureService.onMicDropped = {
                    notify("mic: ditolak sistem, sesi direkam tanpa mikrofon")
                }
                val intent = Intent(act, ScreenCaptureService::class.java).apply {
                    putExtra(ScreenCaptureService.EXTRA_RESULT_CODE, resultCode)
                    putExtra(ScreenCaptureService.EXTRA_DATA, data)
                }
                try {
                    ContextCompat.startForegroundService(act, intent)
                } catch (e: Exception) {
                    // Mis. start FGS ditolak sistem: laporkan, jangan crash.
                    ScreenCaptureService.onProjectionReady = null
                    ScreenCaptureService.onProjectionFailed = null
                    ScreenCaptureService.onMicDropped = null
                    pendingScreen = null
                    pending.result.error("SERVICE_FAILED", e.message, null)
                }
                return true
            }
        }

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        appContext = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "com.openobs.stream/control")
        channel.setMethodCallHandler(this)
        StreamForegroundService.onStopRequested = {
            val error = stopStreamInternal()
            notify(if (error == null) "stopped" else "stop error: $error")
        }
        // Aksi Stop di notifikasi sesi layar (ScreenCaptureService).
        ScreenCaptureService.onStopRequested = {
            val error = stopStreamInternal()
            notify(if (error == null) "stopped" else "stop error: $error")
        }
        binding.platformViewRegistry.registerViewFactory(
            "com.openobs.stream/preview",
            PreviewFactory(),
        )
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        // Cleanup terpisah dari onDetachedFromActivity: finalisasi rekaman
        // (muxer tertutup = file MP4 utuh) dan penghentian proyeksi saat engine
        // hilang, bukan hanya saat activity lepas.
        failPendingRequests("Engine dilepas")
        stopStreamInternal()
        StreamForegroundService.onStopRequested = null
        ScreenCaptureService.onStopRequested = null
        channel.setMethodCallHandler(null)
        appContext = null
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activityBinding = binding
        binding.addRequestPermissionsResultListener(permissionListener)
        binding.addActivityResultListener(activityResultListener)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activityBinding = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        activityBinding = binding
        binding.addRequestPermissionsResultListener(permissionListener)
        binding.addActivityResultListener(activityResultListener)
    }

    override fun onDetachedFromActivity() {
        activityBinding?.removeRequestPermissionsResultListener(permissionListener)
        activityBinding?.removeActivityResultListener(activityResultListener)
        activityBinding = null
        // Jawab permintaan yang masih tertunda agar future Dart tidak
        // menggantung selamanya saat activity pergi.
        failPendingRequests("Activity dilepas")
        // Finalize any running recording before the engine goes away: an open
        // muxer leaves an unplayable file behind.
        stopStreamInternal()
    }

    /**
     * Completes every pending method-channel request with an error. Called
     * on detach: an unanswered result leaves the Dart side awaiting forever.
     */
    private fun failPendingRequests(reason: String) {
        pendingStart?.let { p ->
            pendingStart = null
            p.result.error("DETACHED", reason, null)
        }
        pendingScreen?.let { p ->
            pendingScreen = null
            p.result.error("DETACHED", reason, null)
        }
        pendingOverlay?.let {
            pendingOverlay = null
            it.success(false)
        }
        pendingChroma?.let {
            pendingChroma = null
            it.success(false)
        }
    }

    private fun notify(status: String) {
        mainHandler.post {
            try {
                if (::channel.isInitialized) channel.invokeMethod("status", status)
            } catch (_: Exception) {
            }
        }
    }

    private val checker = object : ConnectChecker {
        override fun onConnectionStarted(url: String) = notify("connecting")
        override fun onConnectionSuccess() {
            retriesLeft = maxRetries
            notify("connected")
        }
        override fun onConnectionFailed(reason: String) {
            notify("failed: $reason")
            lowerBitrate()
            maybeReconnect(reason)
        }
        override fun onDisconnect() {
            notify("disconnected")
            lowerBitrate()
            maybeReconnect("disconnected")
        }
        override fun onAuthError() = notify("auth error")
        override fun onAuthSuccess() = notify("auth success")
        override fun onNewBitrate(bitrate: Long) = notify("bitrate: ${bitrate / 1024} kbps")
    }

    /** Retries the last stream with a short delay while the user is still live. */
    private fun maybeReconnect(reason: String) {
        if (!isStreaming || lastUrl.isEmpty()) return
        if (retriesLeft <= 0) {
            notify("reconnect exhausted")
            return
        }
        retriesLeft--
        val attempt = maxRetries - retriesLeft
        notify("reconnecting $attempt/$maxRetries")
        statsHandler.postDelayed({
            if (isStreaming) {
                try {
                    val retried = stream?.getStreamClient()?.reTry(2000L, reason) == true
                    if (!retried) {
                        stream?.stopStream()
                        stream?.startStream(lastUrl)
                    }
                } catch (e: Exception) {
                    notify("reconnect failed: ${e.message}")
                }
            }
        }, 2000)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "start" -> {
                recordRequested = call.argument<Boolean>("record") ?: false
                micFilters = call.argument<Boolean>("filters") ?: true
                echoCanceler = call.argument<Boolean>("echoCanceler") ?: true
                noiseSuppressor = call.argument<Boolean>("noiseSuppressor") ?: true
                customAudioBitrate = (call.argument<Int>("audioBitrate") ?: (128 * 1024)).coerceIn(32 * 1024, 320 * 1024)
                resolutionPreset = (call.argument<Int>("resolution") ?: 1).coerceIn(0, 2)
                videoBitrate = (call.argument<Int>("bitrate") ?: (2500 * 1024)).coerceIn(200_000, 50_000_000)
                useHevc = call.argument<Boolean>("hevc") ?: false
                videoFps = (call.argument<Int>("fps") ?: 30).coerceIn(15, 60)
                internalAudio = call.argument<Boolean>("internalAudio") ?: false
                autoSplitMinutes = (call.argument<Int>("autoSplitMinutes") ?: 0).coerceIn(0, 1440)
                gameBoosterDnd = call.argument<Boolean>("gameBoosterDnd") ?: false
                val retries = (call.argument<Int>("retries") ?: 3).coerceIn(0, 10)
                start(call.argument<String>("url").orEmpty(), retries, result)
            }
            "startScreen" -> {
                recordRequested = call.argument<Boolean>("record") ?: false
                micFilters = call.argument<Boolean>("filters") ?: true
                echoCanceler = call.argument<Boolean>("echoCanceler") ?: true
                noiseSuppressor = call.argument<Boolean>("noiseSuppressor") ?: true
                customAudioBitrate = (call.argument<Int>("audioBitrate") ?: (128 * 1024)).coerceIn(32 * 1024, 320 * 1024)
                resolutionPreset = (call.argument<Int>("resolution") ?: 1).coerceIn(0, 2)
                videoBitrate = (call.argument<Int>("bitrate") ?: (2500 * 1024)).coerceIn(200_000, 50_000_000)
                useHevc = call.argument<Boolean>("hevc") ?: false
                videoFps = (call.argument<Int>("fps") ?: 30).coerceIn(15, 60)
                internalAudio = call.argument<Boolean>("internalAudio") ?: false
                autoSplitMinutes = (call.argument<Int>("autoSplitMinutes") ?: 0).coerceIn(0, 1440)
                gameBoosterDnd = call.argument<Boolean>("gameBoosterDnd") ?: false
                val retries = (call.argument<Int>("retries") ?: 3).coerceIn(0, 10)
                startScreen(call.argument<String>("url").orEmpty(), retries, result)
            }
            "flipCamera" -> flipCamera(result)
            "pickOverlay" -> pickOverlay(result)
            "setMirror" -> {
                val mirror = call.argument<Boolean>("mirror") ?: false
                try {
                    stream?.getGlInterface()?.setIsPreviewHorizontalFlip(mirror)
                } catch (_: Exception) {
                }
                result.success(true)
            }
            "setAdaptiveBitrate" -> {
                setAdaptiveBitrate(call.argument<Boolean>("enabled") ?: false)
                result.success(true)
            }
            "setVideoBitrate" -> {
                val bitrate = call.argument<Int>("bitrate") ?: 0
                if (bitrate > 0) {
                    videoBitrate = bitrate
                    synchronized(adaptiveLock) {
                        initialBitrate = bitrate
                        currentBitrate = bitrate
                    }
                    try {
                        stream?.setVideoBitrateOnFly(bitrate)
                    } catch (_: Exception) {
                    }
                }
                result.success(true)
            }
            "setTextOverlay" -> {
                setTextOverlay(
                    call.argument<String>("text") ?: "",
                    call.argument<Int>("size"),
                    // ARGB values above 0x7FFFFFFF arrive as Long, not Int.
                    call.argument<Number>("color")?.toInt(),
                    call.argument<Number>("bgColor")?.toInt(),
                )
                result.success(true)
            }
            "setOverlayTransform" -> {
                overlayRotation = (call.argument<Int>("rotation") ?: 0).coerceIn(-180, 180)
                overlayOpacity = (call.argument<Double>("opacity") ?: 1.0).toFloat().coerceIn(0.2f, 1f)
                rebuildFilterChain()
                result.success(true)
            }
            "setAudioVolume" -> {
                audioVolume = call.argument<Int>("volume") ?: 100
                updateAudioVolume()
                result.success(true)
            }
            "setAudioMute" -> {
                audioMuted = call.argument<Boolean>("muted") ?: false
                updateAudioMute()
                result.success(true)
            }
            "secureSave" -> {
                val ctx = appContext
                val name = call.argument<String>("name").orEmpty()
                val value = call.argument<String>("value").orEmpty()
                result.success(ctx != null && name.isNotEmpty() && SecurePrefs.save(ctx, name, value))
            }
            "secureLoad" -> {
                val ctx = appContext
                val name = call.argument<String>("name").orEmpty()
                result.success(if (ctx == null || name.isEmpty()) null else SecurePrefs.load(ctx, name))
            }
            "secureDelete" -> {
                val ctx = appContext
                val name = call.argument<String>("name").orEmpty()
                if (ctx != null && name.isNotEmpty()) SecurePrefs.delete(ctx, name)
                result.success(true)
            }
            "setOverlayPosition" -> {
                overlayCorner = call.argument<String>("corner") ?: "topRight"
                rebuildFilterChain()
                result.success(true)
            }
            "setOverlayScale" -> {
                overlayScale = (call.argument<Int>("scale") ?: 18).coerceIn(5, 50)
                rebuildFilterChain()
                result.success(true)
            }
            "clearOverlay" -> {
                overlayBitmap = null
                overlayText = ""
                chromaBitmap = null
                rebuildFilterChain()
                result.success(true)
            }
            "pickChroma" -> pickChroma(result)
            "setChromaSensitivity" -> {
                chromaSensitivity = (call.argument<Double>("sensitivity") ?: 0.8).toFloat().coerceIn(0.1f, 1f)
                rebuildFilterChain()
                result.success(true)
            }
            "addVideoFilter" -> result.success(addVideoFilter(call.argument<String>("name").orEmpty()))
            "removeVideoFilter" -> result.success(removeVideoFilter(call.argument<String>("name").orEmpty()))
            "clearVideoFilters" -> {
                videoFilterNames.clear()
                rebuildFilterChain()
                result.success(true)
            }
            "listVideoFilters" -> result.success(videoFilterNames.toList())
            "stop" -> {
                val error = stopStreamInternal()
                if (error == null) result.success(true) else result.error("STOP_FAILED", error, null)
            }
            "listRecordings" -> {
                val dir = appContext?.getExternalFilesDir(null)
                val files = dir
                    ?.listFiles { f ->
                        f.isFile && RECORDING_EXTS.any { f.name.endsWith(it, ignoreCase = true) }
                    }
                    ?.sortedByDescending { it.lastModified() }
                    ?: emptyList()
                result.success(
                    files.map {
                        mapOf(
                            "name" to it.name,
                            "path" to it.absolutePath,
                            "size" to it.length(),
                            "modified" to it.lastModified(),
                        )
                    }
                )
            }
            "openRecording" -> openRecording(call.argument<String>("path").orEmpty(), result)
            "shareRecording" -> shareRecording(call.argument<String>("path").orEmpty(), result)
            "deleteRecording" -> deleteRecording(call.argument<String>("path").orEmpty(), result)
            "renameRecording" -> renameRecording(
                call.argument<String>("path").orEmpty(),
                call.argument<String>("newName").orEmpty(),
                result,
            )
            "recordingDuration" -> recordingDuration(call.argument<String>("path").orEmpty(), result)
            "trimRecording" -> trimRecording(
                call.argument<String>("path").orEmpty(),
                call.argument<Int>("startMs") ?: 0,
                call.argument<Int>("endMs") ?: 0,
                result,
            )
            "pauseRecording" -> {
                val s = stream
                if (s == null || !s.isRecording) {
                    result.success(false)
                } else {
                    try {
                        s.pauseRecord()
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("PAUSE_FAILED", e.message, null)
                    }
                }
            }
            "resumeRecording" -> {
                val s = stream
                if (s == null || (!s.isRecording && !recordingPaused)) {
                    result.success(false)
                } else {
                    try {
                        s.resumeRecord()
                        recordingPaused = false
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("RESUME_FAILED", e.message, null)
                    }
                }
            }
            "takeScreenshot" -> takeScreenshot(result)
            "downloadApk" -> downloadApk(
                call.argument<String>("url").orEmpty(),
                call.argument<String>("fileName") ?: "openobs-update.apk",
                result,
            )
            "installApk" -> installApk(call.argument<String>("path").orEmpty(), result)
            "sha256File" -> sha256File(call.argument<String>("path").orEmpty(), result)
            "deviceInfo" -> {
                val ctx = appContext
                val am = ctx?.getSystemService(Context.ACTIVITY_SERVICE) as? android.app.ActivityManager
                if (ctx == null || am == null) {
                    result.success(null)
                } else {
                    val mi = android.app.ActivityManager.MemoryInfo()
                    am.getMemoryInfo(mi)
                    result.success(
                        mapOf(
                            "ramGb" to mi.totalMem.toDouble() / (1024.0 * 1024.0 * 1024.0),
                            "hardware" to Build.HARDWARE,
                            "model" to Build.MODEL,
                            "socModel" to (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) Build.SOC_MODEL else ""),
                            "socManufacturer" to (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) Build.SOC_MANUFACTURER else ""),
                        )
                    )
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun start(url: String, retries: Int, result: MethodChannel.Result) {
        if (url.isNotEmpty() && listOf("rtmp://", "rtmps://", "srt://", "rtsp://", "udp://")
                .none { url.startsWith(it, ignoreCase = true) }
        ) {
            result.error("BAD_URL", "URL harus rtmp://, rtmps://, srt://, rtsp:// atau udp://", null)
            return
        }
        if (url.isEmpty() && !recordRequested) {
            result.error("BAD_URL", "Isi URL stream atau aktifkan rekam MP4", null)
            return
        }
        val ctx = activity ?: appContext
        if (ctx == null) {
            result.error("NO_CONTEXT", "Plugin not attached", null)
            return
        }
        val camera = ContextCompat.checkSelfPermission(ctx, Manifest.permission.CAMERA)
        val mic = ContextCompat.checkSelfPermission(ctx, Manifest.permission.RECORD_AUDIO)
        if (camera != PackageManager.PERMISSION_GRANTED ||
            mic != PackageManager.PERMISSION_GRANTED
        ) {
            val act = activity
            if (act == null) {
                result.error("PERMISSION_DENIED", "Activity not available", null)
                return
            }
            pendingStart = PendingStart(url, retries, result)
            ActivityCompat.requestPermissions(
                act,
                arrayOf(Manifest.permission.CAMERA, Manifest.permission.RECORD_AUDIO),
                REQUEST_CODE,
            )
            return
        }
        startStream(url, retries, result)
    }

    private fun startStream(url: String, retries: Int, result: MethodChannel.Result) {
        val ctx = activity ?: appContext
        if (ctx == null) {
            result.error("NO_CONTEXT", "Plugin not attached", null)
            return
        }
        if (isStreaming) {
            // The stream still holds the screen source; rebuild it for the camera.
            if (screenActive) stopScreenProjection()
            try {
                stream?.release()
            } catch (_: Exception) {
            }
            stream = null
            overlayFilter = null
            textFilter = null
            chromaFilter = null
            videoFilterNames.clear()
            videoFilterRenders.clear()
            prepared = false
            isStreaming = false
            screenActive = false
        }
        try {
            if (stream != null) {
                try {
                    stream?.release()
                } catch (_: Exception) {
                }
                stream = null
                videoFilterNames.clear()
                videoFilterRenders.clear()
            }
            val cam = Camera2Source(ctx).also { cameraSource = it }
            val mic = RmsAudioSource { level ->
                rmsLevel = level
                val now = android.os.SystemClock.elapsedRealtime()
                if (now - lastLevelAt >= 100) {
                    lastLevelAt = now
                    val shown = if (audioMuted) 0 else (level * 100).toInt().coerceIn(0, 100)
                    notify("level: $shown")
                }
            }.also { micSource = it }
            val s = GenericStream(ctx, checker, cam, mic).also { stream = it }
            if (!s.isStreaming) {
                if (s.isOnPreview) s.stopPreview()
                val rotation = CameraHelper.getCameraOrientation(ctx)
                val (w, h) = when (resolutionPreset) {
                    0 -> 854 to 480
                    2 -> 1920 to 1080
                    else -> 1280 to 720
                }
                if (useHevc) s.setVideoCodec(VideoCodec.H265)
                val video = s.prepareVideo(w, h, videoBitrate, videoFps, 2, rotation)
                val audio = s.prepareAudio(44100, true, customAudioBitrate, echoCanceler = micFilters && echoCanceler, noiseSuppressor = micFilters && noiseSuppressor)
                if (!video || !audio) {
                    result.error("PREPARE_FAILED", "Encoder rejected ${w}x${h} settings", null)
                    return
                }
                prepared = true
                resetAdaptiveBitrate()
                updateAudioVolume()
                updateAudioMute()
                preview?.let { view ->
                    try {
                        s.startPreview(view)
                    } catch (_: Exception) {
                        // Surface not ready yet; surfaceCreated will attach it.
                    }
                }
                rebuildFilterChain()
                if (url.isNotEmpty()) {
                    s.startStream(url)
                    isStreaming = true
                    screenActive = false
                    recordingPaused = false
                    maxRetries = retries
                    retriesLeft = retries
                    lastUrl = url
                }
                startStats()
                keepScreenOn(true)
                if (recordRequested) startRecording(s, ctx)
                try {
                    if (url.isNotEmpty() || recordRequested) StreamForegroundService.start(ctx)
                } catch (_: Exception) {
                    // Foreground service opsional: streaming tetap jalan tanpanya.
                }
                enableDnd()
                scheduleAutoSplit()
            }
            result.success(true)
        } catch (e: Exception) {
            result.error("START_FAILED", e.message, null)
        }
    }

    private fun startScreen(url: String, retries: Int, result: MethodChannel.Result) {
        if (url.isNotEmpty() && listOf("rtmp://", "rtmps://", "srt://", "rtsp://", "udp://")
                .none { url.startsWith(it, ignoreCase = true) }
        ) {
            result.error("BAD_URL", "URL harus rtmp://, rtmps://, srt://, rtsp:// atau udp://", null)
            return
        }
        if (url.isEmpty() && !recordRequested) {
            result.error("BAD_URL", "Isi URL stream atau aktifkan rekam MP4", null)
            return
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.LOLLIPOP) {
            result.error("UNSUPPORTED", "Screen capture needs Android 5.0+", null)
            return
        }
        val act = activity
        if (act == null) {
            result.error("NO_ACTIVITY", "Activity not available", null)
            return
        }
        if (ContextCompat.checkSelfPermission(act, Manifest.permission.RECORD_AUDIO) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            pendingScreen = PendingStart(url, retries, result)
            ActivityCompat.requestPermissions(
                act,
                arrayOf(Manifest.permission.RECORD_AUDIO),
                REQUEST_CODE,
            )
            return
        }
        requestScreenProjection(url, retries, result)
    }

    @RequiresApi(Build.VERSION_CODES.LOLLIPOP)
    private fun requestScreenProjection(url: String, retries: Int, result: MethodChannel.Result) {
        val act = activity
        if (act == null) {
            result.error("NO_ACTIVITY", "Activity not available", null)
            return
        }
        if (mediaProjection != null) stopScreenProjection()
        val manager = act.getSystemService(Context.MEDIA_PROJECTION_SERVICE) as? MediaProjectionManager
        if (manager == null) {
            result.error("NO_SERVICE", "MediaProjectionManager not available", null)
            return
        }
        pendingScreen = PendingStart(url, retries, result)
        try {
            act.startActivityForResult(manager.createScreenCaptureIntent(), SCREEN_REQUEST_CODE)
        } catch (e: Exception) {
            // Dicapai juga dari callback izin (di luar perisai method channel):
            // tanpa try/catch, ActivityNotFoundException mematikan proses.
            pendingScreen = null
            result.error("SCREEN_INTENT_FAILED", e.message, null)
        }
    }

    @RequiresApi(Build.VERSION_CODES.LOLLIPOP)
    private fun startScreenStream(
        projection: MediaProjection,
        url: String,
        retries: Int,
        result: MethodChannel.Result,
    ) {
        val ctx = activity ?: appContext
        if (ctx == null) {
            // Proyeksi sudah dikabulkan: bebaskan, jangan bocor token+service.
            stopScreenProjection()
            result.error("NO_CONTEXT", "Plugin not attached", null)
            return
        }
        try {
            // Screen sessions get a fresh stream: re-preparing a camera-prepared
            // encoder is not supported.
            try {
                stream?.release()
            } catch (_: Exception) {
            }
            stream = null
            overlayFilter = null
            textFilter = null
            chromaFilter = null
            videoFilterNames.clear()
            videoFilterRenders.clear()
            prepared = false
            val s = GenericStream(
                ctx,
                checker,
                NoVideoSource(),
                if (internalAudio && Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    InternalAudioSource(projection).also { internalSource = it }
                } else {
                    RmsAudioSource { level ->
                        rmsLevel = level
                        val now = android.os.SystemClock.elapsedRealtime()
                        if (now - lastLevelAt >= 100) {
                            lastLevelAt = now
                            val shown = if (audioMuted) 0 else (level * 100).toInt().coerceIn(0, 100)
                            notify("level: $shown")
                        }
                    }.also { micSource = it }
                },
            ).also { stream = it }
            val (w, h) = when (resolutionPreset) {
                0 -> 480 to 854
                2 -> 1080 to 1920
                else -> 720 to 1280
            }
            if (useHevc) s.setVideoCodec(VideoCodec.H265)
            val video = s.prepareVideo(w, h, videoBitrate, videoFps)
            val audio = s.prepareAudio(44100, true, customAudioBitrate, echoCanceler = micFilters && echoCanceler, noiseSuppressor = micFilters && noiseSuppressor)
            if (!video || !audio) {
                try {
                    s.release()
                } catch (_: Exception) {
                }
                stream = null
                prepared = false
                stopScreenProjection()
                result.error("PREPARE_FAILED", "Encoder rejected ${w}x${h} settings", null)
                return
            }
            s.changeVideoSource(ScreenSource(ctx, projection))
            // MediaProjection only emits frames when the screen changes.
            s.getGlInterface().setForceRender(true, 15)
            prepared = true
            resetAdaptiveBitrate()
            updateAudioVolume()
            updateAudioMute()
            screenActive = true
            rebuildFilterChain()
            if (url.isNotEmpty()) {
                s.startStream(url)
                isStreaming = true
                maxRetries = retries
                retriesLeft = retries
                lastUrl = url
                recordingPaused = false
            }
            startStats()
            keepScreenOn(true)
            if (recordRequested) startRecording(s, ctx)
            // Tidak memulai StreamForegroundService di sesi layar:
            // ScreenCaptureService sudah foreground service bertipe
            // mediaProjection (dan mic bila perlu). Tipe kamera di mode layar
            // membuat Android 14+ melempar SecurityException (izin kamera tidak
            // diminta) dan mematikan proses aplikasi.
            enableDnd()
            scheduleAutoSplit()
            result.success(true)
        } catch (e: Exception) {
            if (!screenActive) {
                // Gagal sebelum sesi aktif: stream segar + proyeksi yang sudah
                // dikabulkan harus dibebaskan (stopStreamInternal tidak jalan
                // karena screenActive masih false).
                try {
                    stream?.release()
                } catch (_: Exception) {
                }
                stream = null
                prepared = false
                stopScreenProjection()
            }
            result.error("START_FAILED", e.message, null)
        }
    }

    /** New stream: adaptive bitrate starts again from the configured bitrate. */
    private fun resetAdaptiveBitrate() {
        synchronized(adaptiveLock) {
            initialBitrate = videoBitrate
            currentBitrate = videoBitrate
            // Mulai dari sekarang: kenaikan pertama baru setelah 30 detik stabil.
            lastLowerAt = android.os.SystemClock.elapsedRealtime()
            lastRaiseAt = android.os.SystemClock.elapsedRealtime()
        }
    }

    private fun setAdaptiveBitrate(enabled: Boolean) {
        synchronized(adaptiveLock) {
            adaptiveBitrate = enabled
            if (!enabled) {
                // Restore initial bitrate if streaming
                val s = stream
                if (isStreaming && s != null && initialBitrate > 0) {
                    try {
                        s.setVideoBitrateOnFly(initialBitrate)
                        currentBitrate = initialBitrate
                    } catch (_: Exception) {}
                }
            } else {
                initialBitrate = videoBitrate
                currentBitrate = videoBitrate
                lastRaiseAt = android.os.SystemClock.elapsedRealtime()
            }
        }
    }

    private fun lowerBitrate() {
        synchronized(adaptiveLock) {
            if (!adaptiveBitrate || !isStreaming) return
            val s = stream ?: return
            val now = android.os.SystemClock.elapsedRealtime()
            if (now - lastLowerAt < BITRATE_STEP_MS) return
            lastLowerAt = now
            val target = (currentBitrate * 0.8).toInt().coerceAtLeast(BITRATE_FLOOR)
            if (target < currentBitrate) {
                try {
                    s.setVideoBitrateOnFly(target)
                    currentBitrate = target
                    notify("bitrate: ${target / 1024} kbps (adaptif)")
                } catch (_: Exception) {
                }
            }
        }
    }

    private fun checkAdaptiveBitrateStats(dropped: Long) {
        var droppedDelta = 0L
        synchronized(adaptiveLock) {
            droppedDelta = dropped - lastDroppedFrames
            lastDroppedFrames = dropped
        }
        if (droppedDelta > 5) {
            // Banyak frame terbuang: turunkan bitrate.
            lowerBitrate()
            return
        }
        synchronized(adaptiveLock) {
            if (!adaptiveBitrate || !isStreaming) return
            val s = stream ?: return
            if (currentBitrate >= initialBitrate) return
            val now = android.os.SystemClock.elapsedRealtime()
            // Naik bertahap: 30 detik stabil dulu, lalu satu langkah tiap 5 detik.
            if (now - lastLowerAt < BITRATE_STABLE_MS) return
            if (now - lastRaiseAt < BITRATE_STEP_MS) return
            lastRaiseAt = now
            val target = (currentBitrate * 1.2).toInt().coerceAtMost(initialBitrate)
            try {
                s.setVideoBitrateOnFly(target)
                currentBitrate = target
                notify("bitrate: ${target / 1024} kbps (adaptif naik)")
            } catch (_: Exception) {
            }
        }
    }

    private fun keepScreenOn(on: Boolean) {
        activity?.runOnUiThread { activity?.window?.decorView?.keepScreenOn = on }
    }

    private fun startStats() {
        stopStats()
        lastSentFrames = 0
        lastDroppedFrames = 0
        lastStatsAt = System.currentTimeMillis()
        val run = object : Runnable {
            override fun run() {
                val s = stream
                if (s == null || (!isStreaming && !s.isRecording)) return
                try {
                    val client = s.getStreamClient()
                    val sent = client.getSentVideoFrames()
                    val dropped = client.getDroppedVideoFrames()
                    val now = System.currentTimeMillis()
                    val dt = (now - lastStatsAt).coerceAtLeast(1)
                    lastFps = (((sent - lastSentFrames) * 1000) / dt).toInt().coerceAtLeast(0)
                    lastSentFrames = sent
                    lastStatsAt = now
                    checkAdaptiveBitrateStats(dropped)
                    val level = if (audioMuted) 0 else (rmsLevel * 100).toInt().coerceIn(0, 100)
                    notify("stats: fps=$lastFps dropped=$dropped level=$level")
                } catch (_: Exception) {
                }
                statsHandler.postDelayed(this, 1000)
            }
        }
        statsRun = run
        statsHandler.postDelayed(run, 1000)
    }

    private fun stopStats() {
        statsRun?.let { statsHandler.removeCallbacks(it) }
        statsRun = null
    }

    private fun updateAudioVolume() {
        val volume = audioVolume.coerceIn(0, 100) / 100f
        micSource?.microphoneVolume = volume
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) internalSource?.microphoneVolume = volume
    }

    private fun updateAudioMute() {
        try {
            if (audioMuted) {
                micSource?.mute()
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) internalSource?.mute()
            } else {
                micSource?.unMute()
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) internalSource?.unMute()
            }
        } catch (e: Exception) {
            notify("audio error: ${e.message}")
        }
    }

    /**
     * Starts recording on the stream's own record controller. The controller
     * is created together with the stream and already received the encoder
     * formats; replacing it here would lose them and leave an empty file.
     */
    private fun startRecording(s: GenericStream, ctx: Context) {
        recordingPaused = false
        if (s.isRecording) return
        val dir = ctx.getExternalFilesDir(null) ?: ctx.filesDir
        val stamp = SimpleDateFormat("yyyyMMdd_HHmmss", Locale.US).format(Date())
        val path = File(dir, "OpenOBS_$stamp.mp4").absolutePath
        try {
            s.startRecord(path, listener = recordListener)
            currentRecordPath = path
            notify("record: $path")
        } catch (e: Exception) {
            val msg = e.message.orEmpty()
            notify(
                if (msg.contains("space", true) || msg.contains("ENOSPC", true)) {
                    "record failed: penyimpanan penuh"
                } else {
                    "record failed: $msg"
                },
            )
        }
    }

    private fun recordingUri(path: String): Uri? {
        val app = appContext ?: return null
        val file = File(path)
        if (!file.exists()) return null
        return try {
            FileProvider.getUriForFile(app, "${app.packageName}.openobs.fileprovider", file)
        } catch (_: Exception) {
            null
        }
    }

    /** MIME type for the player/share sheet, by file extension. */
    private fun mimeFor(path: String): String = when {
        path.endsWith(".png", ignoreCase = true) -> "image/png"
        else -> "video/mp4"
    }

    /**
     * Captures the current GL frame as a PNG in the app's Pictures folder.
     * The bitmap arrives on the GL thread, so the result is answered on the
     * main thread. Returns the saved path, or null when nothing is running.
     */
    private fun takeScreenshot(result: MethodChannel.Result) {
        val s = stream
        val ctx = appContext
        if (s == null || ctx == null) {
            result.success(null)
            return
        }
        try {
            s.getGlInterface().takePhoto(object : TakePhotoCallback {
                override fun onTakePhoto(bitmap: Bitmap?) {
                    var path: String? = null
                    try {
                        if (bitmap != null) {
                            val dir = ctx.getExternalFilesDir(Environment.DIRECTORY_PICTURES)
                                ?: ctx.filesDir
                            dir.mkdirs()
                            val stamp = SimpleDateFormat("yyyyMMdd_HHmmss", Locale.US).format(Date())
                            val file = File(dir, "OpenOBS_$stamp.png")
                            file.outputStream().use { out ->
                                bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
                            }
                            path = file.absolutePath
                        }
                    } catch (_: Exception) {
                    }
                    statsHandler.post { result.success(path) }
                }
            })
        } catch (e: Exception) {
            result.error("SCREENSHOT_FAILED", e.message, null)
        }
    }

    private fun downloadApk(urlString: String, fileName: String, result: MethodChannel.Result) {
        val app = appContext
        if (app == null || urlString.isEmpty()) {
            result.error("DOWNLOAD_FAILED", "Konteks aplikasi atau URL tidak tersedia", null)
            return
        }
        val main = android.os.Handler(android.os.Looper.getMainLooper())
        Thread {
            var path: String? = null
            var error: String? = null
            try {
                val url = java.net.URL(urlString)
                val connection = url.openConnection() as java.net.HttpURLConnection
                connection.instanceFollowRedirects = true
                connection.connectTimeout = 15000
                connection.readTimeout = 30000
                connection.connect()
                val code = connection.responseCode
                if (code == java.net.HttpURLConnection.HTTP_OK) {
                    val total = connection.contentLengthLong
                    val dir = app.getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS) ?: app.filesDir
                    val file = File(dir, fileName)
                    var received = 0L
                    var lastPercent = -2
                    connection.inputStream.use { input ->
                        file.outputStream().use { output ->
                            val buffer = ByteArray(64 * 1024)
                            while (true) {
                                val read = input.read(buffer)
                                if (read <= 0) break
                                output.write(buffer, 0, read)
                                received += read
                                if (total > 0) {
                                    val percent = ((received * 100) / total).toInt()
                                    if (percent != lastPercent) {
                                        lastPercent = percent
                                        main.post {
                                            if (::channel.isInitialized) channel.invokeMethod("updateProgress", percent)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    if (file.length() > 0) {
                        path = file.absolutePath
                    } else {
                        error = "File APK kosong"
                    }
                } else {
                    error = "Server menjawab HTTP $code"
                }
            } catch (e: Exception) {
                val msg = e.message.orEmpty()
                error = if (msg.contains("space", true) || msg.contains("ENOSPC", true)) {
                    "Penyimpanan penuh"
                } else {
                    msg.ifEmpty { "Unduhan gagal" }
                }
            }
            main.post {
                if (path != null) result.success(path)
                else result.error("DOWNLOAD_FAILED", error ?: "Unduhan gagal", null)
            }
        }.start()
    }

    private fun installApk(filePath: String, result: MethodChannel.Result) {
        val app = appContext
        if (app == null || filePath.isEmpty()) {
            result.success(false)
            return
        }
        try {
            val file = File(filePath)
            if (!file.exists()) {
                result.success(false)
                return
            }
            val uri = FileProvider.getUriForFile(app, "${app.packageName}.openobs.fileprovider", file)
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/vnd.android.package-archive")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            app.startActivity(intent)
            result.success(true)
        } catch (e: Exception) {
            result.success(false)
        }
    }

    /**
     * SHA-256 (hex) of a downloaded APK, answered on the main thread.
     * Only files inside the app's downloads dir are accepted, so a caller
     * cannot hash arbitrary paths.
     */
    private fun sha256File(filePath: String, result: MethodChannel.Result) {
        val app = appContext
        if (app == null || filePath.isEmpty()) {
            result.success(null)
            return
        }
        Thread {
            var digest: String? = null
            try {
                val file = File(filePath).canonicalFile
                val root = (app.getExternalFilesDir(Environment.DIRECTORY_DOWNLOADS)
                    ?: app.filesDir).canonicalFile
                if (file.path.startsWith(root.path + File.separator) && file.isFile) {
                    val md = java.security.MessageDigest.getInstance("SHA-256")
                    file.inputStream().use { input ->
                        val buf = ByteArray(64 * 1024)
                        while (true) {
                            val n = input.read(buf)
                            if (n <= 0) break
                            md.update(buf, 0, n)
                        }
                    }
                    digest = md.digest().joinToString("") {
                        String.format(Locale.ROOT, "%02x", it)
                    }
                }
            } catch (_: Exception) {
            }
            val d = digest
            statsHandler.post { result.success(d) }
        }.start()
    }

    private fun openRecording(path: String, result: MethodChannel.Result) {
        val app = appContext
        val uri = recordingUri(path)
        if (app == null || uri == null) {
            result.success(false)
            return
        }
        try {
            val intent = Intent(Intent.ACTION_VIEW)
                .setDataAndType(uri, mimeFor(path))
                .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
            app.startActivity(intent)
            result.success(true)
        } catch (_: Exception) {
            result.success(false)
        }
    }

    private fun shareRecording(path: String, result: MethodChannel.Result) {
        val app = appContext
        val uri = recordingUri(path)
        if (app == null || uri == null) {
            result.success(false)
            return
        }
        try {
            val send = Intent(Intent.ACTION_SEND)
                .setType(mimeFor(path))
                .putExtra(Intent.EXTRA_STREAM, uri)
            send.clipData = ClipData.newRawUri("recording", uri)
            send.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            app.startActivity(
                Intent.createChooser(send, "Bagikan rekaman")
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            )
            result.success(true)
        } catch (_: Exception) {
            result.success(false)
        }
    }

    /** Deletes only recording files inside the app's external files dir. */
    private fun deleteRecording(path: String, result: MethodChannel.Result) {
        val dir = appContext?.getExternalFilesDir(null)
        if (dir == null || path.isEmpty()) {
            result.success(false)
            return
        }
        try {
            val file = File(path).canonicalFile
            val root = dir.canonicalFile
            val inside = file.path.startsWith(root.path + File.separator)
            val ok = inside &&
                file.isFile &&
                RECORDING_EXTS.any { file.name.endsWith(it, ignoreCase = true) } &&
                file.delete()
            result.success(ok)
        } catch (_: Exception) {
            result.success(false)
        }
    }

    /**
     * Renames a recording inside the app's recordings folder. The new name is
     * sanitized, keeps the source folder and gets a supported extension
     * (typed one if valid, else the source one). Returns the new path or null.
     */
    private fun renameRecording(path: String, newName: String, result: MethodChannel.Result) {
        val dir = appContext?.getExternalFilesDir(null)
        if (dir == null || path.isEmpty() || newName.isBlank()) {
            result.success(null)
            return
        }
        try {
            val file = File(path).canonicalFile
            val root = dir.canonicalFile
            val inside = file.path.startsWith(root.path + File.separator)
            if (!inside || !file.isFile ||
                RECORDING_EXTS.none { file.name.endsWith(it, ignoreCase = true) }
            ) {
                result.success(null)
                return
            }
            if (stream?.isRecording == true && file.absolutePath == currentRecordPath) {
                result.success(null)
                return
            }
            val sourceExt = file.name.substringAfterLast('.', "mp4").lowercase()
            var clean = newName.trim()
                .replace(Regex("[\\\\/:*?\"<>|]"), "_")
                .trim('.', ' ')
            // Reject path traversal patterns
            if (clean.contains("..") || clean.startsWith("/") || clean.startsWith("\\")) {
                result.success(null)
                return
            }
            if (clean.isEmpty()) {
                result.success(null)
                return
            }
            val typedExt = clean.substringAfterLast('.', "").lowercase()
            val hasValidExt = typedExt.isNotEmpty() && ".$typedExt" in RECORDING_EXTS
            val targetExt = if (hasValidExt) typedExt else sourceExt
            if (hasValidExt) clean = clean.substringBeforeLast('.').trim('.', ' ')
            if (clean.isEmpty()) {
                result.success(null)
                return
            }
            val target = File(file.parentFile, "$clean.$targetExt")
            // Reject if target would escape the app's recordings directory
            val targetCanonical = target.canonicalPath
            if (!targetCanonical.startsWith(root.path + File.separator)) {
                result.success(null)
                return
            }
            if (target.exists() && target.canonicalPath != file.canonicalPath) {
                result.success(null)
                return
            }
            result.success(if (file.renameTo(target)) target.absolutePath else null)
        } catch (_: Exception) {
            result.success(null)
        }
    }

    /** Duration of a recording in ms, or 0 when unreadable. Main-thread answer. */
    private fun recordingDuration(path: String, result: MethodChannel.Result) {
        val app = appContext
        if (app == null || path.isEmpty()) {
            result.success(0)
            return
        }
        Thread {
            var duration = 0
            try {
                val file = File(path).canonicalFile
                val root = (app.getExternalFilesDir(null) ?: app.filesDir).canonicalFile
                if (file.path.startsWith(root.path + File.separator) && file.isFile) {
                    val retriever = android.media.MediaMetadataRetriever()
                    try {
                        retriever.setDataSource(file.absolutePath)
                        duration = retriever
                            .extractMetadata(android.media.MediaMetadataRetriever.METADATA_KEY_DURATION)
                            ?.toLongOrNull()
                            ?.toInt() ?: 0
                    } finally {
                        retriever.release()
                    }
                }
            } catch (_: Exception) {
            }
            statsHandler.post { result.success(duration) }
        }.start()
    }

    /**
     * Stream-copies [startMs]..[endMs] of a recording into a new MP4 without
     * re-encoding. The cut starts at the keyframe at or before startMs (the
     * usual limitation of stream copy), so the result always stays playable.
     * Answered on the main thread.
     */
    private fun trimRecording(path: String, startMs: Int, endMs: Int, result: MethodChannel.Result) {
        val app = appContext
        if (app == null || path.isEmpty()) {
            result.error("TRIM_FAILED", "Konteks aplikasi tidak tersedia", null)
            return
        }
        if (startMs < 0 || endMs <= startMs) {
            result.error("TRIM_FAILED", "Rentang potong tidak valid", null)
            return
        }
        Thread {
            var output: String? = null
            var error: String? = null
            var extractor: android.media.MediaExtractor? = null
            var muxer: android.media.MediaMuxer? = null
            var outFile: File? = null
            try {
                val file = File(path).canonicalFile
                val root = (app.getExternalFilesDir(null) ?: app.filesDir).canonicalFile
                val inside = file.path.startsWith(root.path + File.separator)
                if (stream?.isRecording == true && file.absolutePath == currentRecordPath) {
                    error = "Rekaman sedang berjalan"
                } else if (!inside || !file.isFile ||
                    RECORDING_EXTS.none { file.name.endsWith(it, ignoreCase = true) }
                ) {
                    error = "File di luar folder rekaman"
                } else {
                    val startUs = startMs * 1000L
                    val endUs = endMs * 1000L
                    val ex = android.media.MediaExtractor()
                    extractor = ex
                    ex.setDataSource(file.absolutePath)

                    var videoIndex = -1
                    var audioIndex = -1
                    var videoFormat: android.media.MediaFormat? = null
                    for (i in 0 until ex.trackCount) {
                        val fmt = ex.getTrackFormat(i)
                        val mime = fmt.getString(android.media.MediaFormat.KEY_MIME) ?: continue
                        if (videoIndex < 0 && mime.startsWith("video/")) {
                            videoIndex = i
                            videoFormat = fmt
                        } else if (audioIndex < 0 && mime.startsWith("audio/")) {
                            audioIndex = i
                        }
                    }
                    val tracks = listOf(videoIndex, audioIndex).filter { it >= 0 }
                    if (tracks.isEmpty()) {
                        error = "Tidak ada track video/audio"
                    } else {
                        // Titik potong: keyframe pada/sebelum startUs — stream
                        // copy tidak bisa mulai di tengah GOP tanpa re-encode.
                        val offsetUs = if (videoIndex >= 0) {
                            ex.selectTrack(videoIndex)
                            ex.seekTo(startUs, android.media.MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
                            val pts = ex.sampleTime
                            ex.unselectTrack(videoIndex)
                            pts
                        } else {
                            startUs
                        }
                        if (offsetUs < 0) {
                            error = "Tidak ada sampel pada rentang ini"
                        } else {
                            val stamp = SimpleDateFormat("yyyyMMdd_HHmmss_SSS", Locale.US).format(Date())
                            val target = File(root, file.name.substringBeforeLast('.') + "_cut_$stamp.mp4")
                            outFile = target
                            if (target.exists()) {
                                // Dua potongan pada detik yang sama jangan saling
                                // menimpa; stamp milidetik hampir mustahil tabrakan.
                                error = "File potongan sudah ada"
                            } else {
                            val mx = android.media.MediaMuxer(
                                target.absolutePath,
                                android.media.MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4,
                            )
                            muxer = mx
                            videoFormat?.let { fmt ->
                                if (fmt.containsKey(android.media.MediaFormat.KEY_ROTATION)) {
                                    mx.setOrientationHint(fmt.getInteger(android.media.MediaFormat.KEY_ROTATION))
                                }
                            }
                            val muxerIndex = HashMap<Int, Int>()
                            for (i in tracks) {
                                muxerIndex[i] = mx.addTrack(ex.getTrackFormat(i))
                            }
                            mx.start()

                            val buffer = java.nio.ByteBuffer.allocate(4 * 1024 * 1024)
                            val info = android.media.MediaCodec.BufferInfo()
                            var written = 0
                            for (i in tracks) {
                                ex.selectTrack(i)
                                ex.seekTo(offsetUs, android.media.MediaExtractor.SEEK_TO_PREVIOUS_SYNC)
                                while (true) {
                                    val size = ex.readSampleData(buffer, 0)
                                    if (size < 0) break
                                    val pts = ex.sampleTime
                                    if (pts < 0 || pts > endUs) break
                                    if (pts >= offsetUs) {
                                        info.offset = 0
                                        info.size = size
                                        info.presentationTimeUs = pts - offsetUs
                                        // Tandai sampel sync agar tabel keyframe
                                        // MP4 benar walau writer membaca NAL.
                                        info.flags = if (ex.sampleFlags and
                                            android.media.MediaExtractor.SAMPLE_FLAG_SYNC != 0
                                        ) {
                                            android.media.MediaCodec.BUFFER_FLAG_KEY_FRAME
                                        } else {
                                            0
                                        }
                                        mx.writeSampleData(muxerIndex.getValue(i), buffer, info)
                                        written++
                                    }
                                    ex.advance()
                                }
                                ex.unselectTrack(i)
                            }
                            if (written == 0) {
                                error = "Tidak ada sampel pada rentang ini"
                            } else {
                                mx.stop()
                                output = target.absolutePath
                            }
                            } // else: target belum ada, lanjut muxer
                        }
                    }
                }
            } catch (e: Exception) {
                error = e.message ?: "Potongan gagal"
            } finally {
                try {
                    extractor?.release()
                } catch (_: Exception) {
                }
                try {
                    muxer?.release()
                } catch (_: Exception) {
                }
                if (output == null) {
                    try {
                        outFile?.delete()
                    } catch (_: Exception) {
                    }
                }
            }
            val err = error
            val out = output
            statsHandler.post {
                if (out != null) {
                    notify("trim selesai")
                    result.success(out)
                } else {
                    result.error("TRIM_FAILED", err ?: "Potongan gagal", null)
                }
            }
        }.start()
    }

    private fun stopScreenProjection() {
        ScreenCaptureService.onProjectionReady = null
        ScreenCaptureService.onProjectionFailed = null
        ScreenCaptureService.onMicDropped = null
        projectionCallback?.let { cb ->
            try {
                mediaProjection?.unregisterCallback(cb)
            } catch (_: Exception) {
            }
        }
        projectionCallback = null
        try {
            mediaProjection?.stop()
        } catch (_: Exception) {
        }
        mediaProjection = null
        appContext?.stopService(Intent(appContext, ScreenCaptureService::class.java))
    }

    private fun enableDnd() {
        if (!gameBoosterDnd) return
        val ctx = appContext ?: return
        try {
            val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as android.app.NotificationManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && nm.isNotificationPolicyAccessGranted) {
                previousInterruptionFilter = nm.currentInterruptionFilter
                nm.setInterruptionFilter(android.app.NotificationManager.INTERRUPTION_FILTER_PRIORITY)
                notify("dnd: on")
            }
        } catch (e: Exception) {
            notify("dnd failed: ${e.message}")
        }
    }

    private fun restoreDnd() {
        val prev = previousInterruptionFilter ?: return
        val ctx = appContext ?: return
        try {
            val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as android.app.NotificationManager
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && nm.isNotificationPolicyAccessGranted) {
                nm.setInterruptionFilter(prev)
            }
        } catch (_: Exception) {
        } finally {
            previousInterruptionFilter = null
        }
    }

    private fun scheduleAutoSplit() {
        statsHandler.removeCallbacks(splitRunnable)
        val minutes = autoSplitMinutes
        val s = stream
        if (minutes > 0 && (isStreaming || s?.isRecording == true)) {
            statsHandler.postDelayed(splitRunnable, minutes * 60_000L)
        }
    }

    /**
     * Stops the stream, the recording and the foreground service.
     * Returns an error message, or null on success.
     */
    private fun stopStreamInternal(): String? {
        return try {
            // Batalkan permintaan start/proyeksi yang masih tertunda: stop
            // berarti user membatalkan, jangan mulai sesi setelah itu.
            failPendingRequests("Sesi dihentikan")
            isStreaming = false
            retriesLeft = 0
            stopStats()
            statsHandler.removeCallbacks(splitRunnable)
            restoreDnd()
            rmsLevel = 0f
            keepScreenOn(false)
            stream?.let {
                val wasPaused = recordingPaused
                recordingPaused = false
                if (it.isRecording || wasPaused) it.stopRecord()
                if (it.isStreaming) it.stopStream() else if (it.isOnPreview) it.stopPreview()
                it.release()
            }
            stream = null
            prepared = false
            cameraSource = null
            micSource = null
            internalSource = null
            overlayFilter = null
            textFilter = null
            chromaFilter = null
            videoFilterNames.clear()
            videoFilterRenders.clear()
            if (screenActive) stopScreenProjection()
            screenActive = false
            appContext?.let { StreamForegroundService.stop(it) }
            notify("stats: fps=0 dropped=0 level=0")
            null
        } catch (e: Exception) {
            e.message ?: "stop failed"
        }
    }

    private fun flipCamera(result: MethodChannel.Result) {
        if (screenActive || cameraSource == null) {
            result.success(false)
            return
        }
        try {
            val cam = cameraSource
            if (cam == null) {
                result.error("NO_CAMERA", "Camera source not ready", null)
                return
            }
            cam.switchCamera()
            result.success(true)
        } catch (e: Exception) {
            result.error("FLIP_FAILED", e.message, null)
        }
    }

    private fun pickOverlay(result: MethodChannel.Result) {
        val act = activity
        if (act == null) {
            result.error("NO_ACTIVITY", "Activity not available", null)
            return
        }
        if (pendingOverlay != null) {
            result.error("BUSY", "Overlay picker already open", null)
            return
        }
        pendingOverlay = result
        val intent = Intent(Intent.ACTION_GET_CONTENT).apply {
            type = "image/*"
            addCategory(Intent.CATEGORY_OPENABLE)
        }
        act.startActivityForResult(Intent.createChooser(intent, "Pilih logo overlay"), OVERLAY_REQUEST_CODE)
    }

    private fun overlayCorner(): TranslateTo = when (overlayCorner) {
        "topLeft" -> TranslateTo.TOP_LEFT
        "bottomLeft" -> TranslateTo.BOTTOM_LEFT
        "bottomRight" -> TranslateTo.BOTTOM_RIGHT
        else -> TranslateTo.TOP_RIGHT
    }

    /** Supported video effect filters, in the order the UI offers them. */
    private fun createVideoFilter(name: String): BaseFilterRender? = when (name) {
        "brightness" -> BrightnessFilterRender()
        "contrast" -> ContrastFilterRender()
        "saturation" -> SaturationFilterRender()
        "exposure" -> ExposureFilterRender()
        "gamma" -> GammaFilterRender()
        "sepia" -> SepiaFilterRender()
        "grayscale" -> GreyScaleFilterRender()
        "negative" -> NegativeFilterRender()
        "cartoon" -> CartoonFilterRender()
        "pixelated" -> PixelatedFilterRender()
        "blur" -> BlurFilterRender()
        "sharpness" -> SharpnessFilterRender()
        else -> null
    }

    private fun addVideoFilter(name: String): Boolean {
        if (stream == null) return false
        if (name in videoFilterNames) return true
        if (createVideoFilter(name) == null) return false
        videoFilterNames.add(name)
        rebuildFilterChain()
        return true
    }

    private fun removeVideoFilter(name: String): Boolean {
        if (stream == null) return false
        if (!videoFilterNames.remove(name)) return false
        rebuildFilterChain()
        return true
    }

    /**
     * Rebuilds the filter chain in a fixed order: effect filters, chroma
     * background, image logo, then text. Removing a filter releases its GL
     * resources, so every render is recreated instead of reused.
     */
    private fun rebuildFilterChain() {
        val s = stream ?: return
        try {
            val gl = s.getGlInterface()
            for (filter in videoFilterRenders) gl.removeFilter(filter)
            videoFilterRenders.clear()
            chromaFilter?.let { gl.removeFilter(it) }
            overlayFilter?.let { gl.removeFilter(it) }
            textFilter?.let { gl.removeFilter(it) }
            chromaFilter = null
            overlayFilter = null
            textFilter = null
            for (name in videoFilterNames) {
                val filter = createVideoFilter(name) ?: continue
                gl.addFilter(filter)
                videoFilterRenders.add(filter)
            }
            chromaBitmap?.let { bmp ->
                val filter = ChromaFilterRender()
                filter.setImage(bmp)
                filter.setSensitive(chromaSensitivity)
                gl.addFilter(filter)
                chromaFilter = filter
            }
            overlayBitmap?.let { bmp ->
                val filter = ImageFilterRender()
                filter.setImage(bmp)
                filter.setScale(overlayScale.toFloat(), overlayScale.toFloat())
                filter.setPosition(overlayCorner())
                filter.rotation = overlayRotation
                filter.alpha = overlayOpacity
                gl.addFilter(filter)
                overlayFilter = filter
            }
            if (overlayText.isNotBlank()) {
                val filter = TextFilterRender()
                filter.setText(overlayText, textSize.toFloat(), textColor, textBgColor, null)
                filter.setScale(overlayScale.toFloat(), overlayScale.toFloat())
                filter.setPosition(overlayCorner())
                filter.rotation = overlayRotation
                filter.alpha = overlayOpacity
                gl.addFilter(filter)
                textFilter = filter
            }
        } catch (e: Exception) {
            notify("overlay error: ${e.message}")
        }
    }

    private fun pickChroma(result: MethodChannel.Result) {
        val act = activity
        if (act == null) {
            result.error("NO_ACTIVITY", "Activity not available", null)
            return
        }
        if (pendingChroma != null) {
            result.error("BUSY", "Image picker already open", null)
            return
        }
        pendingChroma = result
        val intent = Intent(Intent.ACTION_GET_CONTENT).apply {
            type = "image/*"
            addCategory(Intent.CATEGORY_OPENABLE)
        }
        act.startActivityForResult(Intent.createChooser(intent, "Pilih gambar background"), CHROMA_REQUEST_CODE)
    }

    private fun setTextOverlay(text: String, size: Int? = null, color: Int? = null, bgColor: Int? = null) {
        overlayText = text
        size?.let { textSize = it.coerceIn(12, 72) }
        color?.let { textColor = it }
        bgColor?.let { textBgColor = it }
        rebuildFilterChain()
    }

    private fun downscale(src: Bitmap, max: Int = 512): Bitmap {
        val w = src.width
        val h = src.height
        val m = maxOf(w, h)
        if (m <= max) return src
        val scale = max.toFloat() / m.toFloat()
        val nw = (w * scale).toInt().coerceAtLeast(1)
        val nh = (h * scale).toInt().coerceAtLeast(1)
        val out = Bitmap.createScaledBitmap(src, nw, nh, true)
        if (out != src) src.recycle()
        return out
    }

    private inner class PreviewFactory : PlatformViewFactory(StandardMessageCodec.INSTANCE) {
        override fun create(context: Context, viewId: Int, args: Any?): PlatformView {
            val surface = SurfaceView(context)
            preview = surface
            surface.holder.addCallback(object : SurfaceHolder.Callback {
                override fun surfaceCreated(holder: SurfaceHolder) {
                    val s = stream ?: return
                    if (!prepared || s.isOnPreview) return
                    try {
                        s.startPreview(
                            holder.surface,
                            holder.surfaceFrame.width(),
                            holder.surfaceFrame.height(),
                        )
                    } catch (_: Exception) {
                    }
                }

                override fun surfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) {}

                override fun surfaceDestroyed(holder: SurfaceHolder) {
                    try {
                        stream?.let { if (it.isOnPreview) it.stopPreview() }
                    } catch (_: Exception) {
                    }
                }
            })
            return object : PlatformView {
                override fun getView(): View = surface

                override fun dispose() {
                    preview = null
                }
            }
        }
    }
}
