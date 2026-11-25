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

        /**
         * Burada satılmadığında ödeme ekranının söylediği: aboneliğin nereden geldiği.
         *
         * NEDEN AYRI CÜMLELER: web'den gelen abonelik eskiden yalnızca Cheto Profesyonel üyeliği
         * olabiliyordu. gallery.cheto.ai artık Instagram ve Tüm kanallar planlarını da satıyor ve 7
         * günlük bir deneme veriyor; bunlara "Cheto Profesyonel planın açık" demek yanlıştı. Cümle web
         * adresini vermiyor: mağaza kuralları uygulamanın içinden başka bir ödeme yoluna
         * yönlendirmeyi yasaklıyor.
         */
        fun elsewhere(sub: Subscription): Elsewhere = when {
            sub.source == "managed" -> Elsewhere.MANAGED
            sub.source == "web" && sub.trial -> Elsewhere.WEB_TRIAL
            sub.source == "web" && sub.tier == PRO.id -> Elsewhere.CHETO_MEMBERSHIP
            sub.source == "web" -> Elsewhere.WEB_PLAN
            else -> Elsewhere.OTHER_STORE
        }
    }

    /** Bkz. [elsewhere]. */
    enum class Elsewhere { CHETO_MEMBERSHIP, WEB_PLAN, WEB_TRIAL, MANAGED, OTHER_STORE }
}
