package com.openobs.stream

import android.media.AudioAttributes
import android.media.AudioPlaybackCaptureConfiguration
import android.media.MediaRecorder
import android.media.projection.MediaProjection
import android.os.Build
import androidx.annotation.RequiresApi
import com.pedro.encoder.Frame
import com.pedro.encoder.input.audio.GetMicrophoneData
import com.pedro.encoder.input.audio.MicrophoneManager
import com.pedro.encoder.input.sources.audio.AudioSource

/**
 * Mixes the microphone with audio played by other apps, captured through the
 * screen-capture MediaProjection (Android 10+).
 */
@RequiresApi(Build.VERSION_CODES.Q)
class InternalAudioSource(
    private val projection: MediaProjection,
) : AudioSource(), GetMicrophoneData {

    private val microphone = MicrophoneManager(this)

    override fun create(
        sampleRate: Int,
        isStereo: Boolean,
        echoCanceler: Boolean,
        noiseSuppressor: Boolean,
    ): Boolean {
        val config = AudioPlaybackCaptureConfiguration.Builder(projection)
            .addMatchingUsage(AudioAttributes.USAGE_MEDIA)
            .addMatchingUsage(AudioAttributes.USAGE_GAME)
            .addMatchingUsage(AudioAttributes.USAGE_UNKNOWN)
            .build()
        return microphone.createMixMicrophone(
            MediaRecorder.AudioSource.MIC,
            config,
            sampleRate,
            isStereo,
            echoCanceler,
            noiseSuppressor,
        )
    }

    override fun start(getMicrophoneData: GetMicrophoneData) {
        this.getMicrophoneData = getMicrophoneData
        microphone.start()
    }

    override fun inputPCMData(frame: Frame) {
        getMicrophoneData?.inputPCMData(frame)
    }

    override fun stop() = microphone.stop()

    override fun isRunning(): Boolean = microphone.isRunning

    override fun release() = microphone.stop()

    fun mute() = microphone.mute()

    fun unMute() = microphone.unMute()

    var microphoneVolume: Float
        get() = microphone.microphoneVolume
        set(value) {
            microphone.microphoneVolume = value
        }
}
