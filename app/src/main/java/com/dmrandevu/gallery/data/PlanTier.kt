package com.dmrandevu.gallery.data

/**
 * Cheto Gallery'nin üç planı (sahibi, 2026-11-25). Sunucu: utils/galleryBilling.
 *
 *   IG        yalnızca Instagram videoları, ayda 100 video        ₺599,99
 *   CHANNELS  Instagram, WhatsApp ve Messenger videoları           ₺999,99
 *   PRO       hepsi ve Cheto asistanı: Cheto Profesyonel üyeliği   ₺2.499,99
 *
 * Fiyatlar mağazada; burada yalnızca planın neyi açtığı. Saf, testli. iOS ikizi: `PlanTier.swift`.
 */
enum class PlanTier(val id: String) {
    IG("ig"),
    CHANNELS("channels"),
    PRO("pro");

    /** Bu planda o kanalın videoları ve bağlantısı açık mı ("instagram", "whatsapp", "facebook"). */
    fun allows(channel: String): Boolean = this != IG || channel == "instagram"

    companion object {
        fun of(id: String?): PlanTier? = entries.firstOrNull { it.id == id }

        /**
         * Bu telefonda plan değiştirilebilir mi. Abonelik başka bir mağazada alındıysa (iPhone'da) ya
         * da web'deki Cheto üyeliğinden geliyorsa, burada ikinci bir abonelik satılmamalı.
         */
        fun canBuyHere(sub: Subscription, platform: String): Boolean {
            if (!sub.entitled) return true
            return when (sub.source) {
                "store" -> sub.platform == null || sub.platform == platform
                "managed", "web" -> false
                else -> true
            }
        }
    }
}
