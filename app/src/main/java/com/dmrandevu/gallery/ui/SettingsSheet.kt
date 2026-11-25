package com.dmrandevu.gallery.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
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
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.dmrandevu.gallery.R
import com.dmrandevu.gallery.ServiceLocator
import com.dmrandevu.gallery.data.PasswordChangeException
import com.dmrandevu.gallery.data.UnauthorizedException
import com.dmrandevu.gallery.media.subtitle.SubtitleStyle
import com.dmrandevu.gallery.media.watermark.Watermark
import com.dmrandevu.gallery.media.watermark.WatermarkLook
import com.dmrandevu.gallery.media.watermark.WatermarkPlacement
import com.dmrandevu.gallery.media.watermark.WatermarkStyle
import kotlinx.coroutines.launch

/** Yeni şifrenin asgari uzunluğu; sunucudaki kuralın (AdminCredentialsManager) aynısı. */
private const val MIN_PASSWORD_LENGTH = 10

/**
 * Mağaza kayıtlarındaki (Play, App Store) gizlilik politikasının aynısı.
 *
 * NEDEN SABİT, sunucu adresinden türetilmiyor: giriş ekranında sunucu adresi değiştirilebiliyor
 * (yerel deneme sunucusu gibi), ama politika her zaman şirketinki. İki mağaza da politikanın
 * uygulamanın İÇİNDEN de açılabilmesini istiyor; yoksa inceleme reddediyor.
 */
private const val PRIVACY_POLICY_URL = "https://cheto.ai/privacy"

