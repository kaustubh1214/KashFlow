package app.kashflow

/**
 * Decides what KashFlow may keep. It runs before anything is written, so OTPs,
 * personal messages and texts without an amount never reach storage.
 *
 * tools/check_rules.mjs reads these patterns and tests them. Keep each one in
 * triple quotes, with a blank line after each list.
 */
object CaptureFilter {
    private val AMOUNT = listOf(
        Regex("""(?:\brs\.?|\binr|\b[A-Z]{3}|₹)\s?\d""", RegexOption.IGNORE_CASE),
        Regex("""\b(?:debited|credited)\s+(?:by|for|with)\s+\d""", RegexOption.IGNORE_CASE),
    )

    private val OTP = listOf(
        Regex("""\b\d{4,8}\s+is\s+(?:\w+\s+){0,3}(?:otp|one[- ]time\s+pass\w*|verification\s+code)\b""", RegexOption.IGNORE_CASE),
        Regex("""\b(?:otp|one[- ]time\s+pass\w*|verification\s+code)\b[^\n]{0,120}?(?:\bis\b|:)\s*\d{4,8}\b""", RegexOption.IGNORE_CASE),
        Regex("""\b(?:otp|verification\s+code)\s*[-:]?\s*\d{4,8}\b""", RegexOption.IGNORE_CASE),
    )

    /** Registered business senders look like VM-HDFCBK-S. People have phone numbers. */
    private val BUSINESS_SENDER = listOf(
        Regex("""^(?:[A-Z0-9]{2}-)?(?=[A-Z0-9]*[A-Z])[A-Z0-9]{3,9}(?:-[A-OQ-Z])?$""", RegexOption.IGNORE_CASE),
    )

    /**
     * The only apps whose notifications are read, roughly in order of use in India.
     *
     * Left out on purpose: Messages and WhatsApp, because they carry personal
     * chats, and bank apps, because the bank's SMS already covers them and a
     * third message about one payment could be counted twice.
     */
    val PAYMENT_APPS = mapOf(
        "com.phonepe.app" to "PhonePe",
        "com.google.android.apps.nbu.paisa.user" to "Google Pay",
        "net.one97.paytm" to "Paytm",
        "com.naviapp" to "Navi",
        "money.super.payments" to "super.money",
        "in.org.npci.upiapp" to "BHIM",
        "com.fampay.in" to "FamApp",
        "com.dreamplug.androidapp" to "CRED",
        "in.amazon.mShop.android.shopping" to "Amazon Pay",
        "com.mobikwik_new" to "MobiKwik",
        "com.freecharge.android" to "Freecharge",
        "com.myairtelapp" to "Airtel",
        "com.tatadigital.tcp" to "Tata Neu",
        "com.popclub.android" to "POP",
        "in.gokiwi.kiwitpap" to "Kiwi",
        "money.jupiter" to "Jupiter",
        "indwin.c3.shareapp" to "slice",
        "com.samsung.android.spay" to "Samsung Wallet",
        "com.hdfcbank.payzapp" to "PayZapp",
        "org.altruist.BajajExperia" to "Bajaj Finserv",
        "com.sbi.upi" to "BHIM SBI Pay",
    )

    fun acceptsSms(sender: String, body: String): Boolean =
        BUSINESS_SENDER.any { it.containsMatchIn(sender.trim()) } && acceptsText(body)

    fun acceptsText(text: String): Boolean =
        AMOUNT.any { it.containsMatchIn(text) } && OTP.none { it.containsMatchIn(text) }
}
