package app.kode.messenger

import app.kode.crypto.MsnShortcuts
import app.kode.crypto.PayloadKinds
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class SmokeTest {
    @Test
    fun wireKindsAndShortcutsStayAligned() {
        assertTrue(PayloadKinds.all.contains("feedVideo"))
        assertEquals("❤️", MsnShortcuts.convert("<3"))
        assertEquals("Sohbetler", L10n.t("tab.chats", "tr"))
        assertEquals("Feeds", L10n.t("tab.feeds", "en"))
        assertEquals("Müzik", L10n.t("nowplaying.title", "tr"))
        assertEquals(4, app.kode.crypto.OutboxRetry.maxAttempts)
        assertEquals(350L, app.kode.crypto.OutboxRetry.delayMilliseconds(1))
    }
}
