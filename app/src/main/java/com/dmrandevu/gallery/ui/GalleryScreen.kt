package com.dmrandevu.gallery.ui

import androidx.activity.ComponentActivity
import android.content.ContextWrapper
import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.ui.unit.dp
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.Icons
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.pager.VerticalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import com.dmrandevu.gallery.R
import com.dmrandevu.gallery.ServiceLocator
import com.dmrandevu.gallery.data.AccountSession
import com.dmrandevu.gallery.data.AccountState
import com.dmrandevu.gallery.data.PlanTier
import androidx.compose.material3.Button
import androidx.compose.ui.text.style.TextAlign
import com.dmrandevu.gallery.player.PlaybackFailure
import com.dmrandevu.gallery.player.PlayerManager

private class GalleryViewModelFactory(private val igId: String) : ViewModelProvider.Factory {
    @Suppress("UNCHECKED_CAST")
    override fun <T : ViewModel> create(modelClass: Class<T>): T = GalleryViewModel(igId) as T
}

@Composable
fun GalleryScreen(
    igId: String,
    onSessionLost: () -> Unit,
    // ANAHTAR HESAP: anahtarsız çağrıldığında örnek etkinliğin deposunda kalıyor ve çıkıştan sonra
    // BAŞKA bir hesapla girildiğinde aynı örnek geri geliyordu. Kurucuya verilen igId bir daha
    // okunmadığı için yeni kullanıcı eski hesabın galerisini yüklemeye çalışırdı.
    viewModel: GalleryViewModel = viewModel(key = igId, factory = GalleryViewModelFactory(igId))
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val toaster = remember(context) { Toaster(context.resources) }
    val loading by viewModel.loading.collectAsStateWithLifecycle()
    val hasMore by viewModel.hasMore.collectAsStateWithLifecycle()

    // SAYFA SAYISI ARTIK VİDEO SAYISI: akış düzleşti (her sayfa bir video),
    // çünkü yatay eksen karara ayrıldı (sağa at = ihbar, sola at = ihlal değil).
    //
    // ARTI BİR: son videodan sonra "hepsini gördün" sayfası. Olmadığında akış son
    // videoda duruyordu ve operatör bitip bitmediğini anlamak için boşuna kaydırıyordu.
    val pagerState = rememberPagerState(pageCount = { viewModel.feed.size + 1 })
    viewModel.currentPageProvider = { pagerState.currentPage }
    viewModel.keepCurrentPage = pagerState::requestScrollToPage

    // Gezilen hesabı ViewModel'e bildiriyoruz.
    //
    // NEDEN KURUCUYA VERİLEN [igId] YETMİYOR: `viewModel()` anahtarsız
    // çağrıldığı için örnek etkinliğin deposunda kalıyor. Oturum kaybından
    // sonra BAŞKA bir hesapla girildiğinde aynı örnek geri dönüyor ve kurucusu
    // bir daha çalışmıyor — ihbar düğmesinin görünürlüğü ile eldeki işaretler
    // o hâlde eski hesabın kararı olurdu.
    LaunchedEffect(igId, viewModel) { viewModel.onAccountShown(igId) }

    // Tanıtım kurulum başına bir kez. Karar AÇILIŞTA bir kez okunuyor: her yeniden
    // birleşimde ayarları okumak, "Anladım"a basıldıktan sonra aynı karede bayrağın
    // yazılmasıyla okunması arasında yarış açardı.
    val tag = TOUR_REVISION
    var showTour by rememberSaveable(tag) {
        mutableStateOf(ServiceLocator.settings.tourShownBuild != tag)
    }

    val playerManager = remember {
        PlayerManager(
            context = context.applicationContext,
            okHttpClient = ServiceLocator.client,
            onError = { url, failure ->
                if (failure == PlaybackFailure.SESSION_LOST) viewModel.reportSessionLost()
                else viewModel.reportPlaybackFailure(url, failure)
            }
        )
    }
    DisposableEffect(Unit) {
        onDispose { playerManager.release() }
    }

    // Leaving the app settles the pending deletion — otherwise a swipe followed by a home
    // press would silently keep the conversation the user meant to discard. Coming back after
    // a long absence reads the feed again (see isFeedStale).
    val lifecycleOwner = LocalLifecycleOwner.current
    DisposableEffect(lifecycleOwner) {
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_STOP -> {
                    viewModel.onLeftForeground()
                    playerManager.pauseAll()
                }
                Lifecycle.Event.ON_START -> viewModel.onReturnedToForeground()
                else -> Unit
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose { lifecycleOwner.lifecycle.removeObserver(observer) }
    }

    LaunchedEffect(pagerState, viewModel) {
        snapshotFlow { pagerState.settledPage }.collect { viewModel.onPageSettled(it) }
    }

    // Preview the watermark on the players themselves, so what plays here is what gets exported.
    val watermark by viewModel.watermark.collectAsStateWithLifecycle()
    val watermarkStyle by viewModel.watermarkStyle.collectAsStateWithLifecycle()
    val subtitles by viewModel.subtitles.collectAsStateWithLifecycle()
    val subtitleStyle by viewModel.subtitleStyle.collectAsStateWithLifecycle()
    val exportVertical by viewModel.exportVertical.collectAsStateWithLifecycle()
    val verticalFill by viewModel.verticalFill.collectAsStateWithLifecycle()
    LaunchedEffect(watermark, watermarkStyle, playerManager) {
        playerManager.setWatermark(viewModel.activeWatermark())
    }

    // Plan değişince (Ayarlar'dan ya da ödeme sayfasından) akış yeniden okunuyor: Instagram
    // planında gizlenen kanallar ve hakkı aşan videolar artık geliyor.
    val accountState by ServiceLocator.account.state.collectAsStateWithLifecycle()
    val me = (accountState as? AccountState.Ready)?.me
    val tier = me?.subscription?.tier
    var shownTier by remember { mutableStateOf(tier) }
    LaunchedEffect(tier) {
        if (tier != shownTier) {
            shownTier = tier
            viewModel.onPlanChanged()
        }
    }

    // Hesaptan gelen cümleler: tarayıcıdan dönen kanal bağlama sonucu ("WhatsApp bağlandı").
    LaunchedEffect(Unit) {
        ServiceLocator.account.notices.collect { notice ->
            when (notice) {
                is AccountSession.Notice.Res -> toaster.show(notice.id, long = true)
                is AccountSession.Notice.Text -> toaster.show(notice.text, long = true)
            }
        }
    }

    LaunchedEffect(viewModel) {
        viewModel.events.collect { event ->
            when (event) {
                GalleryEvent.SessionLost -> onSessionLost()

                is GalleryEvent.Toast -> toaster.show(event.messageRes)

                // Sunucunun KENDİ cümlesi. Karar verilir verilmez kart uçtuğu
                // için, cevabı gösterecek bir düğme yüzeyi kalmıyor.
                is GalleryEvent.ToastText -> toaster.show(event.text, long = true)

                is GalleryEvent.ToastFormat -> toaster.show(
                    context.getString(event.messageRes, *event.args.toTypedArray()),
                    long = true
                )
            }
        }
    }

    Scaffold(containerColor = Color.Black) { padding ->
        Box(
            Modifier
                .fillMaxSize()
                .background(Color.Black)
        ) {
            when {
                loading && viewModel.items.isEmpty() ->
                    CircularProgressIndicator(Modifier.align(Alignment.Center))

                viewModel.items.isEmpty() && viewModel.quotaReached ->
                    QuotaReached(
                        onUpgrade = { viewModel.upgradeTier = PlanTier.CHANNELS },
                        modifier = Modifier.align(Alignment.Center)
                    )

                viewModel.items.isEmpty() ->
                    Column(
                        modifier = Modifier.align(Alignment.Center),
                        horizontalAlignment = Alignment.CenterHorizontally
                    ) {
                        Text(
                            text = stringResource(R.string.empty_gallery),
                            color = Color.White,
                            style = MaterialTheme.typography.bodyLarge
                        )
                    }

                else -> VerticalPager(
                    state = pagerState,
                    // Anahtar SAYFA kimliği ("konuşma#sıra"): sıra numarası
                    // kullanmak, bir konuşma silindiğinde sayfaların altından
                    // kayması demekti.
                    //
                    // Son sayfanın anahtarı SIRASI: yeni müşteriler yüklenince o sıraya
                    // ilk yeni video oturuyor ve operatör onu görüyor. Sabit bir "son"
                    // anahtarı olsaydı sayfalayıcı onu izleyip yeni videoların hepsinin
                    // üstünden atlardı.
                    key = { index -> viewModel.feed.getOrNull(index)?.id ?: index },
                    beyondViewportPageCount = 1,
                    modifier = Modifier.fillMaxSize()
                ) { page ->
                    val feedPage = viewModel.feed.getOrNull(page)
                    val conversation = feedPage?.let { p ->
                        viewModel.items.firstOrNull { it.key == p.conversationKey }
                    }
                    if (page >= viewModel.feed.size) {
                        EndOfFeedPage(
                            isActivePage = pagerState.settledPage == page,
                            stillLoading = loading || hasMore,
                            quotaReached = viewModel.quotaReached,
                            onUpgrade = { viewModel.upgradeTier = PlanTier.CHANNELS },
                            playerManager = playerManager,
                            onNeedMore = { viewModel.loadMore() },
                            modifier = Modifier.padding(padding)
                        )
                    } else if (feedPage != null && conversation != null) {
                        VideoPage(
                            conversation = conversation,
                            page = feedPage,
                            isActivePage = pagerState.settledPage == page,
                            isNextPage = pagerState.settledPage + 1 == page,
                            playerManager = playerManager,
                            viewModel = viewModel,
                            // Karar verildikten sonra bir sonraki videoya:
                            // kart uçuyor ve akış ilerliyor. Son videodan sonra
                            // "hepsini gördün" sayfasına.
                            onAdvance = {
                                val next = page + 1
                                if (next < pagerState.pageCount) {
                                    scope.launch { pagerState.animateScrollToPage(next) }
                                }
                            },
                            toaster = toaster,
                            modifier = Modifier.padding(padding)
                        )
                    }
                }
            }

            // ─── AYARLAR DÜĞMESİ ────────────────────────────────────────────
            //
            // SAYFANIN İÇİNDE DEĞİL, akışın üstünde: boş bir galeride ve "hepsini gördün"
            // sayfasında da durmalı, yoksa videosu olmayan bir hesaptan çıkış yolu kalmazdı.
            // Sağ üstte, sıradaki müşteri sayısının yanında (o sayı bu düğmeye yer bırakıyor).
            IconButton(
                onClick = { viewModel.settingsOpen = true },
                modifier = Modifier
                    .align(Alignment.TopEnd)
                    .padding(padding)
                    .padding(top = 4.dp, end = 4.dp)
            ) {
                Icon(
                    imageVector = Icons.Filled.Settings,
                    contentDescription = stringResource(R.string.settings),
                    tint = Color.White.copy(alpha = 0.8f)
                )
            }

            // ─── AKIŞ TANITIMI ──────────────────────────────────────────────
            //
            // BURADA, sayfanın içinde değil: VerticalPager'ın içeriği her sayfa için
            // yeniden kuruluyor ve orada duran bir tanıtım her videoda bir kez
            // çizilirdi. Kutunun SON çocuğu olduğu için akışın tamamının üstünde.
            //
            // AKIŞ GELDİKTEN SONRA: boş bir ekranın üstünde hareketleri anlatmak,
            // anlatılan şeyin arkasında hiçbir şey yokken anlatmak olurdu. Bir de
            // ihbar hesabı olup olmadığı ancak hesap yüklendikten sonra belli.
            if (showTour && viewModel.items.isNotEmpty()) {
                OrientationOverlay(
                    ihbarEnabled = viewModel.ihbarEnabled,
                    onDismiss = {
                        ServiceLocator.settings.tourShownBuild = tag
                        showTour = false
                    }
                )
            }

            // Bildirimler akışın ve tanıtımın üstünde (InAppToast.kt). Ayarlar kendi penceresinde
            // açıldığı için onun üstüne çıkmıyor; kanal bağlama sonucu orada da gösterilsin diye
            // sayfa aynı [toaster]'ı kendi içinde bir kez daha çiziyor.
            ToastHost(toaster, Modifier.padding(padding))

            if (viewModel.settingsOpen) {
                SettingsSheet(
                    toaster = toaster,
                    watermarkOn = watermark,
                    watermarkStyle = watermarkStyle,
                    onWatermarkStyle = viewModel::setWatermarkStyle,
                    loadPreviewFrame = {
                        playerManager.visibleVideo()?.let { grabPreviewFrame(it.url, it.positionMs) }
                    },
                    subtitlesOn = subtitles,
                    subtitleStyle = subtitleStyle,
                    onSubtitleStyle = viewModel::setSubtitleStyle,
                    verticalOn = exportVertical,
                    verticalFill = verticalFill,
                    onVertical = viewModel::setExportVertical,
                    onVerticalFill = viewModel::setVerticalFill,
                    publishSection = viewModel.publishState?.takeIf { it.enabled }?.let { state ->
                        {
                            PublishSection(
                                state = state,
                                buttonShown = viewModel.publishButtonShown,
                                onButtonShown = viewModel::setPublishButton,
                                onSave = viewModel::savePublishWindow,
                                onRemove = viewModel::removeFromPublishQueue,
                                onUpdateCaption = viewModel::updatePublishCaption,
                                onRefresh = viewModel::refreshPublish,
                                onSessionLost = {
                                    viewModel.settingsOpen = false
                                    viewModel.reportSessionLost()
                                }
                            )
                        }
                    },
                    onDismiss = { viewModel.settingsOpen = false },
                    onUpgrade = { wanted ->
                        viewModel.settingsOpen = false
                        viewModel.upgradeTier = wanted
                    },
                    onLoggedOut = {
                        viewModel.settingsOpen = false
                        // Çıkıştan sonra önceki kişiden hiçbir şey kalmasın: yüklenmiş konuşmalar,
                        // bekleyen kararlar, işaretler. Giriş ekranının ViewModel'i de yeniden kurulur.
                        context.findActivity()?.viewModelStore?.clear()
                        onSessionLost()
                    },
                    onSessionLost = {
                        viewModel.settingsOpen = false
                        viewModel.reportSessionLost()
                    }
                )
            }

            val upgrade = viewModel.upgradeTier
            if (upgrade != null && me != null) {
                UpgradeSheet(
                    me = me,
                    account = ServiceLocator.account,
                    initialTier = upgrade,
                    toaster = toaster,
                    onDismiss = { viewModel.upgradeTier = null }
                )
            }
        }
    }
}

