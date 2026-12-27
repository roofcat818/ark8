package app.kode.messenger.net

import android.util.Base64
import app.kode.crypto.CallFrame
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONObject
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicReference
import kotlin.concurrent.thread

class CallRelay {
    var onFrame: ((ByteArray) -> Unit)? = null
    var onVideo: ((ByteArray) -> Unit)? = null
    var onControl: ((String) -> Unit)? = null
    var onSignal: ((ByteArray) -> Unit)? = null
    private val client = SharedHttp.client
    private val audioExecutor = Executors.newSingleThreadExecutor { runnable ->
        Thread(runnable, "kode-call-audio-post").apply { isDaemon = true }
    }
    private val videoExecutor = Executors.newSingleThreadExecutor { runnable ->
        Thread(runnable, "kode-call-video-post").apply { isDaemon = true }
    }
    private val sequence = AtomicInteger(0)
    private val signalSequence = AtomicInteger(0)
    private var lastSeq = -1
    private var lastSignalSeq = -1
    private var secret = ByteArray(0)
    private var room = ""
    private var peer = ""
    private var relayBase = ""
    @Volatile private var running = false
    private var pollThread: Thread? = null
    private var signalPollThread: Thread? = null
    private val pending = ArrayList<Byte>()
    private val chunkBytes = 3840
    private val latestVideo = AtomicReference<ByteArray?>(null)
    private val videoInFlight = AtomicBoolean(false)

    fun connect(relayURL: String, room: String, secret: ByteArray) {
        disconnect()
        this.secret = secret
        this.room = room
        this.relayBase = relayURL.trimEnd('/')
        this.peer = CallFrame.roomToken().take(16)
        sequence.set(0)
        signalSequence.set(0)
        lastSeq = -1
        lastSignalSeq = -1
        pending.clear()
        running = true
        pollThread = thread(name = "kode-call-audio", isDaemon = true) {
            while (running && room.isNotEmpty()) {
                pollAudio()
            }
        }
        signalPollThread = thread(name = "kode-call-signal", isDaemon = true) {
            while (running && room.isNotEmpty()) {
                pollSignal()
            }
        }
    }

    fun send(pcm: ByteArray) {
        if (secret.isEmpty() || pcm.isEmpty()) return
        synchronized(pending) {
            pcm.forEach { pending.add(it) }
            while (pending.size >= chunkBytes) {
                val chunk = ByteArray(chunkBytes) { pending[it] }
                repeat(chunkBytes) { pending.removeAt(0) }
                postSealed(chunk)
            }
        }
    }

    fun sendControl(kind: String) {
        postRaw(kind.toByteArray(), kind)
    }

    fun sendSignal(blob: ByteArray) {
        if (blob.isEmpty() || room.isEmpty()) return
        val seq = signalSequence.incrementAndGet()
        val url = "$relayBase/v1/call-signal?room=$room&sender=$peer&seq=$seq"
        val request = Request.Builder()
            .url(url)
            .post(blob.toRequestBody("application/octet-stream".toMediaType()))
            .build()
        audioExecutor.execute {
            runCatching { client.newCall(request).execute().close() }
        }
    }

    fun sendVideo(jpeg: ByteArray) {
        if (secret.isEmpty() || jpeg.isEmpty()) return
        latestVideo.set(jpeg)
        flushLatestVideo()
    }

    fun disconnect() {
        synchronized(pending) {
            if (pending.isNotEmpty() && secret.isNotEmpty()) {
                postSealed(ByteArray(pending.size) { pending[it] })
            }
            pending.clear()
        }
        running = false
        pollThread?.interrupt()
        pollThread = null
        signalPollThread?.interrupt()
        signalPollThread = null
        secret = ByteArray(0)
        room = ""
        latestVideo.set(null)
        videoInFlight.set(false)
    }

    private fun flushLatestVideo() {
        if (!videoInFlight.compareAndSet(false, true)) return
        videoExecutor.execute {
            try {
                val jpeg = latestVideo.getAndSet(null) ?: return@execute
                if (secret.isEmpty()) return@execute
                val seq = sequence.incrementAndGet()
                postRaw(CallFrame.seal(jpeg, seq, CallFrame.sharedKey(secret)), "video", seq, video = true)
            } finally {
                videoInFlight.set(false)
                if (latestVideo.get() != null) flushLatestVideo()
            }
        }
    }

    private fun postSealed(pcm: ByteArray) {
        val seq = sequence.incrementAndGet()
        val key = CallFrame.sharedKey(secret)
        postRaw(CallFrame.seal(pcm, seq, key), "audio", seq)
    }

    private fun postRaw(body: ByteArray, kind: String, seq: Int? = null, video: Boolean = false) {
        val usedSeq = seq ?: sequence.incrementAndGet()
        val url = "$relayBase/v1/call-audio?room=$room&sender=$peer&seq=$usedSeq&kind=$kind"
        val request = Request.Builder()
            .url(url)
            .post(body.toRequestBody("application/octet-stream".toMediaType()))
            .build()
        val call = client.newCall(request)
        if (video) {
            runCatching { call.execute().close() }
        } else {
            audioExecutor.execute {
                runCatching { call.execute().close() }
            }
        }
    }

    private fun pollAudio() {
        val url = "$relayBase/v1/call-audio?room=$room&peer=$peer&after=$lastSeq&wait=10000"
        val request = Request.Builder().url(url).get().build()
        val payload = runCatching {
            client.newCall(request).execute().use { response ->
                if (!response.isSuccessful) return@use null
                response.body?.string()
            }
        }.getOrNull() ?: return
        val frames = runCatching { JSONObject(payload).optJSONArray("frames") }.getOrNull() ?: return
        for (i in 0 until frames.length()) {
            val frame = frames.optJSONObject(i) ?: continue
            lastSeq = maxOf(lastSeq, frame.optInt("seq", lastSeq))
            val kind = frame.optString("kind", "audio")
            if (kind == "hangup" || kind == "decline" || kind == "video_off") {
                onControl?.invoke(kind)
                continue
            }
            val blob = runCatching { Base64.decode(frame.optString("dataBase64"), Base64.DEFAULT) }.getOrNull() ?: continue
            if (secret.isEmpty()) continue
            val opened = CallFrame.open(blob, CallFrame.sharedKey(secret))?.second ?: continue
            if (kind == "video") onVideo?.invoke(opened) else onFrame?.invoke(opened)
        }
    }

    private fun pollSignal() {
        val url = "$relayBase/v1/call-signal?room=$room&peer=$peer&after=$lastSignalSeq&wait=10000"
        val request = Request.Builder().url(url).get().build()
        val payload = runCatching {
            client.newCall(request).execute().use { response ->
                if (!response.isSuccessful) return@use null
                response.body?.string()
            }
        }.getOrNull() ?: run {
            runCatching { Thread.sleep(400) }
            return
        }
        val frames = runCatching { JSONObject(payload).optJSONArray("frames") }.getOrNull() ?: return
        for (i in 0 until frames.length()) {
            val frame = frames.optJSONObject(i) ?: continue
            lastSignalSeq = maxOf(lastSignalSeq, frame.optInt("seq", lastSignalSeq))
            val blob = runCatching { Base64.decode(frame.optString("dataBase64"), Base64.DEFAULT) }.getOrNull() ?: continue
            onSignal?.invoke(blob)
        }
    }
}
