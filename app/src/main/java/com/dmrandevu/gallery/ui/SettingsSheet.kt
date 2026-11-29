package com.dmrandevu.gallery.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.dmrandevu.gallery.R
import com.dmrandevu.gallery.ServiceLocator
import com.dmrandevu.gallery.billing.PlayBilling
import com.dmrandevu.gallery.data.AccountState
import com.dmrandevu.gallery.data.Me
import com.dmrandevu.gallery.data.PlanTier
import androidx.compose.material3.Button
import com.dmrandevu.gallery.data.SubscriptionSummary
import com.dmrandevu.gallery.data.UnauthorizedException
import com.dmrandevu.gallery.media.frame.VerticalFill
import com.dmrandevu.gallery.media.subtitle.SubtitleStyle
import com.dmrandevu.gallery.media.watermark.Watermark
import com.dmrandevu.gallery.media.watermark.WatermarkLook
import com.dmrandevu.gallery.media.watermark.WatermarkPlacement
import com.dmrandevu.gallery.media.watermark.WatermarkStyle
import kotlinx.coroutines.launch

/**
 * Ayarlar: hesap ve abonelik, kanallar (WhatsApp, Messenger), filigranın biçimi, altyazı, çıkış,
 * gizlilik politikası ve sürüm.
 *
 * FİLİGRAN: açıp kapatmak videonun yanındaki düğmede kalıyor (her video için düşünülen bir şey);
 * rengi ve yeri ise bir kere seçilip unutulan bir şey olduğu için burada. Seçim ViewModel
 * üzerinden gidiyor ki arkadaki oynatıcı yeni biçimi hemen göstersin.
 *
 * NEDEN ALT SAYFA: uygulamanın başka hiçbir ayar ekranı yok, ve tek amacı videoları gezmek olan
 * bir ekranın üstüne tam sayfa bir ekran eklemek gezinmeyi bozardı. Başlıktaki dişli açıyor.
 *
 * KANALLAR: Instagram girişle geliyor; WhatsApp ve Messenger'ı bağlamak Meta'nın kendi sayfalarında
 * (Embedded Signup, Facebook girişi) yapılıyor ve onlar bir uygulama ekranına sığmıyor. Sunucu tek
 * kullanımlık bir web oturumu açıyor, sayfa tarayıcı sekmesinde açılıyor, bitince sunucu
 * `ai.cheto.gallery://return?msg=…` ile buraya dönüyor ve satırlar yenileniyor.
 *
 * ÇIKIŞ: önce sorulur, çünkü yanlışlıkla dokunulabilir ve geri dönüşü yeniden Instagram girişidir.
 * [onLoggedOut] çağrıldığında oturum zaten kapanmış olur.
 */
