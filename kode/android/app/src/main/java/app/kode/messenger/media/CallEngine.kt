package app.kode.messenger.media

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.AudioTrack
import android.media.MediaRecorder
import android.os.Build
import kotlin.concurrent.thread

class CallEngine(private val context: Context) {
    @Volatile private var running = false
    @Volatile var muted = false
    private var recorder: AudioRecord? = null
    private var track: AudioTrack? = null
    var onCaptured: ((ByteArray) -> Unit)? = null
    private val audio = context.getSystemService(AudioManager::class.java)

    fun start() {
        if (running) return
        audio.mode = AudioManager.MODE_IN_COMMUNICATION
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
                if (read > 0 && !muted) onCaptured?.invoke(buf.copyOf(read))
            }
        }
    }

    fun play(pcm: ByteArray) {
        track?.write(pcm, 0, pcm.size)
    }

    fun applyRoute(speaker: Boolean, bluetooth: Boolean) {
        audio.mode = AudioManager.MODE_IN_COMMUNICATION
        if (bluetooth) {
            audio.isSpeakerphoneOn = false
            if (Build.VERSION.SDK_INT >= 31) {
                val device = audio.availableCommunicationDevices.firstOrNull {
                    it.type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO || it.type == AudioDeviceInfo.TYPE_BLE_HEADSET
                }
                if (device != null) audio.setCommunicationDevice(device)
            } else {
                @Suppress("DEPRECATION")
                audio.startBluetoothSco()
                @Suppress("DEPRECATION")
                audio.isBluetoothScoOn = true
            }
            return
        }
        if (Build.VERSION.SDK_INT >= 31) audio.clearCommunicationDevice()
        @Suppress("DEPRECATION")
        audio.isBluetoothScoOn = false
        audio.isSpeakerphoneOn = speaker
    }

    fun stop() {
        running = false
        recorder?.stop()
        recorder?.release()
        track?.stop()
        track?.release()
        recorder = null
        track = null
        if (Build.VERSION.SDK_INT >= 31) audio.clearCommunicationDevice()
        audio.isSpeakerphoneOn = false
        audio.mode = AudioManager.MODE_NORMAL
    }
}
