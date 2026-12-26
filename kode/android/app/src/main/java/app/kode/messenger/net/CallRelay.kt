package app.kode.messenger.net

import app.kode.crypto.CallFrame
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import okio.ByteString
import java.util.concurrent.TimeUnit

class CallRelay {
    var onFrame: ((ByteArray) -> Unit)? = null
    private val client = OkHttpClient.Builder()
        .connectTimeout(20, TimeUnit.SECONDS)
        .readTimeout(0, TimeUnit.SECONDS)
        .build()
    private var socket: WebSocket? = null
    private var sequence = 0
    private var secret = ByteArray(0)
    private var room = ""

    fun connect(relayURL: String, room: String, secret: ByteArray) {
        disconnect()
        this.secret = secret
        this.room = room
        sequence = 0
        val ws = relayURL.replace("https://", "wss://").replace("http://", "ws://").trimEnd('/')
        val request = Request.Builder().url("$ws/v1/call-ws?room=$room").build()
        socket = client.newWebSocket(request, object : WebSocketListener() {
            override fun onMessage(webSocket: WebSocket, bytes: ByteString) {
                if (secret.isEmpty()) return
                val key = CallFrame.deriveKey(secret, room)
                CallFrame.open(bytes.toByteArray(), key)?.second?.let { onFrame?.invoke(it) }
            }

            override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) {}
        })
    }

    fun send(pcm: ByteArray) {
        val live = socket ?: return
        if (secret.isEmpty() || pcm.isEmpty()) return
        sequence += 1
        val key = CallFrame.deriveKey(secret, room)
        live.send(ByteString.of(*CallFrame.seal(pcm, sequence, key)))
    }

    fun disconnect() {
        socket?.close(1000, null)
        socket = null
        secret = ByteArray(0)
        room = ""
    }
}