@OptIn(ExperimentalMaterial3Api::class)
@androidx.annotation.OptIn(androidx.media3.common.util.UnstableApi::class)
@Composable
fun SettingsSheet(
    toaster: Toaster,
    watermarkOn: Boolean,
    watermarkStyle: WatermarkStyle,
    onWatermarkStyle: (WatermarkStyle) -> Unit,
    loadPreviewFrame: suspend () -> PreviewFrame?,
    subtitlesOn: Boolean,
    subtitleStyle: SubtitleStyle,
    onSubtitleStyle: (SubtitleStyle) -> Unit,
    verticalOn: Boolean,
    verticalFill: VerticalFill,
    onVertical: (Boolean) -> Unit,
    onVerticalFill: (VerticalFill) -> Unit,
    /** "Otomatik paylaşım" bölümü; yalnızca API paylaşımının açık olduğu hesapta verilir. */
    publishSection: (@Composable () -> Unit)? = null,
    onDismiss: () -> Unit,
    /** Plan değiştirme sayfasını o plan seçili açar (Ayarlar kapanır). */
    onUpgrade: (PlanTier) -> Unit,
    onLoggedOut: () -> Unit,
    @Suppress("UNUSED_PARAMETER") onSessionLost: () -> Unit
) {
    val context = LocalContext.current
    val uriHandler = LocalUriHandler.current
    val scope = rememberCoroutineScope()
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    val settings = ServiceLocator.settings
    val account = ServiceLocator.account

    val accountState by account.state.collectAsStateWithLifecycle()
    val me = (accountState as? AccountState.Ready)?.me
    // Sayfa her açılışta ve tarayıcıdan her dönüşte hesabı yeniden okuyor: kanal bağlama sekmesi
    // uygulamaya dönmeden kapatılmış olabilir, asistan Cheto'nun ayarlarında açılıp kapatılmış ya da
    // abonelik mağazada değişmiş olabilir.
    val lifecycleOwner = LocalLifecycleOwner.current
    DisposableEffect(lifecycleOwner) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_RESUME) account.refresh()
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose { lifecycleOwner.lifecycle.removeObserver(observer) }
    }

    val version = remember(context) {
        runCatching {
            context.packageManager.getPackageInfo(context.packageName, 0).versionName
        }.getOrNull().orEmpty()
    }

    var confirmLogout by remember { mutableStateOf(false) }

    // Sayfa açılınca bir kez: arkadaki videonun o anki karesi. Gelene kadar önizleme düz zeminde.
    var previewFrame by remember { mutableStateOf<PreviewFrame?>(null) }
    LaunchedEffect(Unit) { previewFrame = loadPreviewFrame() }

    ModalBottomSheet(onDismissRequest = onDismiss, sheetState = sheetState) {
        Box(Modifier.fillMaxWidth()) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = 20.dp)
                    .padding(bottom = 32.dp)
            ) {
                Text(
                    text = stringResource(R.string.settings),
                    style = MaterialTheme.typography.titleMedium,
                    modifier = Modifier.padding(bottom = 12.dp)
                )

                AccountSection(me = me, fallbackHandle = settings.igUsername, toaster = toaster, onUpgrade = onUpgrade)

                HorizontalDivider(Modifier.padding(vertical = 16.dp))

                ChannelsSection(me = me, toaster = toaster, onUpgrade = onUpgrade)

                HorizontalDivider(Modifier.padding(vertical = 16.dp))

                AssistantSection(me = me, toaster = toaster, onUpgrade = onUpgrade)

                HorizontalDivider(Modifier.padding(vertical = 16.dp))

                WatermarkSection(
                    handle = settings.igUsername,
                    on = watermarkOn,
                    style = watermarkStyle,
                    frame = previewFrame,
                    onStyle = onWatermarkStyle
                )

                HorizontalDivider(Modifier.padding(vertical = 16.dp))

                SubtitleSection(
                    on = subtitlesOn,
                    style = subtitleStyle,
                    frame = previewFrame,
                    onStyle = onSubtitleStyle
                )

                HorizontalDivider(Modifier.padding(vertical = 16.dp))

                VerticalExportSection(
                    on = verticalOn,
                    fill = verticalFill,
                    frame = previewFrame,
                    onToggle = onVertical,
                    onFill = onVerticalFill
                )

                HorizontalDivider(Modifier.padding(vertical = 16.dp))

                if (publishSection != null) {
                    publishSection()
                    HorizontalDivider(Modifier.padding(vertical = 16.dp))
                }

                OutlinedButton(
                    onClick = { confirmLogout = true },
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Text(stringResource(R.string.logout))
                }

                Row(Modifier.padding(top = 8.dp)) {
                    TextButton(onClick = { uriHandler.openUri(PRIVACY_POLICY_URL) }) {
                        Text(stringResource(R.string.settings_privacy))
                    }
                    TextButton(onClick = { uriHandler.openUri(TERMS_OF_USE_URL) }) {
                        Text(stringResource(R.string.terms_of_use))
                    }
                }

                if (version.isNotEmpty()) {
                    Text(
                        text = "${stringResource(R.string.settings_version)} $version",
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.padding(top = 16.dp)
                    )
                }
            }
            ToastHost(toaster)
        }
    }

    if (confirmLogout) {
        AlertDialog(
            onDismissRequest = { confirmLogout = false },
            title = { Text(stringResource(R.string.settings_logout_title)) },
            text = { Text(stringResource(R.string.settings_logout_body)) },
            confirmButton = {
                TextButton(onClick = {
                    confirmLogout = false
                    scope.launch {
                        account.logout()
                        onLoggedOut()
                    }
                }) {
                    Text(stringResource(R.string.logout))
                }
            },
            dismissButton = {
                TextButton(onClick = { confirmLogout = false }) {
                    Text(stringResource(R.string.cancel))
                }
            }
        )
    }
}

