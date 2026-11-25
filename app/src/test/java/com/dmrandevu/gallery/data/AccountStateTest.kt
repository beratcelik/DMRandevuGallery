package com.dmrandevu.gallery.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant

/**
 * Hangi ekranın açıldığı ve aboneliğin nasıl özetlendiği. Yanlış yönlendirme ya parası ödenmiş bir
 * galeriyi kilitler ya da ödenmemişini açar. iOS'taki AccountStateTests ile aynı senaryolar.
 */
class AccountStateTest {

    private fun me(igId: String? = "1784", sub: Subscription = Subscription()) =
        Me(account = MeAccount(accountId = "a1", igId = igId, igUsername = "salon"), subscription = sub)

    @Test
    fun `abonelik açıksa galeri, değilse ödeme ekranı`() {
        val open = me(sub = Subscription(entitled = true, status = "active"))
        assertEquals(AccountState.Ready(open, "1784"), AccountGate.route(open))

        val closed = me(sub = Subscription(entitled = false, status = "expired"))
        assertEquals(AccountState.Paywall(closed), AccountGate.route(closed))
    }

    @Test
    fun `yönetilen hesap aboneliksiz de galeriye giriyor, karar sunucunun`() {
        val managed = me(sub = Subscription(entitled = true, status = "managed"))
        assertTrue(AccountGate.route(managed) is AccountState.Ready)
    }

    @Test
    fun `Instagram kimliği olmayan hesap girişte kalıyor`() {
        assertEquals(
            AccountState.SignedOut(error = SignInError.NoInstagram),
            AccountGate.route(me(igId = null, sub = Subscription(entitled = true, status = "active")))
        )
        assertEquals(
            AccountState.SignedOut(error = SignInError.NoInstagram),
            AccountGate.route(me(igId = " ", sub = Subscription(entitled = true, status = "active")))
        )
    }

    private val at = "2026-12-25T10:00:00Z"
    private val instant = Instant.parse(at)

    @Test
    fun `özet durumdan ve yenilemeden çıkıyor`() {
        assertEquals(SubscriptionSummary.Managed, SubscriptionSummary.of(Subscription(entitled = true, status = "managed")))
        assertEquals(SubscriptionSummary.Demo, SubscriptionSummary.of(Subscription(entitled = true, status = "demo")))
        assertEquals(
            SubscriptionSummary.Renews(instant),
            SubscriptionSummary.of(Subscription(entitled = true, status = "active", expiresAt = at, autoRenew = true))
        )
        assertEquals(
            SubscriptionSummary.Ends(instant),
            SubscriptionSummary.of(Subscription(entitled = true, status = "canceled", expiresAt = at, autoRenew = false))
        )
        // Etkin ama otomatik yenilemesi kapatılmış: o da bitecek.
        assertEquals(
            SubscriptionSummary.Ends(instant),
            SubscriptionSummary.of(Subscription(entitled = true, status = "active", expiresAt = at, autoRenew = false))
        )
        assertEquals(
            SubscriptionSummary.PaymentIssue(instant),
            SubscriptionSummary.of(Subscription(entitled = true, status = "grace", expiresAt = at))
        )
    }

    @Test
    fun `deneme süresi yenilenip yenilenmeyeceğiyle özetleniyor`() {
        assertEquals(
            SubscriptionSummary.Trial(instant, renews = true),
            SubscriptionSummary.of(Subscription(entitled = true, status = "active", expiresAt = at, autoRenew = true, trial = true))
        )
        assertEquals(
            SubscriptionSummary.Trial(instant, renews = false),
            SubscriptionSummary.of(Subscription(entitled = true, status = "canceled", expiresAt = at, autoRenew = false, trial = true))
        )
    }

    @Test
    fun `açık olmayan ya da tanınmayan durum aboneliksiz sayılıyor`() {
        assertEquals(SubscriptionSummary.Inactive, SubscriptionSummary.of(Subscription()))
        assertEquals(SubscriptionSummary.Inactive, SubscriptionSummary.of(Subscription(entitled = false, status = "canceled", expiresAt = at)))
        // Bozuk tarih özeti düşürmüyor, yalnızca tarihi.
        assertEquals(
            SubscriptionSummary.Renews(null),
            SubscriptionSummary.of(Subscription(entitled = true, status = "active", expiresAt = "dün", autoRenew = true))
        )
    }
}
