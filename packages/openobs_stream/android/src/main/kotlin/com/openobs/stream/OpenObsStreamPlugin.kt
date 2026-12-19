package com.openobs.stream

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.view.SurfaceHolder
import android.view.SurfaceView
import android.view.View
import androidx.annotation.RequiresApi
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.pedro.common.ConnectChecker
import com.pedro.encoder.input.gl.render.filters.`object`.ImageFilterRender
import com.pedro.encoder.input.sources.video.Camera1Source
import com.pedro.encoder.input.sources.video.Camera2Source
import com.pedro.encoder.input.sources.audio.MicrophoneSource
import com.pedro.encoder.input.sources.video.NoVideoSource
import com.pedro.encoder.input.sources.video.ScreenSource
import com.pedro.encoder.input.video.CameraHelper
import com.pedro.encoder.utils.gl.TranslateTo
import com.pedro.library.base.recording.RecordController
import com.pedro.library.generic.GenericStream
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

/** Camera + mic RTMP stream for the M0 spike, using RootEncoder. */
class OpenObsStreamPlugin : FlutterPlugin, MethodChannel.MethodCallHandler, ActivityAware {
    private companion object {
        const val REQUEST_CODE = 4101
        const val SCREEN_REQUEST_CODE = 4102
        const val OVERLAY_REQUEST_CODE = 4103
    }

    private lateinit var channel: MethodChannel
    private var appContext: Context? = null
    private var activityBinding: ActivityPluginBinding? = null
    private val activity: Activity? get() = activityBinding?.activity
    private var stream: GenericStream? = null
    private var preview: SurfaceView? = null
    private var prepared = false
    private var pendingStart: Triple<String, Int, MethodChannel.Result>? = null
    private var mediaProjection: MediaProjection? = null
    private var pendingScreen: Triple<String, Int, MethodChannel.Result>? = null
    private var isStreaming = false
    private var screenActive = false
    private var resolutionPreset = 1 // 0: 480p, 1: 720p, 2: 1080p
    private var recordRequested = false
    private var videoBitrate = 2500 * 1024
    private var audioVolume = 100 // percent
    private var audioMuted = false
    private var micFilters = true
    private var overlayBitmap: Bitmap? = null
    private var overlayFilter: ImageFilterRender? = null
    private var pendingOverlay: MethodChannel.Result? = null
    private var cameraSource: Camera2Source? = null
    private var micSource: MicrophoneSource? = null
    private var overlayCorner = "topRight"
    private var overlayScale = 18
    private var maxRetries = 3
    private var retriesLeft = 0
    private var lastUrl = ""
    private val statsHandler = android.os.Handler(android.os.Looper.getMainLooper())
    private var statsRun: Runnable? = null
    private var lastSentFrames = 0L
    private var lastStatsAt = 0L
    private var lastFps = 0