/**
 * Instagram hesabı ve aboneliğin özeti. Play'de alınmışsa "Aboneliği yönet" Play'in abonelik
 * sayfasını açıyor (iptal orada); iPhone'da alınmışsa yalnızca nerede yönetildiği yazıyor.
 */
@Composable
private fun AccountSection(me: Me?, fallbackHandle: String, toaster: Toaster, onUpgrade: (PlanTier) -> Unit) {
    val context = LocalContext.current
    val uriHandler = LocalUriHandler.current
    val handle = me?.account?.igUsername ?: fallbackHandle

    Text(stringResource(R.string.settings_account), style = MaterialTheme.typography.titleSmall)
    if (handle.isNotBlank()) InfoRow(stringResource(R.string.settings_instagram), "@$handle")

    val subscription = me?.subscription ?: return
    val tier = PlanTier.of(subscription.tier)
    InfoRow(stringResource(R.string.settings_subscription), tier?.let { stringResource(it.title) } ?: "")
    Text(
        text = subscriptionText(SubscriptionSummary.of(subscription)),
        style = MaterialTheme.typography.bodyMedium,
        modifier = Modifier.padding(bottom = 4.dp)
    )
    subscription.quota?.let { quota ->
        Text(
            text = stringResource(R.string.subscription_quota, quota.used, quota.limit),
            style = MaterialTheme.typography.bodySmall,
            color = if (quota.reached) MaterialTheme.colorScheme.error else MaterialTheme.colorScheme.onSurfaceVariant
        )
    }
    if (PlanTier.canBuyHere(subscription, platform = "google")) {
        Button(
            onClick = { onUpgrade(if (tier == PlanTier.IG) PlanTier.CHANNELS else tier ?: PlanTier.CHANNELS) },
            modifier = Modifier
                .fillMaxWidth()
                .padding(top = 8.dp)
        ) { Text(stringResource(R.string.plan_change)) }
    }
    when (subscription.platform) {
        "google" -> OutlinedButton(
            onClick = {
                runCatching { uriHandler.openUri(PlayBilling.manageUrl(context.packageName)) }
                    .onFailure { toaster.show(R.string.paywall_store_unavailable) }
            },
            modifier = Modifier
                .fillMaxWidth()
                .padding(top = 8.dp)
        ) { Text(stringResource(R.string.subscription_manage)) }

        "apple" -> Text(
            text = stringResource(R.string.subscription_manage_apple),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant
        )
    }
}

@Composable
private fun subscriptionText(summary: SubscriptionSummary): String = when (summary) {
    SubscriptionSummary.Managed -> stringResource(R.string.subscription_managed)
    SubscriptionSummary.Demo -> stringResource(R.string.subscription_demo)
    is SubscriptionSummary.Trial -> stringResource(
        if (summary.renews) R.string.subscription_trial_renews else R.string.subscription_trial_ends,
        formatDate(summary.endsAt)
    )
    is SubscriptionSummary.Renews -> stringResource(R.string.subscription_renews, formatDate(summary.at))
    is SubscriptionSummary.Ends -> stringResource(R.string.subscription_ends, formatDate(summary.at))
    is SubscriptionSummary.PaymentIssue -> stringResource(R.string.subscription_payment_issue)
    SubscriptionSummary.Inactive -> stringResource(R.string.subscription_inactive)
}

/** Bağlama sayfalarına giden yollar; sunucu yalnızca bunlara web oturumu açıyor (WEB_PATHS). */
private const val CONNECT_INSTAGRAM = "/portal/connect/instagram"
private const val CONNECT_WHATSAPP = "/portal/connect/whatsapp"
private const val CONNECT_MESSENGER = "/portal/connect/messenger"
private const val ASSISTANT_SETTINGS = "/portal/settings"

