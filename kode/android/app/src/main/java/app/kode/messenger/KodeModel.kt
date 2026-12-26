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
import app.kode.crypto.callAudioKey
import app.kode.crypto.inboxTokenHex
import app.kode.crypto.isInitiator
import app.kode.crypto.pairwiseRoot
import app.kode.crypto.sharedSecret
import app.kode.messenger.media.CallEngine
import app.kode.messenger.media.NowPlayingBridge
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
    var nowPlayingSource: String = "device",
    var feedChannels: List<String> = emptyList(),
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

    private val sessions = mutableMapOf<String, RatchetState>()
    private val outbox = mutableListOf<OutboxItem>()
    private var pollJob: Job? = null
    private var meetJob: Job? = null
    private val callEngine = CallEngine()
    private var callKey: ByteArray? = null
    private var callPCM = ByteArray(0)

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

    fun sendText(text: String, contact: ContactRec, replyTo: String? = null) {
        val trimmed = MsnShortcuts.convert(text.trim())
        if (trimmed.isEmpty() || contact.blocked) return
        val now = System.currentTimeMillis()
        val message = MessageRec(UUID.randomUUID().toString(), contact.id, "text", trimmed, true, now, now + 86_400_000, replyTo = replyTo)
        messages.add(message)
        persist()
        transmit("text", trimmed.toByteArray(), contact, replyTo, message.id)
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
        pollWaitMs = 200
        transmit("callSignal", JSONObject().put("type", "ring").put("callId", record.id).toString().toByteArray(), contact, null, null)
    }

    fun answerCall() {
        val call = incomingCall ?: return
        incomingCall = null
        activeCall = call.copy(missed = false)
        callPhase = "active"
        val contact = contacts.firstOrNull { it.id == call.contactID } ?: return
        transmit("callSignal", JSONObject().put("type", "answer").put("callId", call.id).toString().toByteArray(), contact, null, null)
        startCallAudio(contact)
    }

    fun hangup() {
        val call = activeCall ?: incomingCall
        val contact = contacts.firstOrNull { it.id == call?.contactID }
        if (call != null && contact != null) {
            transmit("callSignal", JSONObject().put("type", "hangup").put("callId", call.id).toString().toByteArray(), contact, null, null)
            calls.add(0, call.copy(duration = System.currentTimeMillis() - call.startedAt, missed = callPhase != "active"))
        }
        stopCallAudio()
        activeCall = null
        incomingCall = null
        callPhase = ""
        pollWaitMs = 5000
        persist()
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
            if (title.isBlank()) return@launch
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
                    val envelopes = relay.poll(ownInbox(), pollWaitMs)
                    for (env in envelopes) {
                        if (ingestBlob(env.blob)) relay.ack(ownInbox(), env.id)
                    }
                    flushOutbox()
                    purgeExpired()
                    if (settings.nowPlayingSource == "device") NowPlayingBridge.refresh(app)
                    if (settings.nowPlayingSource == "lastfm") refreshLastFm()
                } else {
                    delay(1500)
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
                delay(OutboxRetry.delaySeconds(item.attempts) * 1000L)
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
            persist()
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
    }

    private fun handleCall(body: ByteArray, contact: ContactRec) {
        val json = JSONObject(body.decodeToString())
        when (json.optString("type")) {
            "ring" -> {
                incomingCall = CallRec(json.optString("callId"), contact.id, contact.shownName, false, true, System.currentTimeMillis())
                callPhase = "incoming"
                pollWaitMs = 200
            }
            "answer" -> {
                callPhase = "active"
                startCallAudio(contact)
            }
            "hangup" -> hangup()
            "audio" -> {
                val sealed = Bytes.unb64(json.optString("audio"))
                val key = callKey ?: callAudioKey(sharedSecret(identity.agreementPrivate, Bytes.unb64(contact.agreementPub)))
                CallEngine.open(sealed, key)?.let { callEngine.play(it) }
            }
        }
    }

    private fun startCallAudio(contact: ContactRec) {
        callKey = callAudioKey(sharedSecret(identity.agreementPrivate, Bytes.unb64(contact.agreementPub)))
        callPCM = ByteArray(0)
        pollWaitMs = 200
        callEngine.onCaptured = { pcm ->
            callPCM += pcm
            if (callPCM.size >= 6400) flushCall(contact)
        }
        runCatching { callEngine.start() }
        scope.launch {
            while (activeCall != null) {
                delay(200)
                flushCall(contact)
            }
        }
    }

    private fun flushCall(contact: ContactRec) {
        val key = callKey ?: return
        if (callPCM.isEmpty()) return
        val sealed = CallEngine.seal(callPCM, key)
        callPCM = ByteArray(0)
        val callID = activeCall?.id ?: return
        val body = JSONObject().put("type", "audio").put("callId", callID).put("audio", Bytes.b64(sealed)).toString().toByteArray()
        transmit("callSignal", body, contact, null, null)
    }

    private fun stopCallAudio() {
        callEngine.stop()
        callKey = null
        callPCM = ByteArray(0)
    }

    private fun triggerNudge() {
        nudgeShake = true
        nudgeEventID += 1
        val vibrator = if (android.os.Build.VERSION.SDK_INT >= 31) {
            app.getSystemService(android.os.VibratorManager::class.java)?.defaultVibrator
        } else {
            app.getSystemService(android.os.Vibrator::class.java)
        }
        vibrator?.vibrate(android.os.VibrationEffect.createWaveform(longArrayOf(0, 120, 80, 160, 80, 120), -1))
        runCatching {
            android.media.ToneGenerator(android.media.AudioManager.STREAM_NOTIFICATION, 90)
                .startTone(android.media.ToneGenerator.TONE_CDMA_ALERT_CALL_GUARD, 280)
        }
        scope.launch {
            delay(550)
            nudgeShake = false
        }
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
        vaultFile.writeText(json.encodeToString(snap))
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
