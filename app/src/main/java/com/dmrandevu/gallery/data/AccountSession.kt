package com.dmrandevu.gallery.data

import android.app.Activity
import android.util.Log
import androidx.annotation.StringRes
import com.dmrandevu.gallery.R
import com.dmrandevu.gallery.billing.PlayBilling
import com.dmrandevu.gallery.billing.SubscriptionOffers
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch

/**
 * Hesabın tek sahibi: Instagram ile giriş, oturumun yoklanması, abonelik ve çıkış. Ekran
 * [state]'i çiziyor (giriş → ödeme → galeri).
 *
 * NEDEN VIEWMODEL DEĞİL: çıkışta etkinliğin bütün ViewModel'leri siliniyor (önceki kişiden bir
 * şey kalmasın diye, bkz. GalleryScreen). Giriş durumunu tutan şey o silinmeden sağ çıkmalı; ağ
 * ara katmanı da (401, 402) ona ekran olmadan ulaşabilmeli. Uygulamayla aynı ömürde yaşıyor.
 *
 * GİRİŞ AKIŞI: PKCE doğrulayıcısı diske yazılıyor ([SessionStore.pendingVerifier]), sunucu bir
 * Instagram yetkilendirme adresi veriyor, adres Custom Tab'de açılıyor. Instagram'dan sonra sunucu
 * tarayıcıyı `ai.cheto.gallery://auth?code=…` ile uygulamaya döndürüyor ([handle]); kod
 * doğrulayıcıyla bir anahtara bozduruluyor. Kod tek başına işe yaramıyor: onu ele geçiren başka bir
 * uygulamanın doğrulayıcısı yok.
 */
