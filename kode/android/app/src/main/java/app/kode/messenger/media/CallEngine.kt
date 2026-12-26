package app.kode.messenger.media

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.AudioTrack
import android.media.MediaRecorder
import app.kode.crypto.SealedSender
import kotlin.concurrent.thread

class CallEngine {
    @Volatile private var running = false
    private var recorder: AudioRecord? = null
    private var track: AudioTrack? = null
    var onCaptured: ((ByteArray) -> Unit)? = null

    fun start() {
        if (running) return
        val sampleRate = 16000
        val min = AudioRecord.getMinBufferSize(sampleRate, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT)
        recorder = AudioRecord(
            MediaRecorder.AudioSource.VOICE_COMMUNICATION,
            sampleRate,
            AudioFormat.CHANNEL_IN_MONO,
            AudioFormat.ENCODING_PCM_16BIT,
            min * 2,
        )
        track = AudioTrack.Builder()
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                    .build(),
            )
            .setAudioFormat(
                AudioFormat.Builder()
                    .setSampleRate(sampleRate)
                    .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                    .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                    .build(),
            )
            .setBufferSizeInBytes(min * 2)
            .setTransferMode(AudioTrack.MODE_STREAM)
            .build()
        running = true
        recorder?.startRecording()
        track?.play()
        thread(name = "kode-call-capture") {
            val buf = ByteArray(3200)
            while (running) {
                val read = recorder?.read(buf, 0, buf.size) ?: break
                if (read > 0) onCaptured?.invoke(buf.copyOf(read))
            }
        }
    }

    fun play(pcm: ByteArray) {
        track?.write(pcm, 0, pcm.size)
    }

    fun stop() {
        running = false
        recorder?.stop()
        recorder?.release()
        track?.stop()
        track?.release()
        recorder = null
        track = null
    }

    companion object {
        fun seal(pcm: ByteArray, key: ByteArray): ByteArray = SealedSender.sealAes(pcm, key)
        fun open(blob: ByteArray, key: ByteArray): ByteArray? = runCatching { SealedSender.openAes(blob, key) }.getOrNull()
    }
}
