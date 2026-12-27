package app.kode.messenger.media

import app.kode.crypto.NowPlayingTrack

/** Device notification listening was removed; Now Playing uses Last.fm, links, and manual share. */
object NowPlayingBridge {
    @Volatile var latest: NowPlayingTrack? = null

    fun clearStopped() {
        latest = null
    }
}
