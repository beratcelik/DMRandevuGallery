package com.dmrandevu.gallery.billing

import android.app.Activity
import android.content.Context
import android.util.Log
import com.android.billingclient.api.BillingClient
import com.android.billingclient.api.BillingClientStateListener
import com.android.billingclient.api.BillingFlowParams
import com.android.billingclient.api.BillingResult
import com.android.billingclient.api.PendingPurchasesParams
import com.android.billingclient.api.ProductDetails
import com.android.billingclient.api.Purchase
import com.android.billingclient.api.PurchasesUpdatedListener
import com.android.billingclient.api.QueryProductDetailsParams
import com.android.billingclient.api.QueryPurchasesParams
import com.android.billingclient.api.queryProductDetails
import com.android.billingclient.api.queryPurchasesAsync
import com.dmrandevu.gallery.data.PlanTier
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withTimeoutOrNull

/**
 * Google Play aboneliği: teklifi getirir, ödeme sayfasını açar, alınmış abonelikleri listeler.
 *
 * NEDEN ONAYLAMIYOR (acknowledge): satın almayı SUNUCU doğruluyor ve onaylıyor
 * (`POST /api/gallery/v1/billing/google`). Telefon onaylasaydı, sunucuya ulaşamadığı bir anda
 * abonelik Play'de kesinleşir ama hiçbir Instagram hesabına bağlanmamış olurdu. Onaylanmamış bir
 * satın alma üç gün sonra iade ediliyor; bu yüzden ödeme ekranı her açılışta alınmış ama
 * doğrulanmamış abonelikleri sessizce sunucuya yeniden gösteriyor ([ownedPurchaseTokens]).
 *
 * Satın almaya hesabın etiketi iliştiriliyor (obfuscatedAccountId): sunucu, bir aboneliğin başka
 * bir Instagram hesabı için gösterilmesini buna bakarak reddediyor.
 */
class PlayBilling(context: Context) : PurchasesUpdatedListener {

    sealed interface Event {
        data class Purchased(val purchaseToken: String) : Event
        /** Ödeme alındı ama henüz onaylanmadı (ör. nakit ödeme noktası). */
        data object Pending : Event
        data object Cancelled : Event
        /** Bu Google hesabında abonelik zaten var: yeniden göstermek yeter. */
        data object AlreadyOwned : Event
        data class Failed(val code: Int, val debugMessage: String) : Event
    }

    /** Bir planın Play'deki aboneliği: aylık ve yıllık seçenekleri, ödeme sayfası için ürün. */
    class TierOffer internal constructor(
        val tier: PlanTier,
        val plans: List<SubscriptionOffers.Shown>,
        internal val details: ProductDetails
    )

    /** Play'den yüklenen planlar; [currencyCode] yıllığın aylık karşılığını yazmak için. */
    class Loaded internal constructor(val tiers: List<TierOffer>, val currencyCode: String)

    /** Bu Google hesabında süren abonelik: plan değiştirirken eskisinin yerine geçmek için. */
    class Owned internal constructor(val tier: PlanTier, val purchaseToken: String)

    private val client = BillingClient.newBuilder(context.applicationContext)
        .setListener(this)
        .enablePendingPurchases(PendingPurchasesParams.newBuilder().enableOneTimeProducts().build())
        .enableAutoServiceReconnection()
        .build()

    private val _events = MutableSharedFlow<Event>(extraBufferCapacity = 8)
    val events: SharedFlow<Event> = _events

    private val connecting = Mutex()