class AccountSession(
    private val repo: GalleryRepository,
    private val session: SessionStore,
    private val settings: SettingsStore,
    private val billing: PlayBilling,
    private val deviceName: String
) {
    /** Ekranda kısa süre görünen cümle: ya dil dosyasından ya sunucunun kendi Türkçesi. */
    sealed interface Notice {
        data class Res(@param:StringRes val id: Int) : Notice
        data class Text(val text: String) : Notice
    }

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)

    private val _state = MutableStateFlow<AccountState>(
        if (session.token == null) AccountState.SignedOut() else AccountState.Checking
    )
    val state: StateFlow<AccountState> = _state

    private val _notices = MutableSharedFlow<Notice>(extraBufferCapacity = 4)
    val notices: SharedFlow<Notice> = _notices

    /** Bir satın alma sunucuda doğrulanırken (ödeme ekranındaki düğme bekliyor). */
    private val _verifying = MutableStateFlow(false)
    val verifying: StateFlow<Boolean> = _verifying

    private var refreshJob: Job? = null
    private var verifyJob: Job? = null

    /** Son bilinen hesap; giriş ekranındayken null. */
    val me: Me?
        get() = when (val s = _state.value) {
            is AccountState.Ready -> s.me
            is AccountState.Paywall -> s.me
            else -> null
        }

    init {
        scope.launch { billing.events.collect(::onBillingEvent) }
        if (session.token != null) refresh()
    }

    // ── giriş ─────────────────────────────────────────────────────────────────────

    /** Instagram girişini başlatır; [open] yetkilendirme adresini tarayıcıda açar. */
    fun startSignIn(open: (String) -> Unit) {
        val current = _state.value
        if (current is AccountState.SignedOut && current.busy) return
        _state.value = AccountState.SignedOut(busy = true)
        scope.launch {
            try {
                val verifier = Pkce.newVerifier()
                session.pendingVerifier = verifier
                val url = repo.startSignIn(Pkce.challenge(verifier))
                // Tarayıcı açıkken giriş ekranı beklemiyor: kişi sekmeyi kapatıp vazgeçebilir.
                _state.value = AccountState.SignedOut()
                open(url)
            } catch (e: SignInClosedException) {
                _state.value = AccountState.SignedOut(error = SignInError.Closed)
            } catch (e: Exception) {
                Log.w(TAG, "sign-in start failed: ${e.message}")
                _state.value = AccountState.SignedOut(error = SignInError.Network)
            }
        }
    }

    /** Mağaza incelemesinin demo hesabı (giriş ekranında logoya uzun basınca). */
    fun demoSignIn(username: String, password: String) {
        _state.value = AccountState.SignedOut(busy = true)
        scope.launch {
            try {
                signedIn(repo.demoSignIn(username.trim(), password, deviceName))
            } catch (e: BadLoginException) {
                _state.value = AccountState.SignedOut(error = SignInError.BadLogin)
            } catch (e: AccountRequestException) {
                _state.value = AccountState.SignedOut(error = e.serverMessage?.let(SignInError::Server) ?: SignInError.Network)
            } catch (e: Exception) {
                _state.value = AccountState.SignedOut(error = SignInError.Network)
            }
        }
    }

    /** Tarayıcıdan dönen bağlantı (MainActivity'nin niyetinden). */
    fun handle(link: DeepLinks.Link) {
        when (link) {
            is DeepLinks.Link.Auth -> redeem(link.code)
            is DeepLinks.Link.Return -> {
                if (_state.value is AccountState.SignedOut) {
                    // Girişin kendisi tarayıcıda reddedildi (ör. izin verilmedi).
                    _state.value = AccountState.SignedOut(error = link.error?.let(SignInError::Server))
                } else {
                    (link.error ?: link.message)?.let { _notices.tryEmit(Notice.Text(it)) }
                    // Bir kanal bağlandı ya da koptu: Ayarlar'daki satırlar yenilensin.
                    refresh()
                }
            }
        }
    }

    private fun redeem(code: String) {
        val verifier = session.pendingVerifier
        if (verifier == null) {
            // Aynı bağlantı ikinci kez geldiyse (etkinlik yeniden kuruldu) ve giriş zaten bittiyse
            // söylenecek bir şey yok; girişteyken ise giriş yarım kalmış demek.
            if (_state.value is AccountState.SignedOut) {
                _state.value = AccountState.SignedOut(error = SignInError.Expired)
            }
            return
        }
        _state.value = AccountState.SignedOut(busy = true)
        scope.launch {
            try {
                signedIn(repo.exchangeCode(code, verifier, deviceName))
            } catch (e: AccountRequestException) {
                // 400 invalid_code: kod zaten kullanılmış ya da süresi dolmuş.
                _state.value = AccountState.SignedOut(
                    error = if (e.status == 400) SignInError.Expired
                    else e.serverMessage?.let(SignInError::Server) ?: SignInError.Network
                )
            } catch (e: Exception) {
                Log.w(TAG, "code exchange failed: ${e.message}")
                _state.value = AccountState.SignedOut(error = SignInError.Network)
            } finally {
                session.pendingVerifier = null
            }
        }
    }

    private fun signedIn(result: SignedIn) {
        session.token = result.token
        apply(result.me)
    }

    // ── yoklama ───────────────────────────────────────────────────────────────────

    /** Hesabı, kanalları ve aboneliği sunucudan yeniden okur. */
    fun refresh() {
        if (session.token == null) {
            _state.value = AccountState.SignedOut()
            return
        }
        if (refreshJob?.isActive == true) return
        if (_state.value is AccountState.Unreachable) _state.value = AccountState.Checking
        refreshJob = scope.launch {
            try {
                apply(repo.me())
            } catch (e: UnauthorizedException) {
                signOutLocally()
            } catch (e: Exception) {
                Log.w(TAG, "me failed: ${e.message}")
                // Galeri ya da ödeme ekranı açıksa olduğu gibi kalıyor; yalnızca açılışta bekleniyorsa.
                if (_state.value is AccountState.Checking) _state.value = AccountState.Unreachable
            }
        }
    }

    private fun apply(me: Me) {
        settings.igUsername = me.account.igUsername.orEmpty()
        val next = AccountGate.route(me)
        val wasPaywall = _state.value is AccountState.Paywall
        _state.value = next
        // Ödenmiş ama sunucuya hiç ulaşmamış bir satın alma (uygulama ödemeden hemen sonra kapandı,
        // ağ yoktu) üç gün içinde onaylanmazsa iade ediliyor. Ödeme ekranına her girişte sessizce
        // yeniden gösteriliyor.
        if (next is AccountState.Paywall && !wasPaywall) scope.launch { restore(silent = true) }
    }

    /**
     * Ağ ara katmanı: sunucumuzdan bir 401 geldi. Anahtar hemen silinmiyor, önce /me ile soruluyor.
     *
     * NEDEN: 401 her zaman "oturumun bitti" demek değil. Medya vekili bir videoyu Meta'dan
     * alamadığında onun cevabını iletebiliyordu; bir video yüzünden kişi girişe atılıyor ve yeniden
     * Instagram'a gitmek zorunda kalıyordu. Oturumu yalnızca /me'nin 401'i bitirir.
     */
    fun onUnauthorized(token: String) {
        if (token != session.token) return
        scope.launch { verifySession() }
    }

    /** Ağ ara katmanı: galeri yolu 402 dedi; abonelik az önce bitmiş olabilir. */
    fun onSubscriptionRequired() {
        if (_state.value is AccountState.Ready) scope.launch { refresh() }
    }

    /** Ekranlardan biri oturumun bittiğini düşünüyor (bir 401): /me ile doğrulanıyor. */
    fun sessionLost() {
        verifySession()
    }

    private fun verifySession() {
        if (session.token == null) {
            _state.value = AccountState.SignedOut()
            return
        }
        if (verifyJob?.isActive == true) return
        verifyJob = scope.launch {
            try {
                apply(repo.me())
            } catch (e: UnauthorizedException) {
                signOutLocally()
            } catch (e: Exception) {
                // Ağ yok ya da sunucu cevap vermedi: oturum açık kalıyor.
                Log.w(TAG, "session check failed: ${e.message}")
            }
        }
    }

    /** Anahtar gerçekten geçersiz (ya da sunucu değişti): girişe dönülüyor. */
    fun signOutLocally() {
        session.clearToken()
        _state.value = AccountState.SignedOut()
    }

    /** Sunucudaki anahtarı iptal eder (deneyerek) ve girişe döner. */
    suspend fun logout() {
        repo.logout()
        settings.igUsername = ""
        _state.value = AccountState.SignedOut()
    }

    // ── abonelik ──────────────────────────────────────────────────────────────────

    suspend fun loadOffer(): PlayBilling.Loaded? = runCatching { billing.loadOffer() }.getOrNull()

    /**
     * [plan]'ı satın alır; bu Google hesabında süren bir Gallery aboneliği varsa onun yerine geçer
     * (plan değiştirme), yoksa kişi iki abonelik birden öderdi.
     */
    fun purchase(activity: Activity, offer: PlayBilling.TierOffer, plan: SubscriptionOffers.Shown) {
        scope.launch {
            val current = runCatching { billing.ownedSubscription() }.getOrNull()
            billing.launch(activity, offer, plan, me?.subscription?.accountTag, current)
        }
    }

    /**
     * Bu Google hesabındaki abonelikleri sunucuya yeniden gösterir. [silent] ise yalnızca
     * onaylanmamışları ve hiçbir cümle söylemeden.
     */
    suspend fun restore(silent: Boolean = false) {
        val tokens = runCatching { billing.ownedPurchaseTokens(unacknowledgedOnly = silent) }.getOrNull()
        if (tokens == null) {
            if (!silent) _notices.tryEmit(Notice.Res(R.string.paywall_store_unavailable))
            return
        }
        if (tokens.isEmpty()) {
            if (!silent) _notices.tryEmit(Notice.Res(R.string.paywall_nothing_to_restore))
            return
        }
        tokens.forEach { verify(it, silent) }
    }

    private suspend fun verify(purchaseToken: String, silent: Boolean) {
        _verifying.value = true
        try {
            val subscription = repo.verifyGooglePurchase(purchaseToken)
            val current = me ?: return
            apply(current.copy(subscription = subscription))
        } catch (e: UnauthorizedException) {
            verifySession()
        } catch (e: AccountRequestException) {
            Log.w(TAG, "purchase verify HTTP ${e.status}: ${e.serverMessage}")
            if (!silent) _notices.tryEmit(e.serverMessage?.let(Notice::Text) ?: Notice.Res(R.string.paywall_verify_failed))
        } catch (e: Exception) {
            Log.w(TAG, "purchase verify failed: ${e.message}")
            if (!silent) _notices.tryEmit(Notice.Res(R.string.paywall_verify_failed))
        } finally {
            _verifying.value = false
        }
    }

    private suspend fun onBillingEvent(event: PlayBilling.Event) {
        when (event) {
            is PlayBilling.Event.Purchased -> verify(event.purchaseToken, silent = false)
            PlayBilling.Event.Pending -> _notices.tryEmit(Notice.Res(R.string.paywall_pending))
            PlayBilling.Event.AlreadyOwned -> restore(silent = false)
            PlayBilling.Event.Cancelled -> Unit
            is PlayBilling.Event.Failed -> _notices.tryEmit(Notice.Res(R.string.paywall_failed))
        }
    }

    private companion object {
        const val TAG = "AccountSession"
    }
}
