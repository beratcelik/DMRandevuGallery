package com.dmrandevu.gallery.billing

/**
 * Play'in bir abonelik için döndürdüğü teklifler arasından ödeme ekranında gösterileni seçer ve
 * fiyatı okunur hâle getirir.
 *
 * NEDEN AYRI VE SAF: Play bir teklifi yalnızca kişi ona UYGUNSA döndürüyor (ücretsiz deneme bir kez
 * kullanılır). Yani "deneme var mı" sorusunun cevabı teklif listesinde; ekranda "7 gün ücretsiz"
 * yazıp denemesiz bir teklifle ödeme açmak mağaza kurallarına aykırı. ProductDetails JVM testinde
 * kurulamadığı için seçim, onun yalnızca gereken alanlarını taşıyan bu tiplerle yapılıyor.
 *
 * Yalnızca Android: iPhone'da StoreKit deneme uygunluğunu kendisi söylüyor (bkz. ios/README).
 */
object SubscriptionOffers {

    data class Phase(
        val priceMicros: Long,
        val formattedPrice: String,
        /** ISO 8601 süre: "P1M", "P7D", "P1W", "P1Y". */
        val billingPeriod: String,
        /** Sonlu bir aşamanın kaç kez tekrarlandığı; sonsuz yinelenen aşamada 0. */
        val cycles: Int
    )

    data class Offer(
        val token: String,
        val offerId: String?,
        val phases: List<Phase>,
        /** Play Console'daki temel plan: "monthly" ya da "yearly". */
        val basePlanId: String = ""
    )

    data class Period(val count: Int, val unit: Unit) {
        enum class Unit { DAY, WEEK, MONTH, YEAR }

        companion object {
            private val ISO = Regex("^P(\\d+)([DWMY])$")

            /** "P7D" → 7 gün. Tanınmayan biçimde null (ekran o zaman süreyi yazmıyor). */
            fun parse(iso: String): Period? {
                val m = ISO.matchEntire(iso.trim().uppercase()) ?: return null
                val count = m.groupValues[1].toIntOrNull()?.takeIf { it > 0 } ?: return null
                val unit = when (m.groupValues[2]) {
                    "D" -> Unit.DAY
                    "W" -> Unit.WEEK
                    "M" -> Unit.MONTH
                    else -> Unit.YEAR
                }
                return Period(count, unit)
            }
        }
    }

    /** Ekrana çıkacak teklif: [trial] varsa ücretsiz deneme süresi, sonra [price] / [period]. */
    data class Shown(
        val token: String,
        val trial: Period?,
        val price: String,
        val period: Period?,
        val basePlanId: String = "",
        /** Yinelenen fiyat, milyonda bir birim; yıllığın aylık karşılığı ve indirim için. */
        val priceMicros: Long = 0
    )

    /**
     * Ücretsiz denemesi olan teklif varsa o, yoksa temel plan (offerId'siz). Hiç teklif yoksa null.
     *
     * Yinelenen fiyat SON aşama: deneme ve indirimli aşamalar önce geliyor, sürekli fiyat en sonda.
     */
    fun pick(offers: List<Offer>): Shown? {
        val usable = offers.filter { it.phases.isNotEmpty() }
        if (usable.isEmpty()) return null
        val withTrial = usable.firstOrNull { it.phases.size > 1 && it.phases.first().priceMicros == 0L }
        val chosen = withTrial ?: usable.firstOrNull { it.offerId == null } ?: usable.first()
        val recurring = chosen.phases.last()
        val trial = if (chosen === withTrial) {
            val free = chosen.phases.first()
            Period.parse(free.billingPeriod)?.let { p -> p.copy(count = p.count * free.cycles.coerceAtLeast(1)) }
        } else {
            null
        }
        return Shown(
            chosen.token, trial, recurring.formattedPrice, Period.parse(recurring.billingPeriod),
            chosen.basePlanId, recurring.priceMicros
        )
    }

    /**
     * Her temel plan için bir seçenek (aylık, yıllık), kısa dönem önce. Plan başına seçim [pick]'in
     * kuralıyla: deneme hakkı varsa denemeli teklif.
     */
    fun plans(offers: List<Offer>): List<Shown> =
        offers.groupBy { it.basePlanId }.values
            .mapNotNull { pick(it) }
            .sortedBy { it.period?.let(::days) ?: Int.MAX_VALUE }

    /**
     * Yıllık planın aylığa göre indirimi, tam sayı yüzde ("%10"). İndirim yoksa ya da fiyatlar
     * bilinmiyorsa null: ekranda olmayan bir indirim yazılmamalı.
     */
    fun savingsPercent(monthlyMicros: Long, yearlyMicros: Long): Int? {
        if (monthlyMicros <= 0 || yearlyMicros <= 0) return null
        val full = monthlyMicros * 12.0
        val percent = Math.round((1 - yearlyMicros / full) * 100).toInt()
        return percent.takeIf { it >= 1 }
    }

    private fun days(p: Period): Int = p.count * when (p.unit) {
        Period.Unit.DAY -> 1
        Period.Unit.WEEK -> 7
        Period.Unit.MONTH -> 30
        Period.Unit.YEAR -> 365
    }
}