    /**
     * Play hizmetine bağlanır; Play Store yoksa, eskiyse ya da cevap vermiyorsa false.
     *
     * NEDEN SÜRE SINIRI: Google hesabı olmayan bir telefonda bağlantı kurulup hemen düşüyor ve
     * ikinci `startConnection` hiç geri çağırmayabiliyor. Sınırsız bekleseydi "Satın alımları geri
     * yükle" hiçbir şey söylemeden takılır, kilit de bırakılmadığı için sonraki her çağrı beklerdi.
     */
    private suspend fun connect(): Boolean = connecting.withLock {
        if (client.isReady) return true
        val done = CompletableDeferred<Boolean>()
        client.startConnection(object : BillingClientStateListener {
            override fun onBillingSetupFinished(result: BillingResult) {
                if (result.responseCode != BillingClient.BillingResponseCode.OK) {
                    Log.w(TAG, "billing setup: ${result.responseCode} ${result.debugMessage}")
                }
                done.complete(result.responseCode == BillingClient.BillingResponseCode.OK)
            }

            override fun onBillingServiceDisconnected() {
                done.complete(false)
            }
        })
        withTimeoutOrNull(CONNECT_TIMEOUT_MS) { done.await() } ?: run {
            Log.w(TAG, "billing setup timed out")
            false
        }
    }

    /** Ödeme ekranındaki planlar; Play'e ulaşılamazsa ya da ürünler mağazada yoksa null. */
    suspend fun loadOffer(): Loaded? {
        if (!connect()) return null
        val params = QueryProductDetailsParams.newBuilder()
            .setProductList(
                PRODUCTS.values.map { id ->
                    QueryProductDetailsParams.Product.newBuilder()
                        .setProductId(id)
                        .setProductType(BillingClient.ProductType.SUBS)
                        .build()
                }
            )
            .build()
        val result = client.queryProductDetails(params)
        if (result.billingResult.responseCode != BillingClient.BillingResponseCode.OK) {
            Log.w(TAG, "product details: ${result.billingResult.responseCode} ${result.billingResult.debugMessage}")
            return null
        }
        var currency = "TRY"
        val tiers = PRODUCTS.mapNotNull { (tier, id) ->
            val details = result.productDetailsList?.firstOrNull { it.productId == id } ?: return@mapNotNull null
            val offerDetails = details.subscriptionOfferDetails.orEmpty()
            offerDetails.firstOrNull()?.pricingPhases?.pricingPhaseList?.lastOrNull()?.priceCurrencyCode?.let { currency = it }
            val offers = offerDetails.map { offer ->
                SubscriptionOffers.Offer(
                    token = offer.offerToken,
                    offerId = offer.offerId,
                    phases = offer.pricingPhases.pricingPhaseList.map {
                        SubscriptionOffers.Phase(it.priceAmountMicros, it.formattedPrice, it.billingPeriod, it.billingCycleCount)
                    },
                    basePlanId = offer.basePlanId
                )
            }
            SubscriptionOffers.plans(offers).takeIf { it.isNotEmpty() }?.let { TierOffer(tier, it, details) }
        }
        return tiers.takeIf { it.isNotEmpty() }?.let { Loaded(it, currency) }
    }

    /**
     * Play'in ödeme sayfasını [plan] için açar; sonucu [events]'ten gelir.
     *
     * [current] varsa plan DEĞİŞTİRİLİYOR: yeni abonelik eskisinin yerine geçiyor, yoksa kişi iki
     * abonelik birden öderdi. Büyük plana ya da yıllığa geçiş hemen olur (kalan süre yeni plana
     * sayılır), küçüğe geçiş dönem sonunda.
     */
    fun launch(
        activity: Activity,
        offer: TierOffer,
        plan: SubscriptionOffers.Shown,
        accountTag: String?,
        current: Owned?
    ): Boolean {
        val product = BillingFlowParams.ProductDetailsParams.newBuilder()
            .setProductDetails(offer.details)
            .setOfferToken(plan.token)
            .build()
        val params = BillingFlowParams.newBuilder()
            .setProductDetailsParamsList(listOf(product))
            .apply { if (!accountTag.isNullOrBlank()) setObfuscatedAccountId(accountTag) }
            .apply {
                if (current != null) {
                    val immediate = offer.tier > current.tier ||
                        (offer.tier == current.tier && plan.period?.unit == SubscriptionOffers.Period.Unit.YEAR)
                    setSubscriptionUpdateParams(
                        BillingFlowParams.SubscriptionUpdateParams.newBuilder()
                            .setOldPurchaseToken(current.purchaseToken)
                            .setSubscriptionReplacementMode(
                                if (immediate) BillingFlowParams.SubscriptionUpdateParams.ReplacementMode.WITH_TIME_PRORATION
                                else BillingFlowParams.SubscriptionUpdateParams.ReplacementMode.DEFERRED
                            )
                            .build()
                    )
                }
            }
            .build()
        val result = client.launchBillingFlow(activity, params)
        if (result.responseCode != BillingClient.BillingResponseCode.OK) {
            Log.w(TAG, "launch billing flow: ${result.responseCode} ${result.debugMessage}")
            _events.tryEmit(Event.Failed(result.responseCode, result.debugMessage))
            return false
        }
        return true
    }

