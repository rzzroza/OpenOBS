package com.openobs.stream

import com.pedro.encoder.Frame
import com.pedro.encoder.input.audio.GetMicrophoneData
import com.pedro.encoder.input.audio.MicrophoneManager
import com.pedro.encoder.input.sources.audio.AudioSource
import kotlin.math.sqrt

/** Microphone source that reports a smoothed RMS level (0..1) for the UI VU meter. */
class RmsAudioSource(
    private val onLevel: (Float) -> Unit,
) : AudioSource(), GetMicrophoneData {

    private val microphone = MicrophoneManager(this)
    private var smoothed = 0f

    override fun create(
        sampleRate: Int,
        isStereo: Boolean,
        echoCanceler: Boolean,
        noiseSuppressor: Boolean,
    ): Boolean = microphone.createMicrophone(sampleRate, isStereo, echoCanceler, noiseSuppressor)

    override fun start(getMicrophoneData: GetMicrophoneData) {
        this.getMicrophoneData = getMicrophoneData
        microphone.start()
    }

    override fun inputPCMData(frame: Frame) {
        getMicrophoneData?.inputPCMData(frame)
        var sum = 0.0
        var i = frame.offset
        val end = frame.offset + frame.size - 1
        while (i < end) {
            val sample =
                ((frame.buffer[i].toInt() and 0xFF) or (frame.buffer[i + 1].toInt() shl 8)).toShort().toInt()
            sum += sample.toDouble() * sample
            i += 2
        }
        val count = (frame.size / 2).coerceAtLeast(1)
        val rms = (sqrt(sum / count) / 32768.0).toFloat()
        smoothed = maxOf(rms, smoothed * 0.7f)
        onLevel(smoothed)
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