    private val recordListener = object : RecordController.Listener {
        override fun onStatusChange(status: RecordController.Status) = notify("record: $status")
        override fun onError(e: Exception?) = notify("record error: ${e?.message}")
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
                        startStream(pending.first, pending.second, pending.third)
                    } else {
                        pending.third.error(
                            "PERMISSION_DENIED",
                            "Camera and microphone permission required",
                            null,
                        )
                    }
                    return true
                }
                pendingScreen?.let { pending ->
                    if (granted) {
                        requestScreenProjection(pending.first, pending.second, pending.third)
                    } else {
                        pendingScreen = null
                        pending.third.error(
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
                            applyOverlay()
                            pending?.success(true)
                        }
                    } catch (e: Exception) {
                        pending?.error("OVERLAY_FAILED", e.message, null)
                    }
                    return true
                }
                if (requestCode != SCREEN_REQUEST_CODE) return false
                val pending = pendingScreen
                val act = activity
                if (resultCode != Activity.RESULT_OK || data == null || pending == null || act == null) {
                    pendingScreen = null
                    pending?.third?.error("SCREEN_DENIED", "Screen capture permission denied", null)
                    return true
                }
                ScreenCaptureService.onProjectionReady = { projection ->
                    mediaProjection = projection
                    activity?.runOnUiThread {
                        pendingScreen?.let { p ->
                            pendingScreen = null
                            startScreenStream(projection, p.first, p.second, p.third)
                        }
                    }
                }
                val intent = Intent(act, ScreenCaptureService::class.java).apply {
                    putExtra(ScreenCaptureService.EXTRA_RESULT_CODE, resultCode)
                    putExtra(ScreenCaptureService.EXTRA_DATA, data)
                }
                ContextCompat.startForegroundService(act, intent)
                return true
            }
        }

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        appContext = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, "com.openobs.stream/control")
        channel.setMethodCallHandler(this)
        binding.platformViewRegistry.registerViewFactory(
            "com.openobs.stream/preview",
            PreviewFactory(),
        )
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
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
        try {
            stream?.let { if (it.isStreaming) it.stopStream() }
        } catch (_: Exception) {
        }
        stopScreenProjection()
    }

    private fun notify(status: String) {
        activity?.runOnUiThread { channel.invokeMethod("status", status) }
    }

    private val checker = object : ConnectChecker {
        override fun onConnectionStarted(url: String) = notify("connecting")
        override fun onConnectionSuccess() {
            retriesLeft = maxRetries
            notify("connected")
        }
        override fun onConnectionFailed(reason: String) {
            notify("failed: $reason")
            maybeReconnect(reason)
        }
        override fun onDisconnect() {
            notify("disconnected")
            maybeReconnect("disconnected")
        }
        override fun onAuthError() = notify("auth error")
        override fun onAuthSuccess() = notify("auth success")
        override fun onNewBitrate(bitrate: Long) = notify("bitrate: ${bitrate / 1024} kbps")
    }

    /** Retries the last stream with a short delay while the user is still live. */
    private fun maybeReconnect(reason: String) {
        if (!isStreaming || retriesLeft <= 0 || lastUrl.isEmpty()) return
        retriesLeft--
        val attempt = maxRetries - retriesLeft
        notify("reconnecting $attempt/$maxRetries")
        statsHandler.postDelayed({
            if (isStreaming) {
                try {
                    stream?.startStream(lastUrl)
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
                resolutionPreset = call.argument<Int>("resolution") ?: 1
                videoBitrate = call.argument<Int>("bitrate") ?: (2500 * 1024)
                val retries = call.argument<Int>("retries") ?: 3
                start(call.argument<String>("url").orEmpty(), retries, result)
            }
            "startScreen" -> {
                recordRequested = call.argument<Boolean>("record") ?: false
                micFilters = call.argument<Boolean>("filters") ?: true
                resolutionPreset = call.argument<Int>("resolution") ?: 1
                videoBitrate = call.argument<Int>("bitrate") ?: (2500 * 1024)
                val retries = call.argument<Int>("retries") ?: 3
                startScreen(call.argument<String>("url").orEmpty(), retries, result)
            }
            "flipCamera" -> flipCamera(result)
            "pickOverlay" -> pickOverlay(result)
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
            "setOverlayPosition" -> {
                overlayCorner = call.argument<String>("corner") ?: "topRight"
                applyOverlay()
                result.success(true)
            }
            "setOverlayScale" -> {
                overlayScale = (call.argument<Int>("scale") ?: 18).coerceIn(5, 50)
                applyOverlay()
                result.success(true)
            }
            "clearOverlay" -> {
                overlayBitmap = null
                try {
                    overlayFilter?.let { stream?.getGlInterface()?.removeFilter(it) }
                } catch (_: Exception) {
                }
                overlayFilter = null
                result.success(true)
            }
            "stop" -> {
                try {
                    isStreaming = false
                    retriesLeft = 0
                    stopStats()
                    keepScreenOn(false)
                    stream?.let {
                        if (it.isRecording) it.stopRecord()
                        if (it.isStreaming) it.stopStream()
                    }
                    if (screenActive) stopScreenProjection()
                    screenActive = false
                    result.success(true)
                } catch (e: Exception) {
                    result.error("STOP_FAILED", e.message, null)
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun start(url: String, retries: Int, result: MethodChannel.Result) {
        if (!url.startsWith("rtmp://") && !url.startsWith("rtmps://")) {
            result.error("BAD_URL", "RTMP URL must start with rtmp:// or rtmps://", null)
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
            pendingStart = Triple(url, retries, result)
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
            }
            val cam = Camera2Source(ctx).also { cameraSource = it }
            val mic = MicrophoneSource().also { micSource = it }
            val s = GenericStream(ctx, checker, cam, mic).also { stream = it }
            if (!s.isStreaming) {
                if (s.isOnPreview) s.stopPreview()
                val rotation = CameraHelper.getCameraOrientation(ctx)
                val (w, h) = when (resolutionPreset) {
                    0 -> 854 to 480
                    2 -> 1920 to 1080
                    else -> 1280 to 720
                }
                val video = s.prepareVideo(w, h, videoBitrate, 30, 2, rotation)
                val audio = s.prepareAudio(44100, true, 128 * 1024, echoCanceler = micFilters, noiseSuppressor = micFilters)
                if (!video || !audio) {
                    result.error("PREPARE_FAILED", "Encoder rejected 720p30 settings", null)
                    return
                }
                prepared = true
                updateAudioVolume()
                updateAudioMute()
                preview?.let { view ->
                    try {
                        s.startPreview(view)
                    } catch (_: Exception) {
                        // Surface not ready yet; surfaceCreated will attach it.
                    }
                }
                applyOverlay()
                s.startStream(url)
                isStreaming = true
                screenActive = false
                maxRetries = retries
                retriesLeft = retries
                lastUrl = url
                startStats()
                keepScreenOn(true)
                if (recordRequested) startRecording(s, ctx)
            }
            result.success(true)
        } catch (e: Exception) {
            result.error("START_FAILED", e.message, null)
        }
    }

    private fun startScreen(url: String, retries: Int, result: MethodChannel.Result) {
        if (!url.startsWith("rtmp://") && !url.startsWith("rtmps://")) {
            result.error("BAD_URL", "RTMP URL must start with rtmp:// or rtmps://", null)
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
            pendingScreen = Triple(url, retries, result)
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
        pendingScreen = Triple(url, retries, result)
        val manager = act.getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
        act.startActivityForResult(manager.createScreenCaptureIntent(), SCREEN_REQUEST_CODE)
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
            prepared = false
            val s = GenericStream(ctx, checker, NoVideoSource(), MicrophoneSource().also { micSource = it }).also { stream = it }
            val (w, h) = when (resolutionPreset) {
                0 -> 480 to 854
                2 -> 1080 to 1920
                else -> 720 to 1280
            }
            val video = s.prepareVideo(w, h, videoBitrate, 30)
            val audio = s.prepareAudio(44100, true, 128 * 1024, echoCanceler = micFilters, noiseSuppressor = micFilters)
            if (!video || !audio) {
                result.error("PREPARE_FAILED", "Encoder rejected 720x1280 settings", null)
                return
            }
            s.changeVideoSource(ScreenSource(ctx, projection))
            // MediaProjection only emits frames when the screen changes.
            s.getGlInterface().setForceRender(true, 15)
            prepared = true
            updateAudioVolume()
            updateAudioMute()
            isStreaming = true
            screenActive = true
            applyOverlay()
            s.startStream(url)
            maxRetries = retries
            retriesLeft = retries
            lastUrl = url
            startStats()
            keepScreenOn(true)
            if (recordRequested) startRecording(s, ctx)
            result.success(true)
        } catch (e: Exception) {
            result.error("START_FAILED", e.message, null)
        }
    }

    private fun keepScreenOn(on: Boolean) {
        activity?.runOnUiThread { activity?.window?.decorView?.keepScreenOn = on }
    }

    private fun startStats() {
        stopStats()
        lastSentFrames = 0
        lastStatsAt = System.currentTimeMillis()
        val run = object : Runnable {
            override fun run() {
                val s = stream
                if (s == null || !isStreaming) return
                try {
                    val client = s.getStreamClient()
                    val sent = client.getSentVideoFrames()
                    val dropped = client.getDroppedVideoFrames()
                    val now = System.currentTimeMillis()
                    val dt = (now - lastStatsAt).coerceAtLeast(1)
                    lastFps = (((sent - lastSentFrames) * 1000) / dt).toInt().coerceAtLeast(0)
                    lastSentFrames = sent
                    lastStatsAt = now
                    notify("stats: fps=$lastFps dropped=$dropped")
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
        micSource?.microphoneVolume = (audioVolume.coerceIn(0, 100) / 100f)
    }

    private fun updateAudioMute() {
        val mic = micSource ?: return
        try {
            if (audioMuted) mic.mute() else mic.unMute()
        } catch (e: Exception) {
            notify("audio error: ${e.message}")
        }
    }

    private fun startRecording(s: GenericStream, ctx: Context) {
        if (s.isRecording) return
        val dir = ctx.getExternalFilesDir(null) ?: ctx.filesDir
        val path = File(dir, "openobs_${System.currentTimeMillis()}.mp4").absolutePath
        try {
            s.startRecord(path, listener = recordListener)
            notify("record: $path")
        } catch (e: Exception) {
            notify("record failed: ${e.message}")
        }
    }

    private fun stopScreenProjection() {
        ScreenCaptureService.onProjectionReady = null
        try {
            mediaProjection?.stop()
        } catch (_: Exception) {
        }
        mediaProjection = null
        appContext?.stopService(Intent(appContext, ScreenCaptureService::class.java))
    }

    private fun flipCamera(result: MethodChannel.Result) {
        if (!isStreaming || screenActive) {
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

    private fun applyOverlay() {
        val s = stream ?: return
        val bmp = overlayBitmap ?: return
        try {
            val filter = ImageFilterRender()
            filter.setImage(bmp)
            filter.setScale(overlayScale.toFloat(), overlayScale.toFloat())
            val corner = when (overlayCorner) {
                "topLeft" -> TranslateTo.TOP_LEFT
                "bottomLeft" -> TranslateTo.BOTTOM_LEFT
                "bottomRight" -> TranslateTo.BOTTOM_RIGHT
                else -> TranslateTo.TOP_RIGHT
            }
            filter.setPosition(corner)
            s.getGlInterface().setFilter(filter)
            overlayFilter = filter
        } catch (e: Exception) {
            notify("overlay error: ${e.message}")
        }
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
