package app.kode.crypto

object MeetCode {
    const val ttlMs = 600_000L
    private val words = listOf(
        "KIZIL", "KURT", "MUHUR", "KALE", "NEHIR", "YILDIZ", "PUSULA", "KULE",
        "CINAR", "LALE", "KALKAN", "KUZGUN", "DEFNE", "RUZGAR", "LIMAN", "ATLAS",
    )

    fun generate(): String {
        val left = words.random()
        val right = words.random()
        val digits = (0..999).random().toString().padStart(3, '0')
        return "$left-$digits-$right"
    }

    fun normalize(raw: String): String {
        val trimmed = raw.trim().uppercase()
        return if (trimmed.startsWith("KODE://MEET/")) trimmed.removePrefix("KODE://MEET/")
        else trimmed.replace(" ", "")
    }

    fun isWellFormed(raw: String): Boolean {
        val parts = normalize(raw).split("-")
        if (parts.size != 3) return false
        return parts[0].all { it.isLetter() } &&
            parts[2].all { it.isLetter() } &&
            parts[1].length == 3 &&
            parts[1].all { it.isDigit() }
    }

    fun qrPayload(code: String): String = "kode://meet/${normalize(code)}"

    fun slotToken(code: String): String =
        Bytes.hex(Bytes.sha256("kode-meet-v2|${normalize(code)}".toByteArray()))
}

object OutboxRetry {
    const val maxAttempts = 4
    fun delayMilliseconds(afterAttempt: Int): Long = when (afterAttempt) {
        1 -> 350L
        2 -> 700L
        3 -> 1100L
        else -> 1500L
    }
    fun delaySeconds(afterAttempt: Int): Double = delayMilliseconds(afterAttempt) / 1000.0
    fun shouldRetry(attempt: Int): Boolean = attempt < maxAttempts
}
