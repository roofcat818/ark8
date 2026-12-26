package app.kode.messenger.net

import android.util.Base64
import app.kode.crypto.CallFrame
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Protocol
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONObject
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread

class CallRelay {
    var onFrame: ((ByteArray) -> Unit)? = null
    var onVideo: ((ByteArray) -> Unit)? = null
    var onControl: ((String) -> Unit)? = null
    private val client = OkHttpClient.Builder()
        .protocols(listOf(Protocol.HTTP_2, Protocol.HTTP_1_1))
        .connectTimeout(20, TimeUnit.SECONDS)
        .readTimeout(15, TimeUnit.SECONDS)
        .writeTimeout(10, TimeUnit.SECONDS)
        .retryOnConnectionFailure(true)
        .build()
    private var sequence = 0
    private var lastSeq = -1
    private var secret = ByteArray(0)
    private var room = ""
    private var peer = ""
    private var relayBase = ""
    @Volatile private var running = false
    private var pollThread: Thread? = null
    private val pending = ArrayList<Byte>()
    private val chunkBytes = 3840

    fun connect(relayURL: String, room: String, secret: ByteArray) {
        disconnect()
        this.secret = secret
        this.room = room
        this.relayBase = relayURL.trimEnd('/')
        this.peer = CallFrame.roomToken().take(16)
        sequence = 0
        lastSeq = -1
        pending.clear()
        running = true
        pollThread = thread(name = "kode-call-audio", isDaemon = true) {
            while (running && room.isNotEmpty()) {
                pollAudio()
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

    fun sendVideo(jpeg: ByteArray) {
        if (secret.isEmpty() || jpeg.isEmpty()) return
        sequence += 1
        postRaw(CallFrame.seal(jpeg, sequence, CallFrame.sharedKey(secret)), "video", sequence)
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
        secret = ByteArray(0)
        room = ""
    }

    private fun postSealed(pcm: ByteArray) {
        sequence += 1
        val key = CallFrame.sharedKey(secret)
        postRaw(CallFrame.seal(pcm, sequence, key), "audio", sequence)
    }

    private fun postRaw(body: ByteArray, kind: String, seq: Int? = null) {
        if (seq == null) sequence += 1
        val usedSeq = seq ?: sequence
        val url = "$relayBase/v1/call-audio?room=$room&sender=$peer&seq=$usedSeq&kind=$kind"
        val request = Request.Builder()
            .url(url)
            .post(body.toRequestBody("application/octet-stream".toMediaType()))
            .build()
        runCatching { client.newCall(request).execute().close() }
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
            if (kind == "hangup" || kind == "decline") {
                onControl?.invoke(kind)
                continue
            }
            val blob = runCatching { Base64.decode(frame.optString("dataBase64"), Base64.DEFAULT) }.getOrNull() ?: continue
            if (secret.isEmpty()) continue
            val opened = CallFrame.open(blob, CallFrame.sharedKey(secret))?.second ?: continue
            if (kind == "video") onVideo?.invoke(opened) else onFrame?.invoke(opened)
        }
    }
}
