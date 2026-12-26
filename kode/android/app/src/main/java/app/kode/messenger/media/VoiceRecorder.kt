package app.kode.messenger.media

import android.content.Context
import android.media.MediaRecorder
import android.os.Build
import java.io.File

class VoiceRecorder(private val context: Context) {
    private var recorder: MediaRecorder? = null
    private var file: File? = null

    fun start() {
        stopQuietly()
        val out = File(context.cacheDir, "voice-${System.currentTimeMillis()}.m4a")
        file = out
        val next = if (Build.VERSION.SDK_INT >= 31) MediaRecorder(context) else MediaRecorder()
        next.setAudioSource(MediaRecorder.AudioSource.MIC)
        next.setOutputFormat(MediaRecorder.OutputFormat.MPEG_4)
        next.setAudioEncoder(MediaRecorder.AudioEncoder.AAC)
        next.setAudioSamplingRate(44100)
        next.setOutputFile(out.absolutePath)
        next.prepare()
        next.start()
        recorder = next
    }

    fun stop(): ByteArray {
        return try {
            recorder?.stop()
            file?.readBytes() ?: ByteArray(0)
        } catch (_: Exception) {
            ByteArray(0)
        } finally {
            stopQuietly()
        }
    }

    fun cancel() {
        stopQuietly()
    }

    private fun stopQuietly() {
        runCatching { recorder?.reset() }
        runCatching { recorder?.release() }
        recorder = null
        file?.delete()
        file = null
    }
}
