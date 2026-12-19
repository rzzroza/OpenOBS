package com.openobs.stream

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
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
import com.pedro.encoder.input.sources.video.NoVideoSource
import com.pedro.encoder.input.sources.video.ScreenSource
import com.pedro.encoder.input.video.CameraHelper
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
    }

    private lateinit var channel: MethodChannel
    private var appContext: Context? = null
    private var activityBinding: ActivityPluginBinding? = null
    private val activity: Activity? get() = activityBinding?.activity
    private var stream: GenericStream? = null
    private var preview: SurfaceView? = null
    private var prepared = false
    private var pendingStart: Pair<String, MethodChannel.Result>? = null
    private var mediaProjection: MediaProjection? = null
    private var pendingScreen: Pair<String, MethodChannel.Result>? = null
    private var screenMode = false
    private var recordRequested = false
    private var micFilters = true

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
                        startStream(pending.first, pending.second)
                    } else {
                        pending.second.error(
                            "PERMISSION_DENIED",
                            "Camera and microphone permission required",
                            null,
                        )
                    }
                    return true
                }
                pendingScreen?.let { pending ->
                    if (granted) {
                        requestScreenProjection(pending.first, pending.second)
                    } else {
                        pendingScreen = null
                        pending.second.error(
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
                if (requestCode != SCREEN_REQUEST_CODE) return false
                val pending = pendingScreen
                val act = activity
                if (resultCode != Activity.RESULT_OK || data == null || pending == null || act == null) {
                    pendingScreen = null
                    pending?.second?.error("SCREEN_DENIED", "Screen capture permission denied", null)
                    return true
                }
                ScreenCaptureService.onProjectionReady = { projection ->
                    mediaProjection = projection
                    activity?.runOnUiThread {
                        pendingScreen?.let { p ->
                            pendingScreen = null
                            startScreenStream(projection, p.first, p.second)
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
        override fun onConnectionSuccess() = notify("connected")
        override fun onConnectionFailed(reason: String) = notify("failed: $reason")
        override fun onDisconnect() = notify("disconnected")
        override fun onAuthError() = notify("auth error")
        override fun onAuthSuccess() = notify("auth success")
        override fun onNewBitrate(bitrate: Long) = notify("bitrate: ${bitrate / 1024} kbps")
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "start" -> {
                recordRequested = call.argument<Boolean>("record") ?: false
                micFilters = call.argument<Boolean>("filters") ?: true
                start(call.argument<String>("url").orEmpty(), result)
            }
            "startScreen" -> {
                recordRequested = call.argument<Boolean>("record") ?: false
                micFilters = call.argument<Boolean>("filters") ?: true
                startScreen(call.argument<String>("url").orEmpty(), result)
            }
            "stop" -> {
                try {
                    stream?.let {
                        if (it.isRecording) it.stopRecord()
                        if (it.isStreaming) it.stopStream()
                    }
                    if (screenMode) stopScreenProjection()
                    result.success(true)
                } catch (e: Exception) {
                    result.error("STOP_FAILED", e.message, null)
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun start(url: String, result: MethodChannel.Result) {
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
            pendingStart = url to result
            ActivityCompat.requestPermissions(
                act,
                arrayOf(Manifest.permission.CAMERA, Manifest.permission.RECORD_AUDIO),
                REQUEST_CODE,
            )
            return
        }
        startStream(url, result)
    }

    private fun startStream(url: String, result: MethodChannel.Result) {
        val ctx = activity ?: appContext
        if (ctx == null) {
            result.error("NO_CONTEXT", "Plugin not attached", null)
            return
        }
        if (screenMode) {
            // The stream still holds the screen source; rebuild it for the camera.
            stopScreenProjection()
            try {
                stream?.release()
            } catch (_: Exception) {
            }
            stream = null
            prepared = false
            screenMode = false
        }
        try {
            val s = stream ?: GenericStream(ctx, checker).also { stream = it }
            if (!s.isStreaming) {
                if (s.isOnPreview) s.stopPreview()
                val rotation = CameraHelper.getCameraOrientation(ctx)
                val video = s.prepareVideo(1280, 720, 2500 * 1024, 30, 2, rotation)
                val audio = s.prepareAudio(44100, true, 128 * 1024, echoCanceler = micFilters, noiseSuppressor = micFilters)
                if (!video || !audio) {
                    result.error("PREPARE_FAILED", "Encoder rejected 720p30 settings", null)
                    return
                }
                prepared = true
                preview?.let { view ->
                    try {
                        s.startPreview(view)
                    } catch (_: Exception) {
                        // Surface not ready yet; surfaceCreated will attach it.
                    }
                }
                s.startStream(url)
                if (recordRequested) startRecording(s, ctx)
            }
            result.success(true)
        } catch (e: Exception) {
            result.error("START_FAILED", e.message, null)
        }
    }

    private fun startScreen(url: String, result: MethodChannel.Result) {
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
            pendingScreen = url to result
            ActivityCompat.requestPermissions(
                act,
                arrayOf(Manifest.permission.RECORD_AUDIO),
                REQUEST_CODE,
            )
            return
        }
        requestScreenProjection(url, result)
    }

    @RequiresApi(Build.VERSION_CODES.LOLLIPOP)
    private fun requestScreenProjection(url: String, result: MethodChannel.Result) {
        val act = activity
        if (act == null) {
            result.error("NO_ACTIVITY", "Activity not available", null)
            return
        }
        if (mediaProjection != null) stopScreenProjection()
        pendingScreen = url to result
        val manager = act.getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
        act.startActivityForResult(manager.createScreenCaptureIntent(), SCREEN_REQUEST_CODE)
    }

    @RequiresApi(Build.VERSION_CODES.LOLLIPOP)
    private fun startScreenStream(
        projection: MediaProjection,
        url: String,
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
            val s = GenericStream(ctx, checker).also { stream = it }
            // Prepare with a permission-free source, then swap in the projection.
            s.changeVideoSource(NoVideoSource())
            val video = s.prepareVideo(720, 1280, 2500 * 1024, 30)
            val audio = s.prepareAudio(44100, true, 128 * 1024, echoCanceler = micFilters, noiseSuppressor = micFilters)
            if (!video || !audio) {
                result.error("PREPARE_FAILED", "Encoder rejected 720x1280 settings", null)
                return
            }
            s.changeVideoSource(ScreenSource(ctx, projection))
            // MediaProjection only emits frames when the screen changes.
            s.getGlInterface().setForceRender(true, 15)
            prepared = true
            screenMode = true
            s.startStream(url)
            if (recordRequested) startRecording(s, ctx)
            result.success(true)
        } catch (e: Exception) {
            result.error("START_FAILED", e.message, null)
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
