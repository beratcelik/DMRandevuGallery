package com.dmrandevu.gallery.data

import kotlinx.serialization.Serializable

/**
 * Instagram ile giriş yapmış hesabın sunucudaki hâli (`GET /api/gallery/v1/me`, sunucu:
 * routes/galleryAppRoutes.js).
 */
@Serializable
data class Me(
    val account: MeAccount,
    val channels: Channels = Channels(),
    val subscription: Subscription = Subscription(),
    val assistant: Assistant = Assistant()
)

/** Cheto asistanı: plan içeriyor mu, açık mı (sunucu: galleryAppRoutes.assistantOf). */
@Serializable
data class Assistant(
    val included: Boolean = false,
    val enabled: Boolean = false
)

/** Instagram planının aylık video hakkı (sunucu: utils/galleryQuota). */
@Serializable
data class Quota(
    val limit: Int = 100,
    val used: Int = 0,
    val reached: Boolean = false
)

@Serializable
data class MeAccount(
    val accountId: String,
    val igId: String? = null,
    val igUsername: String? = null,
    /** Bizim kurduğumuz hesap (trafik_cezasi gibi): abonelik istemiyor. */
    val managed: Boolean = false,
    /** Mağaza incelemesinin demo hesabı. */
    val demo: Boolean = false
)

/** Her kanal: "connected", "expired" ya da "none". */
@Serializable
data class Channels(
    val ig: String = "none",
    val wa: String = "none",
    val fb: String = "none"
)

/**
 * Aylık abonelik. Instagram hesabına bağlı ve sunucuda doğrulanıyor: iPhone'da alınan abonelik
 * Android'de de geçerli.
 */
@Serializable
data class Subscription(
    val entitled: Boolean = false,
    /** "active", "grace", "canceled", "expired", "managed", "demo", "none" … */
    val status: String = "none",
    val platform: String? = null,
    val productId: String? = null,
    val expiresAt: String? = null,
    val autoRenew: Boolean? = null,
    val trial: Boolean = false,
    /**
     * Satın almaya iliştirilen hesap etiketi (Play'de obfuscatedAccountId). Sunucu, bir satın almanın
     * başka bir Instagram hesabı için gösterilmesini buna bakarak reddediyor.
     */
    val accountTag: String? = null,
    /** "ig", "channels", "pro" ya da abonelik yoksa null; bkz. [PlanTier]. */
    val tier: String? = null,
    /** Aboneliğin geldiği yer: "store", "web" (Cheto üyeliği), "managed", "demo". */
    val source: String? = null,
    /** Yalnızca Instagram planında. */
    val quota: Quota? = null
)

@Serializable
data class SignInStart(val url: String)

@Serializable
data class SignedIn(val token: String, val me: Me)

@Serializable
data class WebSession(val url: String)

@Serializable
data class SubscriptionResponse(val subscription: Subscription)

/** Galeri yolları 402 dedi: abonelik yok ya da bitti; uygulama ödeme ekranına dönüyor. */
class SubscriptionRequiredException : Exception("Subscription required")

/** Sunucu Instagram girişini şu an açmıyor (503 signin_closed). */
class SignInClosedException : Exception("Instagram sign-in is closed")

/** Demo girişinde kullanıcı adı ya da şifre yanlış. */
class BadLoginException : Exception("Bad login")

/** Sunucu bir isteği reddetti; [serverMessage] Türkçe, ekranda gösterilebilir. */
class AccountRequestException(val status: Int, val serverMessage: String?) :
    Exception("Account request failed: HTTP $status ${serverMessage.orEmpty()}")
