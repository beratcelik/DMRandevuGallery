package com.dmrandevu.gallery.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Planların neyi açtığı ve bu telefonda satın alma yapılıp yapılamayacağı. Yanlışsa ya ucuz plan
 * WhatsApp'ı açar ya da iPhone'da abone olan kişiye Android'de ikinci bir abonelik satılır.
 * iOS'taki PlanTierTests ile aynı senaryolar.
 */
class PlanTierTest {

    @Test
    fun `Instagram planı yalnızca Instagram'ı açıyor, diğerleri hepsini`() {
        assertTrue(PlanTier.IG.allows("instagram"))
        assertFalse(PlanTier.IG.allows("whatsapp"))
        assertFalse(PlanTier.IG.allows("facebook"))
        for (tier in listOf(PlanTier.CHANNELS, PlanTier.PRO)) {
            assertTrue(tier.allows("whatsapp"))
            assertTrue(tier.allows("facebook"))
        }
    }

    @Test
    fun `sunucunun plan adı okunuyor, bilinmeyen null`() {
        assertEquals(PlanTier.IG, PlanTier.of("ig"))
        assertEquals(PlanTier.CHANNELS, PlanTier.of("channels"))
        assertEquals(PlanTier.PRO, PlanTier.of("pro"))
        assertNull(PlanTier.of(null))
        assertNull(PlanTier.of("gold"))
    }

    @Test
    fun `başka mağazada ya da web'de alınmış abonelik burada değiştirilmiyor`() {
        val none = Subscription()
        assertTrue(PlanTier.canBuyHere(none, "google"))
        assertTrue(PlanTier.canBuyHere(Subscription(entitled = true, source = "store", platform = "google", tier = "ig"), "google"))
        assertFalse(PlanTier.canBuyHere(Subscription(entitled = true, source = "store", platform = "apple", tier = "ig"), "google"))
        assertFalse(PlanTier.canBuyHere(Subscription(entitled = true, source = "web", platform = "web", tier = "pro"), "google"))
        assertFalse(PlanTier.canBuyHere(Subscription(entitled = true, source = "managed", tier = "pro"), "google"))
        // Demo: inceleme ödeme sayfasını (sanal ortamda) açabilmeli.
        assertTrue(PlanTier.canBuyHere(Subscription(entitled = true, source = "demo", tier = "channels"), "google"))
    }

    @Test
    fun `burada satılmadığında ödeme ekranı aboneliğin nereden geldiğini doğru söylüyor`() {
        // gallery.cheto.ai Instagram ve Tüm kanallar planlarını da satıyor ve deneme veriyor: web'den
        // gelen her abonelik Cheto Profesyonel üyeliği değil.
        val web = Subscription(entitled = true, source = "web", platform = "web")
        assertEquals(PlanTier.Elsewhere.CHETO_MEMBERSHIP, PlanTier.elsewhere(web.copy(tier = "pro")))
        assertEquals(PlanTier.Elsewhere.WEB_PLAN, PlanTier.elsewhere(web.copy(tier = "ig")))
        assertEquals(PlanTier.Elsewhere.WEB_PLAN, PlanTier.elsewhere(web.copy(tier = "channels")))
        assertEquals(PlanTier.Elsewhere.WEB_TRIAL, PlanTier.elsewhere(web.copy(tier = "channels", trial = true)))
        assertEquals(PlanTier.Elsewhere.MANAGED, PlanTier.elsewhere(Subscription(entitled = true, source = "managed", tier = "pro")))
        assertEquals(PlanTier.Elsewhere.OTHER_STORE, PlanTier.elsewhere(Subscription(entitled = true, source = "store", platform = "apple", tier = "ig")))
    }
}
