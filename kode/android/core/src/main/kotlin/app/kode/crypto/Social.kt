package app.kode.crypto

import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json

private val socialJson = Json {
    ignoreUnknownKeys = true
    encodeDefaults = true
    explicitNulls = false
}

/** Swift JSONEncoder default Date strategy: seconds since 2001-01-01. */
object SwiftDate {
    const val referenceUnix = 978_307_200.0
    fun encode(epochMs: Long): Double = epochMs / 1000.0 - referenceUnix
    fun decode(value: Double): Long = ((value + referenceUnix) * 1000.0).toLong()
}

@Serializable
data class NowPlayingTrack(
    val title: String,
    val artist: String = "",
    val source: String = "",
    val url: String = "",
    val updatedAt: Double = SwiftDate.encode(System.currentTimeMillis()),
) {
    val epochMs: Long get() = SwiftDate.decode(updatedAt)
    val isFresh: Boolean get() = System.currentTimeMillis() - epochMs <= 10 * 60 * 1000
    val line: String get() = if (artist.isBlank()) "🎵 $title" else "🎵 $artist – $title"
}

@Serializable
data class FeedVideoCard(
    val videoId: String,
    val source: String,
    val title: String,
    val author: String,
    val embedUrl: String,
    val videoUrl: String,
    val thumbnailUrl: String,
    val playerUrl: String = "",
)

@Serializable
data class SharedProfile(
    val displayName: String,
    val bio: String? = null,
    val presence: String? = null,
    val avatarStyle: String? = null,
    val photoJPEG: String? = null,
    val avatarHidden: Boolean = false,
    val aboutHidden: Boolean = false,
    val nowPlaying: NowPlayingTrack? = null,
)

@Serializable
data class HandshakeCard(
    val kodeID: String,
    val displayName: String,
    val avatarStyle: String = "anonim",
    val agreementPub: String,
    val signingPub: String,
    val inboxToken: String,
    val bio: String? = null,
    val presence: String? = null,
    val photoJPEG: String? = null,
    val avatarHidden: Boolean = false,
    val aboutHidden: Boolean = false,
) {
    fun agreementBytes(): ByteArray = Bytes.unb64(agreementPub)
    fun signingBytes(): ByteArray = Bytes.unb64(signingPub)
    fun photoBytes(): ByteArray? = photoJPEG?.let { Bytes.unb64(it) }

    fun sharedProfile(): SharedProfile = SharedProfile(
        displayName = displayName,
        bio = bio,
        presence = presence,
        avatarStyle = if (avatarHidden) null else avatarStyle,
        photoJPEG = if (avatarHidden) null else photoJPEG,
        avatarHidden = avatarHidden,
        aboutHidden = aboutHidden,
    )
}

object ProfilePrivacy {
    fun visibleTrack(track: NowPlayingTrack?, presence: String, hideNowPlaying: Boolean): NowPlayingTrack? {
        if (hideNowPlaying || presence == "invisible" || track == null || !track.isFresh) return null
        return track
    }

    fun outgoing(
        displayName: String,
        bio: String,
        presence: String,
        avatarStyle: String,
        photoJPEG: ByteArray?,
        shareAvatar: Boolean,
        shareAbout: Boolean,
        nowPlaying: NowPlayingTrack?,
        hideNowPlaying: Boolean,
    ): SharedProfile {
        val visible = visibleTrack(nowPlaying, presence, hideNowPlaying)
        return SharedProfile(
            displayName = displayName,
            bio = if (shareAbout) bio else null,
            presence = if (shareAbout) presence else null,
            avatarStyle = if (shareAvatar) avatarStyle else null,
            photoJPEG = if (shareAvatar && photoJPEG != null) Bytes.b64(photoJPEG) else null,
            avatarHidden = !shareAvatar,
            aboutHidden = !shareAbout,
            nowPlaying = if (shareAbout) visible else null,
        )
    }
}

object Handshake {
    fun seal(card: HandshakeCard): ByteArray =
        PacketPadding.pad(socialJson.encodeToString(card).toByteArray())

    fun open(blob: ByteArray): HandshakeCard =
        socialJson.decodeFromString(PacketPadding.unpad(blob).decodeToString())
}

object SocialCodec {
    fun encodeProfile(profile: SharedProfile): ByteArray = socialJson.encodeToString(profile).toByteArray()
    fun decodeProfile(data: ByteArray): SharedProfile = socialJson.decodeFromString(data.decodeToString())
    fun encodeFeed(card: FeedVideoCard): ByteArray = socialJson.encodeToString(card).toByteArray()
    fun decodeFeed(data: ByteArray): FeedVideoCard = socialJson.decodeFromString(data.decodeToString())

    fun encodeVideoNote(viewOnce: Boolean, durationMs: Int, mp4: ByteArray): ByteArray {
        val out = ByteArray(5 + mp4.size)
        out[0] = if (viewOnce) 1 else 0
        Bytes.u32be(durationMs).copyInto(out, 1)
        mp4.copyInto(out, 5)
        return out
    }

    fun decodeVideoNote(data: ByteArray): Triple<Boolean, Int, ByteArray>? {
        if (data.size < 6) return null
        val viewOnce = data[0] == 1.toByte()
        val millis = Bytes.readU32be(data, 1)
        val mp4 = data.copyOfRange(5, data.size)
        if (mp4.isEmpty()) return null
        return Triple(viewOnce, millis, mp4)
    }
}

object MsnShortcuts {
    private val map = listOf(
        ":'(" to "😢", ":-D" to "😃", ":D" to "😃", ":-)" to "🙂", ":)" to "🙂",
        ":-(" to "🙁", ":(" to "🙁", ":-p" to "😛", ":-P" to "😛", ":p" to "😛", ":P" to "😛",
        ";-)" to "😉", ";)" to "😉", "<3" to "❤️", "(L)" to "❤️", "(K)" to "💋", "(H)" to "😎",
        "(Y)" to "👍", "(N)" to "👎", ":-O" to "😮", ":O" to "😮", ":-@" to "😡", ":@" to "😡",
        "O:)" to "😇", ":-/" to "😕", ":/" to "😕", "B)" to "😎", "B-)" to "😎",
    )

    fun convert(text: String): String {
        var out = text
        for ((shortcut, emoji) in map.sortedByDescending { it.first.length }) {
            out = out.replace(shortcut, emoji)
        }
        return out
    }
}
