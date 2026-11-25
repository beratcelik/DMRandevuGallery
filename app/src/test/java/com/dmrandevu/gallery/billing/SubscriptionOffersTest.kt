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
            SubscriptionOffers.Shown("trial", Period(7, Period.Unit.DAY), "₺149,99", Period(1, Period.Unit.MONTH)),
            SubscriptionOffers.pick(listOf(base, trial))
        )
    }

    @Test
    fun `deneme hakkı yoksa (Play teklifi döndürmedi) temel plan`() {
        assertEquals(
            SubscriptionOffers.Shown("base", null, "₺149,99", Period(1, Period.Unit.MONTH)),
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
    fun `ISO süreleri okunuyor, bozuk olan null`() {
        assertEquals(Period(1, Period.Unit.MONTH), Period.parse("P1M"))
        assertEquals(Period(3, Period.Unit.DAY), Period.parse("P3D"))
        assertEquals(Period(1, Period.Unit.YEAR), Period.parse("p1y"))
        assertNull(Period.parse("P0D"))
        assertNull(Period.parse("PT1H"))
        assertNull(Period.parse(""))
    }
}
