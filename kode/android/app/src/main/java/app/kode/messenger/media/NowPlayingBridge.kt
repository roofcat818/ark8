package app.kode.messenger.media

import android.content.ComponentName
import android.content.Context
import android.media.session.MediaSessionManager
import android.media.session.PlaybackState
import app.kode.crypto.NowPlayingTrack
import app.kode.messenger.KodeModel

object NowPlayingBridge {
    @Volatile var latest: NowPlayingTrack? = null

    fun refresh(context: Context) {
        val manager = context.getSystemService(MediaSessionManager::class.java) ?: return
        val component = ComponentName(context, KodeMediaListenerService::class.java)
        val sessions = runCatching { manager.getActiveSessions(component) }.getOrDefault(emptyList())
        val playing = sessions.firstOrNull { it.playbackState?.state == PlaybackState.STATE_PLAYING } ?: sessions.firstOrNull()
        val metadata = playing?.metadata ?: return
        val title = metadata.getString(android.media.MediaMetadata.METADATA_KEY_TITLE).orEmpty()
        if (title.isBlank()) return
        val artist = metadata.getString(android.media.MediaMetadata.METADATA_KEY_ARTIST).orEmpty()
        latest = NowPlayingTrack(title = title, artist = artist, source = playing.packageName ?: "android", url = "")
        KodeModel.instance?.onLocalNowPlaying(latest)
    }
}
