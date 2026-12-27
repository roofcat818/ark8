package app.kode.messenger

import android.app.Application
import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.security.crypto.EncryptedSharedPreferences
import androidx.security.crypto.MasterKey
import app.kode.crypto.Bytes
import app.kode.crypto.FeedVideoCard
import app.kode.crypto.Handshake
import app.kode.crypto.HandshakeCard
import app.kode.crypto.LocalIdentity
import app.kode.crypto.MeetCode
import app.kode.crypto.MsnShortcuts
import app.kode.crypto.NowPlayingTrack
import app.kode.crypto.OutboxRetry
import app.kode.crypto.ProfilePrivacy
import app.kode.crypto.RatchetState
import app.kode.crypto.SealedSender
import app.kode.crypto.SocialCodec
import app.kode.crypto.SymmetricRatchet
import app.kode.crypto.CallFallbackMachine
import app.kode.crypto.CallFrame
import app.kode.crypto.CallSignalMessage
import app.kode.crypto.CallSignaling
import app.kode.crypto.CallTransportPhase
import app.kode.crypto.inboxTokenHex
import app.kode.crypto.isInitiator
import app.kode.crypto.pairwiseRoot
import app.kode.crypto.sharedSecret
import app.kode.messenger.media.CallCamera
import app.kode.messenger.media.CallEngine
import app.kode.messenger.media.WebRTCCallEngine
import org.webrtc.IceCandidate
import org.webrtc.SessionDescription
import org.webrtc.VideoTrack
import app.kode.messenger.R
import app.kode.messenger.net.CallRelay
import app.kode.messenger.net.RelayClient
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import org.json.JSONObject
import java.io.File
import java.util.UUID

@Serializable data class ContactRec(
    val id: String,
    var displayName: String,
    val agreementPub: String,
    val signingPub: String,
    var inboxToken: String,
    var bio: String = "Güvenlik için KODE",
    var presence: String = "available",
    var aboutHidden: Boolean = false,
    var avatarHidden: Boolean = false,
    var archived: Boolean = false,
    var blocked: Boolean = false,
    var nowPlaying: NowPlayingTrack? = null,
    var lastReadAt: Long = 0,
) {
    val shownName: String get() = displayName.ifBlank { id }
}

@Serializable data class MessageRec(
    val id: String,
    val contactID: String,
    var kind: String,
    var text: String,
    val outgoing: Boolean,
    val createdAt: Long,
    var expiresAt: Long,
    var status: String = "sending",
    var replyTo: String? = null,
    var reaction: String? = null,
    var payloadJSON: String? = null,
    var mediaB64: String? = null,
    var viewOnceOpened: Boolean = false,
    var listened: Boolean = false,
)

@Serializable data class CallRec(
    val id: String,
    val contactID: String,
    val contactName: String,
    val outgoing: Boolean,
    var missed: Boolean,
    val startedAt: Long,
    var duration: Long = 0,
)

@Serializable data class SettingsRec(
    var language: String = "tr",
    var theme: String = "oled",
    var accent: String = "C81E32",
    var hideNowPlaying: Boolean = false,
    var biometricLock: Boolean = false,
    var shareAvatar: Boolean = true,
    var shareAbout: Boolean = true,
    var lastFmUser: String = "",
    var nowPlayingSource: String = "off",
    var feedChannels: List<String> = emptyList(),
    var feedRegion: String = "",
    var displayName: String = "",
    var bio: String = "Güvenlik için KODE",
    var presence: String = "available",
    var onboarded: Boolean = false,
    var guideSeen: Boolean = false,
)

@Serializable data class VaultSnap(
    val agreementPriv: String,
    val signingPriv: String,
    val contacts: List<ContactRec>,
    val messages: List<MessageRec>,
    val calls: List<CallRec>,
    val settings: SettingsRec,
    val sessions: Map<String, SessionSnap>,
)

@Serializable data class SessionSnap(
    val rootKey: String,
    val sendChain: String,
    val recvChain: String,
    val sendCount: Int,
    val recvCount: Int,
    val previousSendCount: Int,
)

data class OutboxItem(val messageID: String?, val mailbox: String, val envelopeID: String, val blob: ByteArray, var attempts: Int = 0)

data class GifItem(val id: String, val previewUrl: String, val mp4Url: String, val title: String)