@androidx.annotation.OptIn(androidx.media3.common.util.UnstableApi::class)
@Composable
private fun ChannelsSection(me: Me?, toaster: Toaster, onUpgrade: (PlanTier) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var opening by remember { mutableStateOf<String?>(null) }

    fun connect(path: String) {
        if (opening != null) return
        opening = path
        scope.launch {
            try {
                val url = ServiceLocator.repository.webSession(path)
                if (!openInBrowser(context, url)) toaster.show(R.string.channel_open_failed, long = true)
            } catch (e: UnauthorizedException) {
                // Ağ ara katmanı anahtarı zaten sildi; ekran girişe dönüyor.
            } catch (e: Exception) {
                toaster.show(R.string.channel_open_failed, long = true)
            } finally {
                opening = null
            }
        }
    }

    Text(stringResource(R.string.settings_channels), style = MaterialTheme.typography.titleSmall)
    Text(
        text = stringResource(R.string.settings_channels_hint),
        style = MaterialTheme.typography.bodySmall,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        modifier = Modifier.padding(top = 4.dp, bottom = 8.dp)
    )
    val channels = me?.channels ?: return
    val tier = PlanTier.of(me.subscription.tier) ?: PlanTier.CHANNELS
    ChannelRow(R.string.channel_instagram, channels.ig, busy = opening == CONNECT_INSTAGRAM) { connect(CONNECT_INSTAGRAM) }
    // Instagram planında WhatsApp ve Messenger kilitli: bağlamak yerine plan yükseltme.
    if (tier.allows("whatsapp")) {
        ChannelRow(R.string.channel_whatsapp, channels.wa, busy = opening == CONNECT_WHATSAPP) { connect(CONNECT_WHATSAPP) }
        ChannelRow(R.string.channel_facebook, channels.fb, busy = opening == CONNECT_MESSENGER) { connect(CONNECT_MESSENGER) }
    } else {
        LockedChannelRow(R.string.channel_whatsapp) { onUpgrade(PlanTier.CHANNELS) }
        LockedChannelRow(R.string.channel_facebook) { onUpgrade(PlanTier.CHANNELS) }
    }
}

