package app.kode.messenger.net

import app.kode.crypto.Bytes
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Protocol
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONArray
import org.json.JSONObject
import java.util.concurrent.TimeUnit

data class RelayEnvelope(val id: String, val blob: ByteArray)

object SharedHttp {
    val client: OkHttpClient = OkHttpClient.Builder()
        .protocols(listOf(Protocol.HTTP_2, Protocol.HTTP_1_1))
        .connectTimeout(20, TimeUnit.SECONDS)
        .readTimeout(70, TimeUnit.SECONDS)
        .writeTimeout(20, TimeUnit.SECONDS)
        .retryOnConnectionFailure(true)
        .build()
}

class RelayClient(private val base: String = "https://kode-relay.apps.grok.bot") {
    private val jsonType = "application/json; charset=utf-8".toMediaType()
    private val client = SharedHttp.client

    suspend fun health(): Boolean = withContext(Dispatchers.IO) {
        runCatching {
            client.newCall(Request.Builder().url("$base/health").get().build()).execute().use { response ->
                response.isSuccessful && (response.body?.string()?.contains("\"ok\":true") == true)
            }
        }.getOrDefault(false)
    }

    suspend fun send(mailbox: String, id: String, blob: ByteArray): Boolean = post(
        "/v1/send",
        JSONObject().put("mailbox", mailbox).put("id", id).put("b", Bytes.b64(blob)),
    )

    suspend fun poll(mailbox: String, waitMs: Int): List<RelayEnvelope> = withContext(Dispatchers.IO) {
        val body = JSONObject().put("mailbox", mailbox).put("waitMs", waitMs).toString()
        val request = Request.Builder().url("$base/v1/poll").post(body.toRequestBody(jsonType)).build()
        client.newCall(request).execute().use { response ->
            if (!response.isSuccessful) return@use emptyList()
            val json = JSONObject(response.body?.string() ?: return@use emptyList())
            val items = json.optJSONArray("envelopes") ?: JSONArray()
            buildList {
                for (i in 0 until items.length()) {
                    val item = items.getJSONObject(i)
                    add(RelayEnvelope(item.getString("id"), Bytes.unb64(item.getString("b"))))
                }
            }
        }
    }

    suspend fun ack(mailbox: String, id: String) {
        post("/v1/ack", JSONObject().put("mailbox", mailbox).put("id", id))
    }

    suspend fun purge(mailbox: String) {
        post("/v1/inbox/purge", JSONObject().put("mailbox", mailbox))
    }

    suspend fun createHandshake(slot: String, card: ByteArray): Boolean =
        post("/v1/handshake/create", JSONObject().put("slot", slot).put("b", Bytes.b64(card)))

    suspend fun claimHandshake(slot: String, card: ByteArray): ByteArray? = withContext(Dispatchers.IO) {
        val body = JSONObject().put("slot", slot).put("b", Bytes.b64(card)).toString()
        val request = Request.Builder().url("$base/v1/handshake/claim").post(body.toRequestBody(jsonType)).build()
        client.newCall(request).execute().use { response ->
            if (!response.isSuccessful) return@use null
            val json = JSONObject(response.body?.string() ?: return@use null)
            json.optString("b").takeIf { it.isNotBlank() }?.let { Bytes.unb64(it) }
        }
    }

    suspend fun pollHandshake(slot: String): ByteArray? = withContext(Dispatchers.IO) {
        val body = JSONObject().put("slot", slot).toString()
        val request = Request.Builder().url("$base/v1/handshake/poll").post(body.toRequestBody(jsonType)).build()
        client.newCall(request).execute().use { response ->
            if (!response.isSuccessful) return@use null
            val json = JSONObject(response.body?.string() ?: return@use null)
            json.optString("b").takeIf { it.isNotBlank() }?.let { Bytes.unb64(it) }
        }
    }

    suspend fun get(path: String, query: Map<String, String> = emptyMap()): JSONObject? = withContext(Dispatchers.IO) {
        val url = buildString {
            append(base).append(path)
            if (query.isNotEmpty()) {
                append("?")
                append(query.entries.joinToString("&") { "${it.key}=${java.net.URLEncoder.encode(it.value, "UTF-8")}" })
            }
        }
        runCatching {
            client.newCall(Request.Builder().url(url).get().build()).execute().use { response ->
                if (!response.isSuccessful) null else JSONObject(response.body?.string() ?: return@use null)
            }
        }.getOrNull()
    }

    private suspend fun post(path: String, json: JSONObject): Boolean = withContext(Dispatchers.IO) {
        val request = Request.Builder().url("$base$path").post(json.toString().toRequestBody(jsonType)).build()
        runCatching { client.newCall(request).execute().use { it.isSuccessful } }.getOrDefault(false)
    }
}