class KodeModel(private val app: Application) {
    companion object { var instance: KodeModel? = null }

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }
    private val relay = RelayClient()
    private val vaultFile = File(app.filesDir, "kode-vault.json")
    private val prefs = EncryptedSharedPreferences.create(
        app,
        "kode.secure",
        MasterKey.Builder(app).setKeyScheme(MasterKey.KeyScheme.AES256_GCM).build(),
        EncryptedSharedPreferences.PrefKeyEncryptionScheme.AES256_SIV,
        EncryptedSharedPreferences.PrefValueEncryptionScheme.AES256_GCM,
    )

    lateinit var identity: LocalIdentity
        private set
    var settings by mutableStateOf(SettingsRec())
    val contacts = mutableStateListOf<ContactRec>()
    val messages = mutableStateListOf<MessageRec>()
    val calls = mutableStateListOf<CallRec>()
    var connected by mutableStateOf(false)
    var locked by mutableStateOf(false)
    var meetCode by mutableStateOf("")
    var toast by mutableStateOf<String?>(null)
    var activeChat by mutableStateOf<String?>(null)
    var activeCall by mutableStateOf<CallRec?>(null)
    var incomingCall by mutableStateOf<CallRec?>(null)
    var callPhase by mutableStateOf("")
    var nudgeShake by mutableStateOf(false)
    var nudgeEventID by mutableStateOf(0)
    var nowPlaying by mutableStateOf<NowPlayingTrack?>(null)
    var feeds by mutableStateOf<List<FeedVideoCard>>(emptyList())
    var pollWaitMs = 5000
    var selectedTab by mutableStateOf(2)
    var showFeeds by mutableStateOf(false)
    var showNowPlaying by mutableStateOf(false)
    var showSettings by mutableStateOf(false)
    var showIdentity by mutableStateOf(false)
    var miniPlayer by mutableStateOf<FeedVideoCard?>(null)
    var incomingBanner by mutableStateOf<Pair<String, String>?>(null)
    var emojiEffect by mutableStateOf<String?>(null)
    var emojiEventID by mutableStateOf(0)
    var callMuted by mutableStateOf(false)
    var callSpeaker by mutableStateOf(false)
    var callBluetooth by mutableStateOf(false)
    var callCameraOn by mutableStateOf(false)
    var remoteCallJPEG by mutableStateOf<ByteArray?>(null)
    var callPathStatus by mutableStateOf("")
    var remoteWebRTCVideo by mutableStateOf(false)
    var radioMode by mutableStateOf(false)

    private val sessions = mutableMapOf<String, RatchetState>()
    private val outbox = mutableListOf<OutboxItem>()
    private var pollJob: Job? = null
    private var meetJob: Job? = null
    private var persistJob: Job? = null
    private var ringJob: Job? = null
    private val callEngine = CallEngine(app)
    private val callRelay = CallRelay()
    val callCamera = CallCamera(app)
    val webrtc = WebRTCCallEngine(app)
    private var callRoom = ""
    private var callSecret = ByteArray(0)
    private var callKey = ByteArray(0)
    private var fallbackMachine = CallFallbackMachine()
    private var fallbackJob: Job? = null
    private var signalSeq = 0
    private var relayMediaStarted = false
    var remoteVideoTrack by mutableStateOf<VideoTrack?>(null)
    var localVideoTrack by mutableStateOf<VideoTrack?>(null)

    init {
        instance = this
        restore()
        if (settings.biometricLock) locked = true
        startLoops()
        if (settings.onboarded) startMeet()
    }

    fun t(key: String) = L10n.t(key, settings.language)
    fun ownInbox() = inboxTokenHex(identity.publicIdentity.agreement)

    fun completeOnboarding(name: String) {
        settings = settings.copy(displayName = name.trim(), onboarded = true, bio = settings.bio.ifBlank { "Güvenlik için KODE" })
        persist()
        startMeet()
        broadcastProfile()
    }

    fun markGuideSeen() {
        settings = settings.copy(guideSeen = true)
        persist()
    }

    fun updateSettings(block: (SettingsRec) -> SettingsRec) {
        settings = block(settings)
        persist()
        broadcastProfile()
    }

    fun clearCalls() {
        calls.clear()
        persist()
    }

    fun dismissOverlays() {
        showIdentity = false
        showSettings = false
        showFeeds = false
        showNowPlaying = false
        activeChat = null
    }

    fun selectTab(index: Int) {
        dismissOverlays()
        selectedTab = index
    }

    fun unreadCount(contact: ContactRec): Int =
        messages.count { it.contactID == contact.id && !it.outgoing && it.createdAt > contact.lastReadAt }

    fun markChatRead(contact: ContactRec) {
        val idx = contacts.indexOfFirst { it.id == contact.id }
        if (idx >= 0) contacts[idx] = contacts[idx].copy(lastReadAt = System.currentTimeMillis())
        persist()
    }

    fun retryFailed(message: MessageRec) {
        if (message.status != "failed") return
        val contact = contacts.firstOrNull { it.id == message.contactID } ?: return
        mark(message.id, "sending")
        transmit(if (message.kind == "text") "text" else message.kind, message.text.toByteArray(), contact, message.replyTo, message.id)
    }

    suspend fun fetchGIFs(query: String): List<GifItem> {
        val json = relay.get("/v1/gifs", if (query.isBlank()) emptyMap() else mapOf("q" to query)) ?: return emptyList()
        val items = json.optJSONArray("items") ?: return emptyList()
        return buildList {
            for (i in 0 until items.length()) {
                val item = items.getJSONObject(i)
                add(GifItem(item.optString("id"), item.optString("previewUrl"), item.optString("mp4Url"), item.optString("title")))
            }
        }
    }

    fun sendGIF(gif: GifItem, contact: ContactRec) {
        sendText(gif.mp4Url.ifBlank { gif.previewUrl }, contact)
    }

    fun sendText(text: String, contact: ContactRec, replyTo: String? = null) {
        val trimmed = MsnShortcuts.convert(text.trim())
        if (trimmed.isEmpty() || contact.blocked) return
        val now = System.currentTimeMillis()
        val message = MessageRec(UUID.randomUUID().toString(), contact.id, "text", trimmed, true, now, now + 86_400_000, replyTo = replyTo)
        messages.add(message)
        persist()
        triggerEmoji(trimmed)
        transmit("text", trimmed.toByteArray(), contact, replyTo, message.id)
        markChatRead(contact)
        transmit("typing", "idle".toByteArray(), contact, null, null)
    }

    fun sendNudge(contact: ContactRec) {
        val now = System.currentTimeMillis()
        val message = MessageRec(UUID.randomUUID().toString(), contact.id, "nudge", t("chat.nudge"), true, now, now + 86_400_000)
        messages.add(message)
        transmit("nudge", "nudge".toByteArray(), contact, null, message.id)
        triggerNudge()
    }

    fun sendVoice(bytes: ByteArray, contact: ContactRec) {
        val now = System.currentTimeMillis()
        val message = MessageRec(UUID.randomUUID().toString(), contact.id, "voice", t("chat.voice"), true, now, now + 86_400_000, mediaB64 = Bytes.b64(bytes), listened = true)
        messages.add(message)
        persist()
        transmit("voice", bytes, contact, null, message.id)
    }

    fun sendViewOnce(bytes: ByteArray, contact: ContactRec) {
        val now = System.currentTimeMillis()
        val message = MessageRec(UUID.randomUUID().toString(), contact.id, "viewOnce", t("viewonce.wait"), true, now, now + 86_400_000, mediaB64 = Bytes.b64(bytes))
        messages.add(message)
        persist()
        transmit("viewOnce", bytes, contact, null, message.id)
    }

    fun sendVideoNote(mp4: ByteArray, durationMs: Int, viewOnce: Boolean, contact: ContactRec) {
        val body = SocialCodec.encodeVideoNote(viewOnce, durationMs, mp4)
        val now = System.currentTimeMillis()
        val message = MessageRec(
            UUID.randomUUID().toString(), contact.id, if (viewOnce) "viewOnceVideo" else "videoNote",
            if (viewOnce) t("viewonce.wait") else "Video not", true, now, now + 86_400_000, mediaB64 = Bytes.b64(mp4),
        )
        messages.add(message)
        persist()
        transmit("videoNote", body, contact, null, message.id)
    }

    fun sendFeed(card: FeedVideoCard, contact: ContactRec) {
        val body = SocialCodec.encodeFeed(card)
        val now = System.currentTimeMillis()
        val message = MessageRec(UUID.randomUUID().toString(), contact.id, "feedVideo", card.title, true, now, now + 86_400_000, payloadJSON = body.decodeToString())
        messages.add(message)
        persist()
        transmit("feedVideo", body, contact, null, message.id)
    }

    fun react(message: MessageRec, emoji: String) {
        val idx = messages.indexOfFirst { it.id == message.id }
        if (idx >= 0) messages[idx] = messages[idx].copy(reaction = emoji)
        val contact = contacts.firstOrNull { it.id == message.contactID } ?: return
        val body = """{"messageID":"${message.id}","emoji":"$emoji"}""".toByteArray()
        transmit("reaction", body, contact, null, null)
        persist()
    }

    fun openViewOnce(message: MessageRec) {
        val contact = contacts.firstOrNull { it.id == message.contactID } ?: return
        transmit("viewOnceOpened", message.id.toByteArray(), contact, null, message.id)
        consume(message.id)
    }

    fun consume(id: String) {
        val idx = messages.indexOfFirst { it.id == id }
        if (idx >= 0) messages[idx] = messages[idx].copy(viewOnceOpened = true, mediaB64 = null, text = t("viewonce.gone"))
        persist()
    }

    fun clearChat(contact: ContactRec) {
        messages.removeAll { it.contactID == contact.id }
        persist()
    }

    fun deleteContact(contact: ContactRec) {
        messages.removeAll { it.contactID == contact.id }
        calls.removeAll { it.contactID == contact.id }
        contacts.removeAll { it.id == contact.id }
        sessions.remove(contact.id)
        persist()
    }

    fun setArchived(contact: ContactRec, archived: Boolean) {
        val idx = contacts.indexOfFirst { it.id == contact.id }
        if (idx >= 0) contacts[idx] = contacts[idx].copy(archived = archived)
        persist()
    }

    fun setBlocked(contact: ContactRec, blocked: Boolean) {
        val idx = contacts.indexOfFirst { it.id == contact.id }
        if (idx >= 0) contacts[idx] = contacts[idx].copy(blocked = blocked)
        persist()
    }

    fun startCall(contact: ContactRec) {
        val record = CallRec(UUID.randomUUID().toString(), contact.id, contact.shownName, true, false, System.currentTimeMillis())
        activeCall = record
        callPhase = "ringing"
        callRoom = CallFrame.roomToken()
        callKey = CallFrame.freshCallKey()
        pollWaitMs = 200
        transmit(
            "callSignal",
            JSONObject()
                .put("type", "ring")
                .put("callId", record.id)
                .put("room", callRoom)
                .put("callKey", android.util.Base64.encodeToString(callKey, android.util.Base64.NO_WRAP))
                .toString()
                .toByteArray(),
            contact, null, null,
        )
        playCallTone(true)
        ringJob?.cancel()
        ringJob = scope.launch {
            delay(30_000)
            if (callPhase == "ringing" && activeCall?.id == record.id) {
                toast = "Yanıt yok"
                hangup(localOnly = true, missed = true)
            }
        }
    }

    fun answerCall() {
        val call = incomingCall ?: return
        incomingCall = null
        activeCall = call.copy(missed = false)
        callPhase = "active"
        val contact = contacts.firstOrNull { it.id == call.contactID } ?: return
        transmit(
            "callSignal",
            JSONObject()
                .put("type", "answer")
                .put("callId", call.id)
                .put("room", callRoom)
                .put("callKey", android.util.Base64.encodeToString(callKey, android.util.Base64.NO_WRAP))
                .toString()
                .toByteArray(),
            contact, null, null,
        )
        startCallAudio(contact)
    }

    fun declineCall() {
        val call = incomingCall ?: return
        val contact = contacts.firstOrNull { it.id == call.contactID }
        if (contact != null) {
            transmit("callSignal", JSONObject().put("type", "decline").put("callId", call.id).toString().toByteArray(), contact, null, null)
        }
        if (callRoom.isNotBlank() && callKey.size == 32) {
            callRelay.connect("https://kode-relay.apps.grok.bot", callRoom, callKey)
            callRelay.sendControl("decline")
            callRelay.disconnect()
        }
        calls.add(0, call.copy(missed = true))
        incomingCall = null
        callPhase = ""
        persist()
    }

    fun hangup() = hangup(localOnly = false, missed = callPhase != "active")

    fun updateCallMuted(muted: Boolean) {
        callMuted = muted
        callEngine.muted = muted
        webrtc.muted = muted
    }

    fun updateCallSpeaker(speaker: Boolean) {
        callSpeaker = speaker
        if (speaker) callBluetooth = false
        callEngine.applyRoute(callSpeaker, callBluetooth)
        webrtc.applyRoute(callSpeaker, callBluetooth)
    }

    fun updateCallBluetooth(bluetooth: Boolean) {
        callBluetooth = bluetooth
        if (bluetooth) callSpeaker = false
        callEngine.applyRoute(callSpeaker, callBluetooth)
        webrtc.applyRoute(callSpeaker, callBluetooth)
    }

    fun toggleCallCamera(granted: Boolean) {
        if (callCameraOn) {
            stopCallCamera()
            return
        }
        if (!granted) {
            toast = "Kamera izni gerekli"
            return
        }
        if (fallbackMachine.usesRelayMedia) {
            callCamera.onJPEG = { jpeg -> callRelay.sendVideo(jpeg) }
            callCamera.start()
        } else {
            webrtc.setCameraEnabled(true)
            sendWebRTCSignal(type = "camera", cameraOn = true)
        }
        callCameraOn = true
    }

    private fun stopCallCamera(notifyRemote: Boolean = true) {
        val wasOn = callCameraOn
        callCamera.stop()
        webrtc.setCameraEnabled(false)
        callCameraOn = false
        localVideoTrack = null
        if (wasOn && notifyRemote) {
            if (fallbackMachine.usesRelayMedia) callRelay.sendControl("video_off")
            else sendWebRTCSignal(type = "camera", cameraOn = false)
        }
    }

    private fun hangup(localOnly: Boolean, missed: Boolean) {
        ringJob?.cancel()
        ringJob = null
        val call = activeCall ?: incomingCall
        val contact = contacts.firstOrNull { it.id == call?.contactID }
        if (!localOnly && call != null && contact != null) {
            transmit("callSignal", JSONObject().put("type", "hangup").put("callId", call.id).toString().toByteArray(), contact, null, null)
            sendWebRTCSignal(type = "hangup")
            runCatching { callRelay.sendControl("hangup") }
        }
        stopCallAudio()
        if (call != null) {
            calls.add(0, call.copy(duration = System.currentTimeMillis() - call.startedAt, missed = missed || call.missed))
        }
        activeCall = null
        incomingCall = null
        callPhase = ""
        pollWaitMs = 5000
        playCallTone(false)
        persist()
    }

    private fun playCallTone(loop: Boolean) {
        runCatching {
            android.media.ToneGenerator(android.media.AudioManager.STREAM_VOICE_CALL, 70)
                .startTone(android.media.ToneGenerator.TONE_CDMA_ALERT_CALL_GUARD, if (loop) 1200 else 280)
        }
    }

    fun destroyAccount() {
        scope.launch {
            val peers = contacts.filter { !it.blocked }
            for (contact in peers) {
                transmitAndWait("accountDestroyed", "destroyed".toByteArray(), contact)
            }
            relay.purge(ownInbox())
            silentWipe()
        }
    }

    fun joinMeet(raw: String) {
        scope.launch {
            val code = MeetCode.normalize(raw)
            if (!MeetCode.isWellFormed(code)) {
                toast = "Parola geçersiz"
                return@launch
            }
            val blob = relay.claimHandshake(MeetCode.slotToken(code), handshakeBlob())
            if (blob == null) {
                toast = "Buluşma bulunamadı"
                return@launch
            }
            saveHandshake(Handshake.open(blob))
            toast = "Kişi eklendi"
        }
    }

    fun loadFeeds(category: String) {
        scope.launch {
            val query = mutableMapOf("category" to category)
            val region = settings.feedRegion.ifBlank { java.util.Locale.getDefault().country.ifBlank { "GLOBAL" } }
            query["region"] = if (region.equals("GLOBAL", true) || region.equals("Global", true)) "GLOBAL" else region.uppercase()
            if (settings.feedChannels.isNotEmpty()) query["channels"] = settings.feedChannels.joinToString(",")
            val json = relay.get("/v1/feeds", query) ?: return@launch
            val items = json.optJSONArray("items") ?: return@launch
            feeds = buildList {
                for (i in 0 until items.length()) {
                    val item = items.getJSONObject(i)
                    add(
                        FeedVideoCard(
                            videoId = item.optString("id"),
                            source = item.optString("source", "youtube"),
                            title = item.optString("title"),
                            author = item.optString("author"),
                            embedUrl = item.optString("embedUrl"),
                            videoUrl = item.optString("directStreamUrl").ifBlank { item.optString("videoUrl") },
                            thumbnailUrl = item.optString("thumbnailUrl"),
                            playerUrl = item.optString("playerUrl"),
                        ),
                    )
                }
            }
        }
    }

    fun addFeedSource(input: String) {
        scope.launch {
            val json = relay.get("/v1/feeds/resolve", mapOf("input" to input))
            val channel = json?.optString("channelId").orEmpty()
            if (channel.isBlank()) {
                toast = "Kanal çözülemedi"
                return@launch
            }
            if (channel !in settings.feedChannels) {
                settings = settings.copy(feedChannels = settings.feedChannels + channel)
                persist()
            }
            loadFeeds("all")
        }
    }

    fun onLocalNowPlaying(track: NowPlayingTrack?) {
        nowPlaying = track
        broadcastProfile()
    }

    fun shareManualTrack(title: String, artist: String, url: String) {
        nowPlaying = NowPlayingTrack(title, artist, "manual", url)
        broadcastProfile()
    }

    fun refreshLastFm() {
        scope.launch {
            val user = settings.lastFmUser.trim()
            if (user.isBlank()) return@launch
            val json = relay.get("/v1/now-playing/lastfm", mapOf("user" to user)) ?: return@launch
            val title = json.optString("title")
            if (title.isBlank()) {
                if (nowPlaying?.source == "lastfm") {
                    nowPlaying = null
                    broadcastProfile()
                }
                return@launch
            }
            nowPlaying = NowPlayingTrack(title, json.optString("artist"), "lastfm", json.optString("url"))
            broadcastProfile()
        }
    }

    fun shareLink(url: String) {
        scope.launch {
            val json = relay.get("/v1/now-playing/oembed", mapOf("url" to url)) ?: return@launch
            val title = json.optString("title")
            if (title.isBlank()) return@launch
            nowPlaying = NowPlayingTrack(title, json.optString("artist"), json.optString("source", "link"), url)
            broadcastProfile()
        }
    }

    private fun startLoops() {
        pollJob?.cancel()
        pollJob = scope.launch(Dispatchers.IO) {
            while (isActive) {
                val ok = relay.health()
                connected = ok
                if (ok) {
                    val envelopes = runCatching { relay.poll(ownInbox(), pollWaitMs) }.getOrDefault(emptyList())
                    for (env in envelopes) {
                        ingestBlob(env.blob)
                        relay.ack(ownInbox(), env.id)
                    }
                    flushOutbox()
                    purgeExpired()
                    if (settings.nowPlayingSource == "lastfm") refreshLastFm()
                } else {
                    delay(800)
                }
            }
        }
    }

    private fun startMeet() {
        meetJob?.cancel()
        meetCode = MeetCode.generate()
        meetJob = scope.launch(Dispatchers.IO) {
            val slot = MeetCode.slotToken(meetCode)
            relay.createHandshake(slot, handshakeBlob())
            val deadline = System.currentTimeMillis() + MeetCode.ttlMs
            while (isActive && System.currentTimeMillis() < deadline) {
                val guest = relay.pollHandshake(slot)
                if (guest != null) {
                    launch(Dispatchers.Main) { saveHandshake(Handshake.open(guest)) }
                    break
                }
                delay(1200)
            }
            if (settings.onboarded) startMeet()
        }
    }

    private fun handshakeBlob(): ByteArray {
        val shared = outgoingProfile()
        val card = HandshakeCard(
            kodeID = identity.kodeID,
            displayName = shared.displayName.ifBlank { identity.kodeID },
            avatarStyle = shared.avatarStyle ?: "anonim",
            agreementPub = Bytes.b64(identity.publicIdentity.agreement),
            signingPub = Bytes.b64(identity.publicIdentity.signing),
            inboxToken = ownInbox(),
            bio = shared.bio,
            presence = shared.presence,
            photoJPEG = shared.photoJPEG,
            avatarHidden = shared.avatarHidden,
            aboutHidden = shared.aboutHidden,
        )
        return Handshake.seal(card)
    }

    private fun outgoingProfile() = ProfilePrivacy.outgoing(
        displayName = settings.displayName,
        bio = settings.bio.ifBlank { "Güvenlik için KODE" },
        presence = settings.presence,
        avatarStyle = "anonim",
        photoJPEG = null,
        shareAvatar = settings.shareAvatar,
        shareAbout = settings.shareAbout,
        nowPlaying = nowPlaying,
        hideNowPlaying = settings.hideNowPlaying,
    )

    private fun broadcastProfile() {
        if (!settings.onboarded) return
        val body = SocialCodec.encodeProfile(outgoingProfile())
        contacts.filter { !it.blocked }.forEach { transmit("profile", body, it, null, null) }
    }

    private fun saveHandshake(card: HandshakeCard) {
        val existing = contacts.indexOfFirst { it.id == card.kodeID }
        val contact = ContactRec(
            id = card.kodeID,
            displayName = card.displayName,
            agreementPub = card.agreementPub,
            signingPub = card.signingPub,
            inboxToken = card.inboxToken,
            bio = card.bio ?: "",
            presence = card.presence ?: "available",
            aboutHidden = card.aboutHidden,
            avatarHidden = card.avatarHidden,
        )
        if (existing >= 0) contacts[existing] = contact else contacts.add(contact)
        sessionFor(contact)
        persist()
        broadcastProfile()
    }

    private fun sessionFor(contact: ContactRec): RatchetState {
        sessions[contact.id]?.let { return it }
        val secret = sharedSecret(identity.agreementPrivate, Bytes.unb64(contact.agreementPub))
        val initiator = isInitiator(identity.kodeID, contact.id)
        val root = pairwiseRoot(secret, if (initiator) identity.kodeID else contact.id, if (initiator) contact.id else identity.kodeID)
        val state = SymmetricRatchet.initialize(root, initiator)
        sessions[contact.id] = state
        return state
    }

    private fun transmit(kind: String, body: ByteArray, contact: ContactRec, replyTo: String?, messageID: String?) {
        val state = sessionFor(contact)
        val payload = SealedSender.payload(kind, identity, body, replyTo, messageID = messageID)
        val packet = SealedSender.seal(payload, state, contact.inboxToken.ifBlank { inboxTokenHex(Bytes.unb64(contact.agreementPub)) })
        outbox.add(OutboxItem(messageID, packet.mailboxHex, packet.envelopeID, packet.blob))
        persist()
        scope.launch(Dispatchers.IO) { flushOutbox() }
    }

    private suspend fun transmitAndWait(kind: String, body: ByteArray, contact: ContactRec) {
        val state = sessionFor(contact)
        val payload = SealedSender.payload(kind, identity, body)
        val packet = SealedSender.seal(payload, state, contact.inboxToken)
        relay.send(packet.mailboxHex, packet.envelopeID, packet.blob)
    }

    private suspend fun flushOutbox() {
        val pending = outbox.toList()
        outbox.clear()
        for (item in pending) {
            item.attempts += 1
            val ok = relay.send(item.mailbox, item.envelopeID, item.blob)
            if (ok) {
                mark(item.messageID, "sent")
            } else if (OutboxRetry.shouldRetry(item.attempts)) {
                outbox.add(item)
                delay(OutboxRetry.delayMilliseconds(item.attempts))
            } else {
                mark(item.messageID, "failed")
            }
        }
    }

    private fun ingestBlob(blob: ByteArray): Boolean {
        for (contact in contacts.filter { !it.blocked }) {
            val state = sessions[contact.id] ?: continue
            val opened = runCatching { SealedSender.open(blob, state) }.getOrNull() ?: continue
            scope.launch { ingest(opened, contact) }
            if (opened.kind != "callSignal" && opened.kind != "typing" && opened.kind != "dummy") persist()
            return true
        }
        return false
    }

    private fun ingest(payload: app.kode.crypto.InnerPayload, contact: ContactRec) {
        when (payload.kind) {
            "dummy", "typing" -> return
            "receipt" -> {
                val id = payload.bodyBytes().decodeToString()
                mark(id, "delivered")
                return
            }
            "reaction" -> {
                val obj = JSONObject(payload.bodyBytes().decodeToString())
                val id = obj.optString("messageID")
                val idx = messages.indexOfFirst { it.id == id }
                if (idx >= 0) messages[idx] = messages[idx].copy(reaction = obj.optString("emoji"))
                persist()
                return
            }
            "viewOnceOpened" -> {
                val id = payload.bodyBytes().decodeToString()
                val idx = messages.indexOfFirst { it.id == id && it.outgoing }
                if (idx >= 0) messages[idx] = messages[idx].copy(viewOnceOpened = true, text = t("viewonce.gone"), mediaB64 = null)
                persist()
                return
            }
            "profile" -> {
                val shared = SocialCodec.decodeProfile(payload.bodyBytes())
                val idx = contacts.indexOfFirst { it.id == contact.id }
                if (idx >= 0) {
                    contacts[idx] = contacts[idx].copy(
                        displayName = shared.displayName.ifBlank { contacts[idx].displayName },
                        bio = if (shared.aboutHidden) "" else shared.bio ?: contacts[idx].bio,
                        presence = if (shared.aboutHidden) contacts[idx].presence else shared.presence ?: contacts[idx].presence,
                        aboutHidden = shared.aboutHidden,
                        avatarHidden = shared.avatarHidden,
                        nowPlaying = if (shared.aboutHidden) null else shared.nowPlaying,
                    )
                }
                persist()
                return
            }
            "accountDestroyed" -> {
                deleteContact(contact)
                toast = "Karşı taraf hesabını imha etti"
                return
            }
            "callSignal" -> {
                handleCall(payload.bodyBytes(), contact)
                return
            }
        }
        val now = System.currentTimeMillis()
        val id = payload.messageID ?: UUID.randomUUID().toString()
        val kind: String
        val text: String
        var media: String? = null
        var payloadJSON: String? = null
        when (payload.kind) {
            "voice" -> { kind = "voice"; text = t("chat.voice"); media = payload.body }
            "nudge" -> { kind = "nudge"; text = t("chat.nudge"); triggerNudge() }
            "viewOnce" -> { kind = "viewOnce"; text = "Tek kullanımlık fotoğraf"; media = payload.body }
            "videoNote" -> {
                val decoded = SocialCodec.decodeVideoNote(payload.bodyBytes())
                kind = if (decoded?.first == true) "viewOnceVideo" else "videoNote"
                text = if (decoded?.first == true) "Tek izlenmelik video" else "Video not"
                media = decoded?.third?.let { Bytes.b64(it) }
            }
            "feedVideo" -> {
                val card = SocialCodec.decodeFeed(payload.bodyBytes())
                kind = "feedVideo"; text = card.title; payloadJSON = payload.bodyBytes().decodeToString()
            }
            "screenshotAlert" -> { kind = "system"; text = "Ekran görüntüsü alındı" }
            else -> { kind = "text"; text = payload.bodyBytes().decodeToString() }
        }
        messages.add(MessageRec(id, contact.id, kind, text, false, now, now + 86_400_000, "delivered", payload.replyTo, payload.reaction, payloadJSON, media))
        transmit("receipt", id.toByteArray(), contact, null, null)
        persist()
        if (kind == "text") triggerEmoji(text)
        if (activeChat != contact.id) incomingBanner = contact.id to contact.shownName
    }

    private fun handleCall(body: ByteArray, contact: ContactRec) {
        val json = JSONObject(body.decodeToString())
        when (json.optString("type")) {
            "ring" -> {
                val callID = json.optString("callId")
                callRoom = json.optString("room").ifBlank { CallFrame.roomID(callID) }
                json.optString("callKey").takeIf { it.isNotBlank() }?.let { encoded ->
                    runCatching { android.util.Base64.decode(encoded, android.util.Base64.DEFAULT) }.getOrNull()
                        ?.takeIf { it.size == 32 }
                        ?.let { callKey = it }
                }
                incomingCall = CallRec(callID, contact.id, contact.shownName, false, true, System.currentTimeMillis())
                callPhase = "incoming"
                pollWaitMs = 200
                playCallTone(true)
            }
            "answer" -> {
                json.optString("room").takeIf { it.isNotBlank() }?.let { callRoom = it }
                json.optString("callKey").takeIf { it.isNotBlank() }?.let { encoded ->
                    runCatching { android.util.Base64.decode(encoded, android.util.Base64.DEFAULT) }.getOrNull()
                        ?.takeIf { it.size == 32 }
                        ?.let { callKey = it }
                }
                callPhase = "active"
                startCallAudio(contact)
            }
            "decline" -> {
                ringJob?.cancel()
                stopCallAudio()
                activeCall?.let { calls.add(0, it.copy(missed = true, duration = System.currentTimeMillis() - it.startedAt)) }
                incomingCall = null
                activeCall = null
                callPhase = ""
                toast = "Arama reddedildi"
                persist()
            }
            "hangup" -> hangup(localOnly = true, missed = callPhase != "active")
        }
    }

    private fun startCallAudio(contact: ContactRec) {
        ringJob?.cancel()
        if (callKey.size != 32) {
            val shared = sharedSecret(identity.agreementPrivate, Bytes.unb64(contact.agreementPub))
            callKey = CallFrame.deriveKey(shared, callRoom)
        }
        callSecret = callKey
        callMuted = false
        callSpeaker = false
        callBluetooth = false
        callEngine.muted = false
        pollWaitMs = 200
        if (callRoom.isBlank()) callRoom = CallFrame.roomID(activeCall?.id ?: incomingCall?.id ?: CallFrame.roomToken())
        callRelay.onFrame = { pcm -> scope.launch { callEngine.play(pcm) } }
        callRelay.onVideo = { jpeg -> scope.launch { remoteCallJPEG = jpeg } }
        callRelay.onControl = { kind ->
            scope.launch {
                if (kind == "decline" || kind == "hangup") hangup(localOnly = true, missed = kind == "decline")
                if (kind == "video_off") remoteCallJPEG = null
            }
        }
        callRelay.onSignal = { blob -> scope.launch { handleCallSignalBlob(blob, contact) } }
        callRelay.connect("https://kode-relay.apps.grok.bot", callRoom, callKey)
        startWebRTC(contact)
    }

    private fun startWebRTC(contact: ContactRec) {
        fallbackJob?.cancel()
        fallbackMachine = CallFallbackMachine()
        fallbackMachine.start(System.currentTimeMillis())
        callPathStatus = fallbackMachine.statusTR
        relayMediaStarted = false
        signalSeq = 0
        webrtc.muted = callMuted
        webrtc.onLocalSDP = { sdp ->
            scope.launch {
                val resolved = if (sdp.type == SessionDescription.Type.OFFER) {
                    if (signalSeq == 0) "offer" else "renegotiate"
                } else if (fallbackMachine.phase == CallTransportPhase.p2p || callCameraOn) {
                    "renegotiate-answer"
                } else {
                    "answer"
                }
                sendWebRTCSignal(
                    type = resolved,
                    sdp = sdp.description,
                    sdpType = if (sdp.type == SessionDescription.Type.OFFER) "offer" else "answer",
                    fingerprint = CallSignaling.extractFingerprint(sdp.description),
                )
            }
        }
        webrtc.onIceCandidate = { candidate ->
            scope.launch {
                sendWebRTCSignal(
                    type = "ice",
                    candidate = candidate.sdp,
                    sdpMid = candidate.sdpMid,
                    sdpMLineIndex = candidate.sdpMLineIndex,
                    fingerprint = webrtc.localFingerprint.ifBlank { null },
                )
            }
        }
        webrtc.onConnected = {
            scope.launch {
                if (fallbackMachine.phase == CallTransportPhase.connecting || fallbackMachine.phase == CallTransportPhase.p2p) {
                    fallbackMachine.iceConnected()
                    callPathStatus = fallbackMachine.statusTR
                    fallbackJob?.cancel()
                }
            }
        }
        webrtc.onFailed = { scope.launch { enterRelayFallback(true) } }
        webrtc.onRemoteVideo = { track ->
            scope.launch {
                remoteVideoTrack = track
                remoteWebRTCVideo = track != null
            }
        }
        webrtc.onLocalVideo = { track ->
            scope.launch { localVideoTrack = track }
        }
        runCatching { webrtc.start(polite = activeCall?.outgoing != true) }
            .onFailure { enterRelayFallback(true); return }
        webrtc.applyRoute(callSpeaker, callBluetooth)
        if (activeCall?.outgoing == true) webrtc.createOffer()
        fallbackJob = scope.launch {
            delay(CallSignaling.iceTimeoutMs.toLong())
            if (fallbackMachine.tick(System.currentTimeMillis())) enterRelayFallback(true)
        }
    }

    private fun handleCallSignalBlob(blob: ByteArray, contact: ContactRec) {
        val message = CallSignaling.open(blob, callKey) ?: return
        val signing = runCatching { Bytes.unb64(contact.signingPub) }.getOrNull() ?: return
        if (!CallSignaling.verify(message, signing)) return
        if (message.callId != (activeCall?.id ?: incomingCall?.id)) return
        when (message.type) {
            "offer", "renegotiate" -> {
                val sdp = message.sdp ?: return
                val fingerprint = message.fingerprint ?: return
                webrtc.applyRemote(SessionDescription(SessionDescription.Type.OFFER, sdp), fingerprint)
            }
            "answer", "renegotiate-answer" -> {
                val sdp = message.sdp ?: return
                val fingerprint = message.fingerprint ?: return
                webrtc.applyRemote(SessionDescription(SessionDescription.Type.ANSWER, sdp), fingerprint)
            }
            "ice" -> {
                val candidate = message.candidate ?: return
                webrtc.addIce(IceCandidate(message.sdpMid, message.sdpMLineIndex ?: 0, candidate))
            }
            "camera" -> if (message.cameraOn != true) {
                remoteWebRTCVideo = false
                remoteVideoTrack = null
            }
            "fallback" -> enterRelayFallback(false)
            "hangup" -> hangup(localOnly = true, missed = callPhase != "active")
        }
    }

    private fun sendWebRTCSignal(
        type: String,
        sdp: String? = null,
        sdpType: String? = null,
        candidate: String? = null,
        sdpMid: String? = null,
        sdpMLineIndex: Int? = null,
        fingerprint: String? = null,
        cameraOn: Boolean? = null,
    ) {
        val callID = activeCall?.id ?: incomingCall?.id ?: return
        if (callKey.size != 32) return
        signalSeq += 1
        val message = CallSignalMessage(
            callId = callID,
            type = type,
            sdp = sdp,
            sdpType = sdpType,
            candidate = candidate,
            sdpMid = sdpMid,
            sdpMLineIndex = sdpMLineIndex,
            fingerprint = fingerprint ?: webrtc.localFingerprint.ifBlank { null },
            cameraOn = cameraOn,
            seq = signalSeq,
        )
        val signed = CallSignaling.sign(message, identity.signingPrivate)
        callRelay.sendSignal(CallSignaling.seal(signed, callKey, signalSeq))
    }

    private fun enterRelayFallback(notifyPeer: Boolean) {
        if (fallbackMachine.phase != CallTransportPhase.connecting && fallbackMachine.phase != CallTransportPhase.p2p) return
        fallbackMachine.iceFailed()
        callPathStatus = fallbackMachine.statusTR
        fallbackJob?.cancel()
        if (notifyPeer) sendWebRTCSignal(type = "fallback")
        webrtc.stop()
        remoteVideoTrack = null
        localVideoTrack = null
        remoteWebRTCVideo = false
        startRelayMedia()
    }

    private fun startRelayMedia() {
        if (relayMediaStarted) return
        relayMediaStarted = true
        callEngine.onCaptured = { pcm -> callRelay.send(pcm) }
        runCatching { callEngine.start() }
        callEngine.applyRoute(callSpeaker, callBluetooth)
        if (callCameraOn) {
            callCamera.onJPEG = { jpeg -> callRelay.sendVideo(jpeg) }
            callCamera.start()
        }
    }

    private fun stopCallAudio() {
        fallbackJob?.cancel()
        fallbackJob = null
        fallbackMachine.hangup()
        callPathStatus = ""
        webrtc.stop()
        remoteVideoTrack = null
        localVideoTrack = null
        remoteWebRTCVideo = false
        relayMediaStarted = false
        callRelay.disconnect()
        callEngine.stop()
        stopCallCamera(notifyRemote = false)
        remoteCallJPEG = null
        callSecret = ByteArray(0)
        callKey = ByteArray(0)
        callRoom = ""
        callMuted = false
    }

    private fun triggerNudge() {
        nudgeShake = true
        nudgeEventID += 1
        val vibrator = if (android.os.Build.VERSION.SDK_INT >= 31) {
            app.getSystemService(android.os.VibratorManager::class.java)?.defaultVibrator
        } else {
            app.getSystemService(android.os.Vibrator::class.java)
        }
        vibrator?.vibrate(
            android.os.VibrationEffect.createWaveform(
                longArrayOf(0, 180, 60, 220, 60, 220, 60, 220, 60, 180, 60, 160),
                intArrayOf(0, 255, 0, 255, 0, 255, 0, 255, 0, 220, 0, 200),
                -1,
            ),
        )
        runCatching {
            android.media.ToneGenerator(android.media.AudioManager.STREAM_NOTIFICATION, 90)
                .startTone(android.media.ToneGenerator.TONE_CDMA_ALERT_CALL_GUARD, 280)
        }
        scope.launch {
            delay(1400)
            nudgeShake = false
        }
    }

    fun triggerEmoji(text: String) {
        val effect = when {
            text.contains("💦") || text.contains("💧") -> "splash"
            text.contains("💋") || text.contains("😘") -> "kiss"
            text.contains("😡") || text.contains("🤬") -> "shatter"
            text.contains("❄️") || text.contains("⛄") -> "winter"
            text.contains("🎄") || text.contains("🎅") -> "christmas"
            text.contains("🌧️") || text.contains("☔") -> "rain"
            else -> return
        }
        emojiEffect = effect
        emojiEventID += 1
        playEffect(effect)
    }

    private fun playEffect(effect: String) {
        val res = when (effect) {
            "splash" -> R.raw.fx_splash
            "kiss" -> R.raw.fx_kiss
            "shatter" -> R.raw.fx_shatter
            "winter" -> R.raw.fx_winter
            "christmas" -> R.raw.fx_christmas
            else -> R.raw.fx_rain
        }
        runCatching {
            android.media.MediaPlayer.create(app, res)?.apply {
                setOnCompletionListener { it.release() }
                start()
            }
        }
    }

    fun openBanner() {
        val banner = incomingBanner ?: return
        incomingBanner = null
        selectedTab = 2
        activeChat = banner.first
    }

    private fun mark(id: String?, status: String) {
        if (id == null) return
        val idx = messages.indexOfFirst { it.id == id }
        if (idx >= 0) messages[idx] = messages[idx].copy(status = status)
    }

    private fun purgeExpired() {
        val now = System.currentTimeMillis()
        messages.removeAll { it.expiresAt <= now }
    }

    private fun restore() {
        val storedPriv = prefs.getString("agreement", null)
        val storedSign = prefs.getString("signing", null)
        identity = if (storedPriv != null && storedSign != null) {
            LocalIdentity.fromPrivate(Bytes.unb64(storedPriv), Bytes.unb64(storedSign))
        } else {
            LocalIdentity.generate().also {
                prefs.edit().putString("agreement", Bytes.b64(it.agreementPrivate)).putString("signing", Bytes.b64(it.signingPrivate)).apply()
            }
        }
        if (!vaultFile.exists()) return
        val snap = runCatching { json.decodeFromString<VaultSnap>(vaultFile.readText()) }.getOrNull() ?: return
        contacts.clear(); contacts.addAll(snap.contacts)
        messages.clear(); messages.addAll(snap.messages)
        calls.clear(); calls.addAll(snap.calls)
        settings = snap.settings
        sessions.clear()
        snap.sessions.forEach { (id, session) ->
            sessions[id] = RatchetState(
                Bytes.unb64(session.rootKey), Bytes.unb64(session.sendChain), Bytes.unb64(session.recvChain),
                session.sendCount, session.recvCount, session.previousSendCount,
            )
        }
    }

    private fun persist() {
        val snap = VaultSnap(
            agreementPriv = Bytes.b64(identity.agreementPrivate),
            signingPriv = Bytes.b64(identity.signingPrivate),
            contacts = contacts.toList(),
            messages = messages.toList(),
            calls = calls.toList(),
            settings = settings,
            sessions = sessions.mapValues { (_, state) ->
                SessionSnap(Bytes.b64(state.rootKey), Bytes.b64(state.sendChain), Bytes.b64(state.recvChain), state.sendCount, state.recvCount, state.previousSendCount)
            },
        )
        persistJob?.cancel()
        persistJob = scope.launch(Dispatchers.IO) {
            delay(280)
            vaultFile.writeText(json.encodeToString(snap))
        }
    }

    private fun silentWipe() {
        contacts.clear(); messages.clear(); calls.clear(); sessions.clear(); outbox.clear()
        vaultFile.delete()
        identity = LocalIdentity.generate()
        prefs.edit().clear()
            .putString("agreement", Bytes.b64(identity.agreementPrivate))
            .putString("signing", Bytes.b64(identity.signingPrivate))
            .apply()
        settings = SettingsRec(language = settings.language, theme = settings.theme, accent = settings.accent)
        persist()
        startLoops()
    }
}

class KodeApp : Application() {
    lateinit var model: KodeModel
        private set
    override fun onCreate() {
        super.onCreate()
        model = KodeModel(this)
    }
}