@Composable
private fun LockedChannelRow(name: Int, onUpgrade: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .height(48.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column {
            Text(stringResource(name), style = MaterialTheme.typography.bodyLarge)
            Text(
                stringResource(R.string.channel_locked),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
        }
        TextButton(onClick = onUpgrade) { Text(stringResource(R.string.channel_upgrade)) }
    }
}

/**
 * Cheto asistanı: açık mı kapalı mı. Açmak için ya Cheto Profesyonel'e geçiliyor (planda yoksa) ya
 * da asistan Cheto'nun ayarlarında kuruluyor (tarayıcıda, sunucu yalnızca Profesyonel'e açıyor).
 */
@androidx.annotation.OptIn(androidx.media3.common.util.UnstableApi::class)
@Composable
private fun AssistantSection(me: Me?, toaster: Toaster, onUpgrade: (PlanTier) -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var opening by remember { mutableStateOf(false) }
    val assistant = me?.assistant ?: return

    fun openSettings() {
        if (opening) return
        opening = true
        scope.launch {
            try {
                val url = ServiceLocator.repository.webSession(ASSISTANT_SETTINGS)
                if (!openInBrowser(context, url)) toaster.show(R.string.channel_open_failed, long = true)
            } catch (e: UnauthorizedException) {
                // Ağ ara katmanı anahtarı zaten sildi; ekran girişe dönüyor.
            } catch (e: Exception) {
                toaster.show(R.string.channel_open_failed, long = true)
            } finally {
                opening = false
            }
        }
    }

    Row(
        modifier = Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(stringResource(R.string.assistant_title), style = MaterialTheme.typography.titleSmall)
        Text(
            text = stringResource(if (assistant.enabled) R.string.assistant_on else R.string.assistant_off),
            color = if (assistant.enabled) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
            style = MaterialTheme.typography.bodyLarge
        )
    }
    Text(
        text = stringResource(if (assistant.included) R.string.assistant_hint_setup else R.string.assistant_hint_locked),
        style = MaterialTheme.typography.bodySmall,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        modifier = Modifier.padding(top = 4.dp, bottom = 8.dp)
    )
    when {
        !assistant.included -> Button(
            onClick = { onUpgrade(PlanTier.PRO) },
            modifier = Modifier.fillMaxWidth()
        ) { Text(stringResource(R.string.assistant_upgrade)) }

        else -> OutlinedButton(
            onClick = ::openSettings,
            enabled = !opening,
            modifier = Modifier.fillMaxWidth()
        ) {
            Text(stringResource(if (assistant.enabled) R.string.assistant_settings else R.string.assistant_setup))
        }
    }
}

@Composable
private fun ChannelRow(name: Int, status: String, busy: Boolean, onConnect: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .height(48.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(stringResource(name), style = MaterialTheme.typography.bodyLarge)
        when {
            status == "connected" -> Row(verticalAlignment = Alignment.CenterVertically) {
                Icon(
                    imageVector = Icons.Filled.CheckCircle,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.primary,
                    modifier = Modifier.size(18.dp)
                )
                Text(
                    text = stringResource(R.string.channel_connected),
                    color = MaterialTheme.colorScheme.primary,
                    modifier = Modifier.padding(start = 6.dp)
                )
            }

            busy -> CircularProgressIndicator(strokeWidth = 2.dp, modifier = Modifier.size(20.dp))

            else -> TextButton(onClick = onConnect) {
                Text(
                    stringResource(if (status == "expired") R.string.channel_reconnect else R.string.channel_connect)
                )
            }
        }
    }
}

/**
 * Filigranın önizlemesi, rengi (2×2 örnek) ve yeri (üçlü seçici).
 *
 * NEDEN ÖNİZLEME: sayfa videonun üstünü kapatıyor, örnekler de yalnızca rengi gösteriyor; yerin
 * ve boyun nasıl durduğu ancak bir video karesinin üstünde görülüyor. Seçim değiştikçe önizleme
 * de değişiyor.
 *
 * Örnekler hesabın gerçek adıyla, koyudan açığa geçen bir zemin üstünde çiziliyor: gölgeli beyaz
 * düz koyu bir zeminde hep iyi görünür, asıl soru açık bir gökyüzünde okunup okunmadığı.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun WatermarkSection(
    handle: String,
    on: Boolean,
    style: WatermarkStyle,
    frame: PreviewFrame?,
    onStyle: (WatermarkStyle) -> Unit
) {
    val label = Watermark(handle).label
    Text(
        text = stringResource(R.string.settings_watermark),
        style = MaterialTheme.typography.titleSmall
    )
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = 10.dp),
        contentAlignment = Alignment.Center
    ) {
        WatermarkPreview(
            watermark = Watermark(handle, style),
            frame = frame,
            modifier = Modifier.fillMaxWidth(if (frame.isLandscape) 1f else 0.5f)
        )
    }
    Text(
        text = stringResource(R.string.settings_watermark_look),
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        style = MaterialTheme.typography.bodyMedium,
        modifier = Modifier.padding(top = 8.dp, bottom = 6.dp)
    )
    WatermarkLook.entries.chunked(2).forEach { row ->
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(bottom = 8.dp),
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            row.forEach { look ->
                LookSwatch(
                    look = look,
                    label = label,
                    selected = look == style.look,
                    onClick = { onStyle(style.copy(look = look)) },
                    modifier = Modifier.weight(1f)
                )
            }
        }
    }

    Text(
        text = stringResource(R.string.settings_watermark_placement),
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        style = MaterialTheme.typography.bodyMedium,
        modifier = Modifier.padding(top = 4.dp, bottom = 6.dp)
    )
    val placements = WatermarkPlacement.entries
    SingleChoiceSegmentedButtonRow(modifier = Modifier.fillMaxWidth()) {
        placements.forEachIndexed { index, placement ->
            SegmentedButton(
                selected = placement == style.placement,
                onClick = { onStyle(style.copy(placement = placement)) },
                shape = SegmentedButtonDefaults.itemShape(index, placements.size)
            ) {
                Text(stringResource(placement.title), maxLines = 1)
            }
        }
    }

    Text(
        text = stringResource(
            if (on) R.string.settings_watermark_hint_on else R.string.settings_watermark_hint_off
        ),
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        style = MaterialTheme.typography.bodySmall,
        modifier = Modifier.padding(top = 8.dp)
    )
}

/**
 * Altyazının biçimi: önizleme ve üçlü seçici. Açıp kapatmak, filigran gibi, videonun yanındaki
 * düğmede.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun SubtitleSection(
    on: Boolean,
    style: SubtitleStyle,
    frame: PreviewFrame?,
    onStyle: (SubtitleStyle) -> Unit
) {
    Text(
        text = stringResource(R.string.settings_subtitles),
        style = MaterialTheme.typography.titleSmall
    )
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = 10.dp, bottom = 10.dp),
        contentAlignment = Alignment.Center
    ) {
        SubtitlePreview(
            style = style,
            sample = stringResource(R.string.subtitle_sample),
            frame = frame,
            modifier = Modifier.fillMaxWidth(if (frame.isLandscape) 1f else 0.5f)
        )
    }
    val styles = SubtitleStyle.entries
    SingleChoiceSegmentedButtonRow(modifier = Modifier.fillMaxWidth()) {
        styles.forEachIndexed { index, option ->
            SegmentedButton(
                selected = option == style,
                onClick = { onStyle(option) },
                shape = SegmentedButtonDefaults.itemShape(index, styles.size)
            ) {
                Text(stringResource(option.title), maxLines = 1)
            }
        }
    }
    Text(
        text = stringResource(
            if (on) R.string.settings_subtitles_hint_on else R.string.settings_subtitles_hint_off
        ),
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        style = MaterialTheme.typography.bodySmall,
        modifier = Modifier.padding(top = 8.dp)
    )
}

private val SubtitleStyle.title: Int
    get() = when (this) {
        SubtitleStyle.CLASSIC -> R.string.subtitle_style_classic
        SubtitleStyle.BOXED -> R.string.subtitle_style_boxed
        SubtitleStyle.WORDS -> R.string.subtitle_style_words
    }

@Composable
private fun LookSwatch(
    look: WatermarkLook,
    label: String,
    selected: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier
) {
    val shape = RoundedCornerShape(10.dp)
    Column(
        modifier = modifier
            .clip(shape)
            .border(
                width = if (selected) 2.dp else 1.dp,
                color = if (selected) MaterialTheme.colorScheme.primary
                else MaterialTheme.colorScheme.outlineVariant,
                shape = shape
            )
            .selectable(selected = selected, role = Role.RadioButton, onClick = onClick)
    ) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(56.dp)
                .background(Brush.horizontalGradient(listOf(Color(0xFF2E3A46), Color(0xFFC9D3DA)))),
            contentAlignment = Alignment.Center
        ) {
            val band = look.band
            Text(
                text = label,
                color = Color(look.text),
                fontWeight = FontWeight.SemiBold,
                fontSize = 13.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                style = if (look.shadow) {
                    TextStyle(shadow = Shadow(Color(0xCC000000), Offset(0f, 2f), blurRadius = 4f))
                } else {
                    TextStyle.Default
                },
                modifier = Modifier
                    .padding(horizontal = 8.dp)
                    .alpha(look.opacity)
                    .then(
                        if (band != null) {
                            Modifier.background(Color(band), RoundedCornerShape(4.dp))
                        } else {
                            Modifier
                        }
                    )
                    .padding(horizontal = 6.dp, vertical = 2.dp)
            )
        }
        Text(
            text = stringResource(look.title),
            style = MaterialTheme.typography.bodySmall,
            modifier = Modifier
                .fillMaxWidth()
                .padding(vertical = 6.dp),
            textAlign = TextAlign.Center
        )
    }
}

private val WatermarkLook.title: Int
    get() = when (this) {
        WatermarkLook.DARK -> R.string.watermark_look_dark
        WatermarkLook.YELLOW -> R.string.watermark_look_yellow
        WatermarkLook.LIGHT -> R.string.watermark_look_light
        WatermarkLook.SHADOW -> R.string.watermark_look_shadow
    }

private val WatermarkPlacement.title: Int
    get() = when (this) {
        WatermarkPlacement.WANDER -> R.string.watermark_placement_wander
        WatermarkPlacement.TOP -> R.string.watermark_placement_top
        WatermarkPlacement.CENTER -> R.string.watermark_placement_center
    }

@Composable
private fun InfoRow(label: String, value: String) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 4.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(label, color = MaterialTheme.colorScheme.onSurfaceVariant)
        Text(value, style = MaterialTheme.typography.bodyLarge)
    }
}