/**
 * Ayarlar: hesap bilgisi, filigranın biçimi, şifre değiştirme, çıkış, gizlilik politikası ve sürüm.
 *
 * FİLİGRAN: açıp kapatmak videonun yanındaki düğmede kalıyor (her video için düşünülen bir şey);
 * rengi ve yeri ise bir kere seçilip unutulan bir şey olduğu için burada. Seçim ViewModel
 * üzerinden gidiyor ki arkadaki oynatıcı yeni biçimi hemen göstersin.
 *
 * NEDEN ALT SAYFA: uygulamanın başka hiçbir ayar ekranı yok, ve tek amacı videoları gezmek olan
 * bir ekranın üstüne tam sayfa bir ekran eklemek gezinmeyi bozardı. Başlıktaki dişli açıyor.
 *
 * ŞİFRE: kişi yalnızca KENDİ şifresini değiştiriyor (sunucu hangi şifre olduğunu oturumdan
 * biliyor). Başarıda alanlar boşalıyor ve şifre hiçbir yerde saklanmıyor. Bir 401, kişinin kendi
 * oturumunun bittiği anlamına geliyor ve giriş ekranına dönülüyor; "mevcut şifre yanlış" ise
 * sunucudan 400 ile geliyor ve burada metniyle görünüyor.
 *
 * ÇIKIŞ: önce sorulur, çünkü yanlışlıkla dokunulabilir ve geri dönüşü yeniden şifre girmektir.
 * [onLoggedOut] çağrıldığında oturum zaten kapanmış olur.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SettingsSheet(
    watermarkOn: Boolean,
    watermarkStyle: WatermarkStyle,
    onWatermarkStyle: (WatermarkStyle) -> Unit,
    loadPreviewFrame: suspend () -> PreviewFrame?,
    subtitlesOn: Boolean,
    subtitleStyle: SubtitleStyle,
    onSubtitleStyle: (SubtitleStyle) -> Unit,
    /** "Otomatik paylaşım" bölümü; yalnızca API paylaşımının açık olduğu hesapta verilir. */
    publishSection: (@Composable () -> Unit)? = null,
    onDismiss: () -> Unit,
    onLoggedOut: () -> Unit,
    onSessionLost: () -> Unit
) {
    val context = LocalContext.current
    val uriHandler = LocalUriHandler.current
    val scope = rememberCoroutineScope()
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    val settings = ServiceLocator.settings
    val repository = ServiceLocator.repository

    val version = remember(context) {
        runCatching {
            context.packageManager.getPackageInfo(context.packageName, 0).versionName
        }.getOrNull().orEmpty()
    }

    var changing by remember { mutableStateOf(false) }
    var current by remember { mutableStateOf("") }
    var new by remember { mutableStateOf("") }
    var repeat by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }
    var messageIsError by remember { mutableStateOf(false) }
    var confirmLogout by remember { mutableStateOf(false) }

    // Sayfa açılınca bir kez: arkadaki videonun o anki karesi. Gelene kadar önizleme düz zeminde.
    var previewFrame by remember { mutableStateOf<PreviewFrame?>(null) }
    LaunchedEffect(Unit) { previewFrame = loadPreviewFrame() }

    val mismatch = repeat.isNotEmpty() && new != repeat
    val canSubmit = !busy && current.isNotEmpty() && new.length >= MIN_PASSWORD_LENGTH && new == repeat

    val changedText = stringResource(R.string.settings_password_changed)
    val failedText = stringResource(R.string.settings_password_failed)

    fun submit() {
        busy = true
        message = null
        scope.launch {
            try {
                repository.changePassword(current, new)
                current = ""; new = ""; repeat = ""
                changing = false
                message = changedText
                messageIsError = false
            } catch (e: UnauthorizedException) {
                // Oturum bitti: şifreyi değiştirmenin anlamı kalmadı, giriş ekranına dönülüyor.
                onSessionLost()
            } catch (e: PasswordChangeException) {
                message = e.message ?: failedText
                messageIsError = true
            } catch (e: Exception) {
                // Ağ yok: şifrenin değişip değişmediği belli değil, ama değişmediğini varsaymak güvenli.
                message = failedText
                messageIsError = true
            } finally {
                busy = false
            }
        }
    }

    ModalBottomSheet(onDismissRequest = onDismiss, sheetState = sheetState) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                // Klavye açılınca alanlar ve düğme ekranda kalıyor (bkz. CaptionSheet).
                .imePadding()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 20.dp)
                .padding(bottom = 32.dp)
        ) {
            Text(
                text = stringResource(R.string.settings),
                style = MaterialTheme.typography.titleMedium,
                modifier = Modifier.padding(bottom = 12.dp)
            )

            InfoRow(stringResource(R.string.settings_user), settings.adminUsername)
            InfoRow(stringResource(R.string.settings_instagram), "@${settings.igUsername}")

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

            if (publishSection != null) {
                publishSection()
                HorizontalDivider(Modifier.padding(vertical = 16.dp))
            }

            if (!changing) {
                OutlinedButton(
                    onClick = { changing = true; message = null },
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Text(stringResource(R.string.settings_change_password))
                }
            } else {
                Text(
                    text = stringResource(R.string.settings_change_password),
                    style = MaterialTheme.typography.titleSmall
                )
                PasswordField(current, { current = it }, R.string.settings_current_password)
                PasswordField(new, { new = it }, R.string.settings_new_password)
                PasswordField(
                    value = repeat,
                    onChange = { repeat = it },
                    label = R.string.settings_repeat_password,
                    isError = mismatch
                )
                if (mismatch) {
                    Text(
                        text = stringResource(R.string.settings_password_mismatch),
                        color = MaterialTheme.colorScheme.error,
                        style = MaterialTheme.typography.bodySmall,
                        modifier = Modifier.padding(top = 4.dp)
                    )
                }
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(top = 12.dp),
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    TextButton(
                        onClick = { changing = false; current = ""; new = ""; repeat = "" },
                        enabled = !busy
                    ) {
                        Text(stringResource(R.string.cancel))
                    }
                    Button(onClick = ::submit, enabled = canSubmit, modifier = Modifier.weight(1f)) {
                        Text(stringResource(R.string.settings_change_password))
                    }
                }
            }

            message?.let {
                Text(
                    text = it,
                    color = if (messageIsError) MaterialTheme.colorScheme.error
                    else MaterialTheme.colorScheme.primary,
                    style = MaterialTheme.typography.bodyMedium,
                    modifier = Modifier.padding(top = 12.dp)
                )
            }

            HorizontalDivider(Modifier.padding(vertical = 16.dp))

            OutlinedButton(
                onClick = { confirmLogout = true },
                modifier = Modifier.fillMaxWidth()
            ) {
                Text(stringResource(R.string.logout))
            }

            TextButton(
                onClick = { uriHandler.openUri(PRIVACY_POLICY_URL) },
                modifier = Modifier.padding(top = 8.dp)
            ) {
                Text(stringResource(R.string.settings_privacy))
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
                        repository.logout()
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

@Composable
private fun PasswordField(
    value: String,
    onChange: (String) -> Unit,
    label: Int,
    isError: Boolean = false
) {
    OutlinedTextField(
        value = value,
        onValueChange = onChange,
        label = { Text(stringResource(label)) },
        singleLine = true,
        isError = isError,
        visualTransformation = PasswordVisualTransformation(),
        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = 8.dp)
    )
}
