package com.dmrandevu.gallery.data

import java.time.Instant

/**
 * Uygulamanın hangi ekranı gösterdiği: giriş, ödeme ya da galeri. Tek kaynak [AccountSession];
 * MainActivity yalnızca bunu çiziyor.
 *
 * Saf: Android'e bağlı değil, JVM testinde çalışıyor. iOS ikizi: `AccountState.swift`.
 */
sealed interface AccountState {

    /** Saklı bir anahtar var, sunucuya soruluyor. */
    data object Checking : AccountState

    /** Giriş ekranı. [busy] bir giriş sürerken; [error] son denemenin sonucu. */
    data class SignedOut(val busy: Boolean = false, val error: SignInError? = null) : AccountState

    /**
     * Anahtar var ama sunucuya ulaşılamadı.
     *
     * NEDEN ÇIKIŞ DEĞİL: ağsız bir açılışta anahtarı atmak, kişiyi bir sonraki açılışta yeniden
     * Instagram'a gönderirdi. Anahtar ancak sunucu 401 dediğinde siliniyor.
     */
    data object Unreachable : AccountState

    /** Girişli ama abonelik yok ya da bitti: ödeme ekranı. */
    data class Paywall(val me: Me) : AccountState

    /** Galeri açık. [igId] galeri yollarının istediği hesap kimliği. */
    data class Ready(val me: Me, val igId: String) : AccountState
}

sealed interface SignInError {
    data object Network : SignInError
    /** Sunucu Instagram girişini şu an açmıyor (503 signin_closed). */
    data object Closed : SignInError
    /** Tarayıcıdan dönen kodun doğrulayıcısı yok ya da kod bozdurulamadı: giriş baştan. */
    data object Expired : SignInError
    /** Demo girişinde kullanıcı adı ya da şifre yanlış. */
    data object BadLogin : SignInError
    /** Hesabın Instagram kimliği yok; galeri hangi hesabı açacağını bilemez. */
    data object NoInstagram : SignInError
    /** Sunucunun kendi Türkçe cümlesi (ör. tarayıcıdan `return?err=` ile gelen). */
    data class Server(val message: String) : SignInError
}

object AccountGate {

    /**
     * Sunucunun söylediği hesaptan ekran. Abonelik kararını SUNUCU veriyor (`entitled`): iPhone'da
     * alınmış bir abonelik burada da geçerli, yönetilen hesap ve demo her zaman açık.
     */
    fun route(me: Me): AccountState {
        val igId = me.account.igId?.takeIf { it.isNotBlank() }
            ?: return AccountState.SignedOut(error = SignInError.NoInstagram)
        return if (me.subscription.entitled) AccountState.Ready(me, igId) else AccountState.Paywall(me)
    }
}

/**
 * Ayarlar'da aboneliğin tek satırlık özeti. Hangi cümlenin yazılacağı burada, cümlenin kendisi
 * dil dosyasında.
 */
sealed interface SubscriptionSummary {
    /** Bizim kurduğumuz hesap: abonelik istemiyor. */
    data object Managed : SubscriptionSummary
    data object Demo : SubscriptionSummary
    /** Ücretsiz deneme; [renews] ise [endsAt]'te ücretli aboneliğe geçiyor. */
    data class Trial(val endsAt: Instant?, val renews: Boolean) : SubscriptionSummary
    data class Renews(val at: Instant?) : SubscriptionSummary
    /** İptal edildi (yenilenmeyecek); [at]'e kadar açık. */
    data class Ends(val at: Instant?) : SubscriptionSummary
    /** Mağaza ödemeyi alamadı, ek süre işliyor. */
    data class PaymentIssue(val until: Instant?) : SubscriptionSummary
    data object Inactive : SubscriptionSummary

    companion object {
        fun of(sub: Subscription): SubscriptionSummary {
            val expires = sub.expiresAt?.let { runCatching { Instant.parse(it) }.getOrNull() }
            return when {
                sub.status == "managed" -> Managed
                sub.status == "demo" -> Demo
                !sub.entitled -> Inactive
                sub.status == "grace" -> PaymentIssue(expires)
                // "canceled" ya da otomatik yenilemesi kapatılmış etkin abonelik: ikisi de bitecek.
                sub.status == "canceled" || sub.autoRenew == false ->
                    if (sub.trial) Trial(expires, renews = false) else Ends(expires)
                sub.trial -> Trial(expires, renews = true)
                else -> Renews(expires)
            }
        }
    }
}
