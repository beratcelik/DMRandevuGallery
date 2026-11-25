package com.dmrandevu.gallery.billing

import com.dmrandevu.gallery.billing.SubscriptionOffers.Offer
import com.dmrandevu.gallery.billing.SubscriptionOffers.Period
import com.dmrandevu.gallery.billing.SubscriptionOffers.Phase
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * Ödeme ekranında gösterilen teklif. "7 gün ücretsiz" yazıp denemesiz bir teklifle ödeme açmak
 * hem kişiyi yanıltır hem mağaza kuralına aykırı; tersi de hakkı olan denemeyi saklar.
 */
class SubscriptionOffersTest {

    private val monthly = Phase(149_990_000, "₺149,99", "P1M", 0)
    private val freeWeek = Phase(0, "Ücretsiz", "P7D", 1)

    private val base = Offer(token = "base", offerId = null, phases = listOf(monthly))
    private val trial = Offer(token = "trial", offerId = "free-week", phases = listOf(freeWeek, monthly))

    @Test
    fun `deneme hakkı varsa denemeli teklif seçiliyor`() {
        assertEquals(
            SubscriptionOffers.Shown("trial", Period(7, Period.Unit.DAY), "₺149,99", Period(1, Period.Unit.MONTH), priceMicros = 149_990_000),
            SubscriptionOffers.pick(listOf(base, trial))
        )
    }

    @Test
    fun `deneme hakkı yoksa (Play teklifi döndürmedi) temel plan`() {
        assertEquals(
            SubscriptionOffers.Shown("base", null, "₺149,99", Period(1, Period.Unit.MONTH), priceMicros = 149_990_000),
            SubscriptionOffers.pick(listOf(base))
        )
    }

    @Test
    fun `indirimli ama ücretsiz olmayan ilk aşama deneme sayılmıyor`() {
        val discounted = Offer("disc", "intro", listOf(Phase(49_990_000, "₺49,99", "P1M", 1), monthly))
        val shown = SubscriptionOffers.pick(listOf(discounted, base))!!
        assertEquals("base", shown.token)
        assertNull(shown.trial)
    }

    @Test
    fun `tekrarlanan deneme aşaması süreyle çarpılıyor`() {
        val twoWeeks = Offer("t", "x", listOf(Phase(0, "Ücretsiz", "P1W", 2), monthly))
        assertEquals(Period(2, Period.Unit.WEEK), SubscriptionOffers.pick(listOf(twoWeeks))!!.trial)
    }

    @Test
    fun `teklif yoksa ya da aşamasızsa gösterilecek bir şey yok`() {
        assertNull(SubscriptionOffers.pick(emptyList()))
        assertNull(SubscriptionOffers.pick(listOf(Offer("x", null, emptyList()))))
    }

    @Test
    fun `aylık ve yıllık plan ayrı seçenek, kısa dönem önce, her biri kendi denemesiyle`() {
        val yearly = Phase(21_600_000_000, "₺21.600,00", "P1Y", 0)
        val monthlyPrice = Phase(2_000_000_000, "₺2.000,00", "P1M", 0)
        val offers = listOf(
            Offer("y-base", null, listOf(yearly), "yearly"),
            Offer("y-trial", "trial", listOf(freeWeek, yearly), "yearly"),
            Offer("m-base", null, listOf(monthlyPrice), "monthly"),
            Offer("m-trial", "trial", listOf(freeWeek, monthlyPrice), "monthly"),
        )
        val plans = SubscriptionOffers.plans(offers)
        assertEquals(listOf("m-trial", "y-trial"), plans.map { it.token })
        assertEquals(listOf("monthly", "yearly"), plans.map { it.basePlanId })
        assertEquals(Period(7, Period.Unit.DAY), plans[1].trial)
        assertEquals(21_600_000_000, plans[1].priceMicros)
    }

    @Test
    fun `yıllık indirim aylığın on iki katına göre, yoksa yazılmıyor`() {
        // 2.000 TL × 12 = 24.000; yıllık 21.600 → %10.
        assertEquals(10, SubscriptionOffers.savingsPercent(2_000_000_000, 21_600_000_000))
        assertNull(SubscriptionOffers.savingsPercent(2_000_000_000, 24_000_000_000))
        assertNull(SubscriptionOffers.savingsPercent(2_000_000_000, 25_000_000_000))
        assertNull(SubscriptionOffers.savingsPercent(0, 21_600_000_000))
    }

    @Test
    fun `ISO süreleri okunuyor, bozuk olan null`() {
        assertEquals(Period(1, Period.Unit.MONTH), Period.parse("P1M"))
        assertEquals(Period(3, Period.Unit.DAY), Period.parse("P3D"))
        assertEquals(Period(1, Period.Unit.YEAR), Period.parse("p1y"))
        assertNull(Period.parse("P0D"))
        assertNull(Period.parse("PT1H"))
        assertNull(Period.parse(""))
    }
}
