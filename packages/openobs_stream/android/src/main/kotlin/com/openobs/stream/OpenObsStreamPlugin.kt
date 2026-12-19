package com.openobs.stream

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.pm.PackageManager
import android.view.SurfaceHolder
import android.view.SurfaceView
import android.view.View
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import com.pedro.common.ConnectChecker
import com.pedro.encoder.input.video.CameraHelper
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

/** Camera + mic RTMP stream for the M0 spike, using RootEncoder. */
class OpenObsStreamPlugin : FlutterPlugin, MethodChannel.MethodCallHandler, ActivityAware {
    private companion object {
        const val REQUEST_CODE = 4101
    }

    private lateinit var channel: MethodChannel
    private var appContext: Context? = null
    private var activityBinding: ActivityPluginBinding? = null
    private val activity: Activity? get() = activityBinding?.activity
    private var stream: GenericStream? = null
    private var preview: SurfaceView? = null
    private var prepared = false
    private var pendingStart: Pair<String, MethodChannel.Result>? = null

    private val permissionListener =
        object : PluginRegistry.RequestPermissionsResultListener {
            override fun onRequestPermissionsResult(
                requestCode: Int,
                permissions: Array<out String>,
                grantResults: IntArray,
            ): Boolean {
                if (requestCode != REQUEST_CODE) return false
                val pending = pendingStart ?: return true
                pendingStart = null
                if (grantResults.isNotEmpty() &&
                    grantResults.all { it == PackageManager.PERMISSION_GRANTED }
                ) {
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
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activityBinding = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        activityBinding = binding
        binding.addRequestPermissionsResultListener(permissionListener)
    }

    override fun onDetachedFromActivity() {
        activityBinding?.removeRequestPermissionsResultListener(permissionListener)
        activityBinding = null
        try {
            stream?.let { if (it.isStreaming) it.stopStream() }
        } catch (_: Exception) {
        }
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
        override fun onNewBitrate(bitrate: Long) {}
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "start" -> start(call.argument<String>("url").orEmpty(), result)
            "stop" -> {
                try {
                    stream?.let { if (it.isStreaming) it.stopStream() }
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
        try {
            val s = stream ?: GenericStream(ctx, checker).also { stream = it }
            if (!s.isStreaming) {
                if (s.isOnPreview) s.stopPreview()
                val rotation = CameraHelper.getCameraOrientation(ctx)
                val video = s.prepareVideo(1280, 720, 2500 * 1024, 30, 2, rotation)
                val audio = s.prepareAudio(44100, true, 128 * 1024)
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
            }
            result.success(true)
        } catch (e: Exception) {
            result.error("START_FAILED", e.message, null)
        }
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
