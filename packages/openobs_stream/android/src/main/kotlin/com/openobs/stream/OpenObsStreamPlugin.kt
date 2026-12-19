package com.openobs.stream

import android.app.Activity
import android.content.Context
import android.view.SurfaceHolder
import android.view.SurfaceView
import android.view.View
import com.pedro.common.ConnectChecker
import com.pedro.encoder.input.video.CameraHelper
import com.pedro.library.rtmp.RtmpCamera2
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMessageCodec
import io.flutter.plugin.platform.PlatformView
import io.flutter.plugin.platform.PlatformViewFactory

/** Camera + mic RTMP stream for the M0 spike, using RootEncoder. */
class OpenObsStreamPlugin : FlutterPlugin, MethodCallHandler, ActivityAware {
    private lateinit var channel: MethodChannel
    private var appContext: Context? = null
    private var activity: Activity? = null
    private var rtmp: RtmpCamera2? = null
    private var preview: SurfaceView? = null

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
        activity = binding.activity
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activity = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        activity = binding.activity
    }

    override fun onDetachedFromActivity() {
        activity = null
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
                    rtmp?.let { if (it.isStreaming) it.stopStream() }
                    result.success(true)
                } catch (e: Exception) {
                    result.error("STOP_FAILED", e.message, null)
                }
            }
            "switchCamera" -> {
                try {
                    rtmp?.switchCamera()
                    result.success(true)
                } catch (e: Exception) {
                    result.error("SWITCH_FAILED", e.message, null)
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
        try {
            val cam = rtmp ?: RtmpCamera2(ctx, checker).also { rtmp = it }
            if (!cam.isStreaming) {
                val rotation = CameraHelper.getCameraOrientation(ctx)
                val video = cam.prepareVideo(1280, 720, 30, 2500 * 1024, rotation)
                val audio = cam.prepareAudio(128 * 1024, 44100, true)
                if (!video || !audio) {
                    result.error("PREPARE_FAILED", "Encoder rejected 720p30 settings", null)
                    return
                }
                preview?.let { view ->
                    val surface = view.holder.surface
                    if (surface.isValid) {
                        try {
                            cam.startPreview(surface, view.width, view.height)
                        } catch (_: Exception) {
                            // Preview may already be running from surfaceCreated.
                        }
                    }
                }
                cam.startStream(url)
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
                    val cam = rtmp ?: return
                    try {
                        cam.startPreview(
                            holder.surface,
                            holder.surfaceFrame.width(),
                            holder.surfaceFrame.height(),
                        )
                    } catch (_: Exception) {
                        // Not prepared yet; start() will attach the preview later.
                    }
                }

                override fun surfaceChanged(holder: SurfaceHolder, format: Int, width: Int, height: Int) {}

                override fun surfaceDestroyed(holder: SurfaceHolder) {
                    try {
                        rtmp?.stopPreview()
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
