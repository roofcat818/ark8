package app.kode.messenger

object L10n {
    fun t(key: String, language: String): String {
        val table = if (language == "en") en else tr
        return table[key] ?: tr[key] ?: key
    }

    private val tr = mapOf(
        "tab.chats" to "Sohbetler", "tab.feeds" to "Akış", "tab.calls" to "Aramalar",
        "tab.contacts" to "Kişiler", "tab.settings" to "Ayarlar", "tab.identity" to "Kimliğim",
        "onboard.tagline" to "Kayıt yok. Numara yok. İz yok.",
        "onboard.create" to "Kimliğimi oluştur", "onboard.name" to "Görünen ad",
        "guide.skip" to "Atla", "guide.next" to "İleri", "guide.start" to "Başla",
        "guide.1t" to "Sıfır Kayıt, Tam Gizlilik",
        "guide.1b" to "Telefon numarası veya e-posta yok; anahtarların sadece cihazında durur. Her mesaj en fazla 24 saat saklanır ve sohbet otomatik temizlenir; kişi listen silinmez.",
        "guide.2t" to "Buluşma Parolası & QR",
        "guide.2b" to "Karşı tarafla 10 dakikalık tek kullanımlık parola veya QR kodla doğrudan şifreli hat kur.",
        "guide.3t" to "Telsiz, Tek Kullanımlık & İmha",
        "guide.3b" to "Bas-konuş telsiz, açılınca imha olan fotoğraf/video, ekran görüntüsü uyarısı ve tek tuşla Hesabı İmha Et.",
        "chat.placeholder" to "Mesaj", "chat.send" to "Gönder", "chat.nudge" to "Titreşim",
        "chat.radio" to "Telsiz", "chat.hold" to "Basılı Tut & Konuş", "chat.reply" to "Yanıtla",
        "chat.voice" to "Sesli not", "chat.listened" to "Dinlendi ve silindi",
        "viewonce.wait" to "Gönderildi · Açılması bekleniyor",
        "viewonce.gone" to "İzlendi · İmha edildi",
        "feeds.send" to "KODE ile Gönder", "feeds.add" to "+ Kaynak Ekle",
        "feeds.empty" to "Bu kategoride video yok.", "feeds.loading" to "Akış yükleniyor…",
        "nowplaying.jump" to "Şarkıya Zıpla", "nowplaying.hide" to "Dinlediğimi Gizle",
        "nowplaying.title" to "🎵 Şu An Dinliyorum",
        "nowplaying.access" to "Bildirim erişimini aç",
        "settings.destroy" to "Hesabı İmha Et", "settings.guide" to "KODE Nasıl Çalışır?",
        "settings.privacy" to "Gizlilik", "settings.language" to "Dil", "settings.theme" to "Tema",
        "lock.title" to "KODE kilitli", "lock.unlock" to "Kilidi aç",
        "contacts.meet" to "Buluşma Parolası", "contacts.scan" to "QR tara",
        "calls.call" to "Ara", "calls.hangup" to "Kapat",
        "profile.bio" to "Hakkında", "profile.status" to "Durum",
        "presence.online" to "Çevrimiçi", "presence.available" to "Müsait",
        "presence.busy" to "Meşgul", "presence.invisible" to "Görünmez",
    )

    private val en = mapOf(
        "tab.chats" to "Chats", "tab.feeds" to "Feeds", "tab.calls" to "Calls",
        "tab.contacts" to "Contacts", "tab.settings" to "Settings", "tab.identity" to "My ID",
        "onboard.tagline" to "No signup. No number. No trace.",
        "onboard.create" to "Create my identity", "onboard.name" to "Display name",
        "guide.skip" to "Skip", "guide.next" to "Next", "guide.start" to "Get Started",
        "guide.1t" to "Zero signup, full privacy",
        "guide.1b" to "No phone number or email. Your keys stay only on this device. Every message expires within 24 hours and chats clear automatically — your contacts list stays intact.",
        "guide.2t" to "Meet password & QR",
        "guide.2b" to "Open a direct encrypted line with a single-use 10-minute password or QR code.",
        "guide.3t" to "Radio, view-once & destroy",
        "guide.3b" to "Push-to-talk radio, photos and videos that vanish after opening, screenshot alerts, and one-tap Destroy Account.",
        "chat.placeholder" to "Message", "chat.send" to "Send", "chat.nudge" to "Nudge",
        "chat.radio" to "Radio", "chat.hold" to "Hold to Talk", "chat.reply" to "Reply",
        "chat.voice" to "Voice note", "chat.listened" to "Listened and deleted",
        "viewonce.wait" to "Sent · Waiting to open",
        "viewonce.gone" to "Seen · Destroyed",
        "feeds.send" to "Send via KODE", "feeds.add" to "+ Add Source",
        "feeds.empty" to "No videos in this category.", "feeds.loading" to "Loading feeds…",
        "nowplaying.jump" to "Open Track", "nowplaying.hide" to "Hide What I'm Playing",
        "nowplaying.title" to "🎵 Now Playing",
        "nowplaying.access" to "Grant notification access",
        "settings.destroy" to "Destroy Account", "settings.guide" to "How KODE Works",
        "settings.privacy" to "Privacy", "settings.language" to "Language", "settings.theme" to "Theme",
        "lock.title" to "KODE is locked", "lock.unlock" to "Unlock",
        "contacts.meet" to "Meet password", "contacts.scan" to "Scan QR",
        "calls.call" to "Call", "calls.hangup" to "Hang up",
        "profile.bio" to "About", "profile.status" to "Status",
        "presence.online" to "Online", "presence.available" to "Available",
        "presence.busy" to "Busy", "presence.invisible" to "Invisible",
    )
}