    /**
     * Bu Google hesabında ödenmiş abonelikler. Play'e ulaşılamazsa null (boş liste "abonelik yok"
     * demek; ikisi ayrı cümleler).
     */
    suspend fun ownedPurchaseTokens(unacknowledgedOnly: Boolean = false): List<String>? {
        if (!connect()) return null
        val result = client.queryPurchasesAsync(
            QueryPurchasesParams.newBuilder().setProductType(BillingClient.ProductType.SUBS).build()
        )
        if (result.billingResult.responseCode != BillingClient.BillingResponseCode.OK) {
            Log.w(TAG, "purchases: ${result.billingResult.responseCode} ${result.billingResult.debugMessage}")
            return null
        }
        return result.purchasesList
            .filter { it.purchaseState == Purchase.PurchaseState.PURCHASED }
            .filter { p -> p.products.any { it in PRODUCTS.values } }
            .filter { !unacknowledgedOnly || !it.isAcknowledged }
            .map { it.purchaseToken }
    }

    /** Bu Google hesabında süren Gallery aboneliği, varsa. */
    suspend fun ownedSubscription(): Owned? {
        if (!connect()) return null
        val result = client.queryPurchasesAsync(
            QueryPurchasesParams.newBuilder().setProductType(BillingClient.ProductType.SUBS).build()
        )
        if (result.billingResult.responseCode != BillingClient.BillingResponseCode.OK) return null
        for (purchase in result.purchasesList) {
            if (purchase.purchaseState != Purchase.PurchaseState.PURCHASED) continue
            val tier = PRODUCTS.entries.firstOrNull { it.value in purchase.products }?.key ?: continue
            return Owned(tier, purchase.purchaseToken)
        }
        return null
    }

    override fun onPurchasesUpdated(result: BillingResult, purchases: List<Purchase>?) {
        val event = when (result.responseCode) {
            BillingClient.BillingResponseCode.OK -> {
                purchases.orEmpty().forEach { purchase ->
                    when (purchase.purchaseState) {
                        Purchase.PurchaseState.PURCHASED -> _events.tryEmit(Event.Purchased(purchase.purchaseToken))
                        Purchase.PurchaseState.PENDING -> _events.tryEmit(Event.Pending)
                        else -> Unit
                    }
                }
                null
            }
            BillingClient.BillingResponseCode.USER_CANCELED -> Event.Cancelled
            BillingClient.BillingResponseCode.ITEM_ALREADY_OWNED -> Event.AlreadyOwned
            else -> Event.Failed(result.responseCode, result.debugMessage)
        }
        event?.let(_events::tryEmit)
    }

    companion object {
        /**
         * Play Console'daki abonelikler, plan başına bir tane; her birinde `monthly` ve `yearly` temel
         * planları ve 7 günlük ücretsiz deneme teklifi. Sunucudaki productTiers'ta da olmalılar.
         */
        val PRODUCTS = linkedMapOf(
            PlanTier.IG to "gallery_ig",
            PlanTier.CHANNELS to "gallery_all",
            PlanTier.PRO to "gallery_pro"
        )
        private const val TAG = "PlayBilling"
        private const val CONNECT_TIMEOUT_MS = 10_000L

        fun manageUrl(packageName: String) =
            "https://play.google.com/store/account/subscriptions?package=$packageName"
    }
}