/** Compose'un bağlamından etkinliği bulur (bağlam sarmalayıcılarla iç içe olabilir). */
private fun Context.findActivity(): ComponentActivity? {
    var c: Context? = this
    while (c is ContextWrapper) {
        if (c is ComponentActivity) return c
        c = c.baseContext
    }
    return null
}

/**
 * The page after the last video.
 *
 * While the server may still have more customers it only shows a spinner, and keeps asking for
 * them. Saying "all seen" and then having new videos appear under it would be wrong. When new
 * videos arrive, this index becomes the first of them and this page is gone. When nothing more
 * is coming, it says so.
 *
 * It keeps asking rather than asking once because a batch can arrive with nothing new in it
 * (customers the app already holds) while the server still says there is more. A single request
 * would then leave the spinner up for good. [GalleryViewModel.loadMore] ignores calls while one
 * is in flight, so repeating it is harmless.
 *
 * Pauses every player on arrival. No video page is active here, so none of them would pause
 * itself, and the last video would keep playing behind this page.
 */
@Composable
private fun EndOfFeedPage(
    isActivePage: Boolean,
    stillLoading: Boolean,
    quotaReached: Boolean,
    onUpgrade: () -> Unit,
    playerManager: PlayerManager,
    onNeedMore: () -> Unit,
    modifier: Modifier = Modifier
) {
    LaunchedEffect(isActivePage) {
        if (isActivePage) playerManager.pauseAll()
    }
    LaunchedEffect(isActivePage, stillLoading) {
        while (isActivePage && stillLoading) {
            onNeedMore()
            delay(MORE_RETRY_MS)
        }
    }
    Box(modifier = modifier.fillMaxSize().background(Color.Black)) {
        if (stillLoading) {
            CircularProgressIndicator(Modifier.align(Alignment.Center))
        } else if (quotaReached) {
            QuotaReached(onUpgrade = onUpgrade, modifier = Modifier.align(Alignment.Center))
        } else {
            Column(
                modifier = Modifier.align(Alignment.Center).padding(horizontal = 32.dp),
                horizontalAlignment = Alignment.CenterHorizontally
            ) {
                Icon(
                    imageVector = Icons.Filled.CheckCircle,
                    contentDescription = null,
                    tint = Color.White.copy(alpha = 0.85f),
                    modifier = Modifier.size(64.dp)
                )
                Spacer(Modifier.height(16.dp))
                Text(
                    text = stringResource(R.string.all_seen),
                    color = Color.White,
                    style = MaterialTheme.typography.headlineSmall
                )
                Spacer(Modifier.height(6.dp))
                Text(
                    text = stringResource(R.string.end_of_feed),
                    color = Color.White.copy(alpha = 0.6f),
                    style = MaterialTheme.typography.bodyMedium
                )
            }
        }
    }
}

/**
 * Instagram planının bu ayki video hakkı doldu: yeni videolar sunucuda bekliyor, gösterilmiyor.
 * Hak gelecek ay yenileniyor; hemen görmek için Tüm kanallar planı.
 */
@Composable
private fun QuotaReached(onUpgrade: () -> Unit, modifier: Modifier = Modifier) {
    val limit = (ServiceLocator.account.me?.subscription?.quota?.limit) ?: 100
    Column(
        modifier = modifier.padding(horizontal = 32.dp),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Text(
            text = stringResource(R.string.quota_reached_title),
            color = Color.White,
            style = MaterialTheme.typography.headlineSmall,
            textAlign = TextAlign.Center
        )
        Spacer(Modifier.height(8.dp))
        Text(
            text = stringResource(R.string.quota_reached_body, limit),
            color = Color.White.copy(alpha = 0.7f),
            style = MaterialTheme.typography.bodyMedium,
            textAlign = TextAlign.Center
        )
        Spacer(Modifier.height(20.dp))
        Button(onClick = onUpgrade) { Text(stringResource(R.string.plan_upgrade)) }
    }
}

/** How often the end page asks again while the server still says there is more. */
private const val MORE_RETRY_MS = 1_500L
