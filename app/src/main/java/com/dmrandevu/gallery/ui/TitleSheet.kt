package com.dmrandevu.gallery.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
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
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import com.dmrandevu.gallery.R
import com.dmrandevu.gallery.media.frame.VerticalFill
import com.dmrandevu.gallery.media.frame.VerticalFrame
import com.dmrandevu.gallery.media.title.TitleMotion
import com.dmrandevu.gallery.media.title.TitlePosition
import com.dmrandevu.gallery.media.title.TitleRenderer
import com.dmrandevu.gallery.media.title.TitleStyle
import com.dmrandevu.gallery.media.title.TitleText
import com.dmrandevu.gallery.media.title.VideoTitle
import com.dmrandevu.gallery.media.title.titleStage
import com.dmrandevu.gallery.media.watermark.Watermark
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * Videoya başlık yazma sayfası: metin, dört biçim ve seçilenin videonun bir karesi üstünde
 * döngüyle oynayan önizlemesi.
 *
 * NEDEN AYARLAR'DA DEĞİL (filigranın ve altyazının biçimi gibi): başlık her videoda başka; ne
 * yazıldığına göre biçim de değişiyor. Biçim yine de saklanıyor, bir sonraki başlıkta seçili
 * geliyor.
 *
 * [existing] bu videonun başlığı (düzenleniyor) ya da null (yeni). [onSave] null ile çağrılırsa
 * başlık kaldırılıyor. iOS ikizi `TitleSheetView.swift`.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TitleSheet(
    existing: VideoTitle?,
    lastStyle: TitleStyle,
    watermark: Watermark?,
    /** 9:16 dışa aktarma açıksa dolgusu: önizleme o zaman 9:16 çerçeveyi gösteriyor. */
    vertical: VerticalFill?,
    loadPreviewFrame: suspend () -> PreviewFrame?,
    onSave: (VideoTitle?) -> Unit,
    onDismiss: () -> Unit
) {
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    var text by remember { mutableStateOf(existing?.text.orEmpty()) }
    var style by remember { mutableStateOf(existing?.style ?: lastStyle) }
    // Önizlemede sürüklenerek verilen yer; null ise başlık yerini kendisi buluyor.
    var position by remember { mutableStateOf(existing?.position) }
    var frame by remember { mutableStateOf<PreviewFrame?>(null) }
    LaunchedEffect(Unit) { frame = loadPreviewFrame() }

    val normalized = TitleText.normalize(text)
    val sample = stringResource(R.string.title_sample)

    ModalBottomSheet(onDismissRequest = onDismiss, sheetState = sheetState) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                // Klavye açıkken düğmeler onun üstünde kalsın (bkz. CaptionSheet).
                .imePadding()
        ) {
            Column(
                modifier = Modifier
                    .weight(1f, fill = false)
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = 20.dp)
                    .padding(bottom = 8.dp)
            ) {
                Text(
                    text = stringResource(R.string.title_sheet_title),
                    style = MaterialTheme.typography.titleMedium
                )
                Text(
                    text = stringResource(R.string.title_hint),
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    style = MaterialTheme.typography.bodySmall,
                    modifier = Modifier.padding(top = 4.dp)
                )
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(vertical = 12.dp),
                    contentAlignment = Alignment.Center
                ) {
                    TitlePreview(
                        // Boşken örnek bir cümleyle: efekt yazmadan da görülsün.
                        title = VideoTitle(normalized.ifEmpty { sample }, style, position),
                        frame = frame,
                        watermark = watermark,
                        vertical = vertical,
                        onMove = { position = it },
                        modifier = Modifier
                            .fillMaxWidth(if (frame.isLandscape && vertical == null) 1f else 0.5f)
                            .testTag("titlePreview")
                    )
                }
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        text = stringResource(R.string.title_drag_hint),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        style = MaterialTheme.typography.bodySmall,
                        modifier = Modifier.weight(1f)
                    )
                    if (position != null) {
                        TextButton(onClick = { position = null }) {
                            Text(stringResource(R.string.title_position_reset))
                        }
                    }
                }
                val styles = TitleStyle.entries
                SingleChoiceSegmentedButtonRow(modifier = Modifier.fillMaxWidth()) {
                    styles.forEachIndexed { index, option ->
                        SegmentedButton(
                            selected = option == style,
                            onClick = { style = option },
                            shape = SegmentedButtonDefaults.itemShape(index, styles.size),
                            icon = {},
                            modifier = Modifier.testTag("titleStyle_${option.id}")
                        ) {
                            Text(stringResource(option.label), maxLines = 1)
                        }
                    }
                }
                OutlinedTextField(
                    value = text,
                    onValueChange = { text = it.take(TitleText.MAX_CHARS) },
                    placeholder = { Text(stringResource(R.string.title_placeholder)) },
                    supportingText = { Text("${text.length}/${TitleText.MAX_CHARS}") },
                    minLines = 2,
                    maxLines = TitleText.MAX_LINES,
                    keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences),
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(top = 12.dp)
                        .testTag("titleField")
                )
            }
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 20.dp)
                    .padding(top = 4.dp, bottom = 24.dp),
                horizontalArrangement = Arrangement.spacedBy(12.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                if (existing != null) {
                    TextButton(onClick = { onSave(null) }) {
                        Text(stringResource(R.string.title_remove))
                    }
                }
                Spacer(Modifier.weight(1f))
                OutlinedButton(onClick = onDismiss) {
                    Text(stringResource(R.string.close))
                }
                Button(
                    onClick = { onSave(VideoTitle(normalized, style, position)) },
                    enabled = normalized.isNotEmpty()
                ) {
                    Text(stringResource(R.string.title_save))
                }
            }
        }
    }
}

/**
 * Başlık, videonun bir karesi üstünde, efektiyle birlikte döngüde; [onMove] verilmişse başlık
 * parmakla sürüklenip yeri değiştirilebiliyor. Çizim dışa aktarmanınki ([TitleRenderer]); kare
 * küçültülmüş olsa da başlık videonun kendi piksel boyunda yerleşip küçültülüyor, yani oranlar
 * indirilecek videodakiyle aynı.
 *
 * 9:16 dışa aktarma açıkken ve video yatay (ya da kare) ise önizleme 9:16 çerçeveyi gösteriyor:
 * ortada video, çevresinde seçilen dolgu, başlık videonun üstündeki bantta ([titleStage]).
 *
 * Biçim değişince döngü baştan başlıyor: yeni efekt hemen görülsün. Yazı değişince başlamıyor,
 * yoksa her harfte başlık yeniden kayardı. Sürüklerken başlık durağan, efektin bittiği hâliyle
 * gösteriliyor; bırakınca döngü baştan.
 *
 * NEDEN ÖNİZLEMEDE, VİDEONUN ÜSTÜNDE DEĞİL: oynayan videoda yatay kaydırma ihbar kararı, dikey
 * kaydırma müşteri değiştirmek; başlığı orada sürüklemek yanlışlıkla bir ihbar ya da silme demekti.
 */
@Composable
fun TitlePreview(
    title: VideoTitle,
    frame: PreviewFrame?,
    watermark: Watermark?,
    vertical: VerticalFill?,
    onMove: ((TitlePosition) -> Unit)? = null,
    modifier: Modifier = Modifier
) {
    val videoWidth = frame?.videoWidth ?: NOMINAL_VIDEO_WIDTH
    val aspect = frame?.let { it.image.width.toFloat() / it.image.height } ?: PORTRAIT
    val videoHeight = (videoWidth / aspect).roundToInt()
    val stage = remember(watermark, vertical, videoWidth, videoHeight) {
        titleStage(videoWidth, videoHeight, watermark, vertical)
    }
    val laid = remember(title, stage) { TitleRenderer.layout(title, stage.canvas) }
    val image = remember(frame) { frame?.image?.asImageBitmap() }
    val soft = remember(frame) { frame?.image?.let { softened(it).asImageBitmap() } }

    var dragging by remember { mutableStateOf(false) }
    var replay by remember { mutableIntStateOf(0) }
    var timeUs by remember { mutableLongStateOf(0L) }
    LaunchedEffect(title.style, replay) {
        val start = withFrameNanos { it }
        while (true) {
            withFrameNanos { now -> timeUs = ((now - start) / 1_000) % PREVIEW_LOOP_US }
        }
    }
    // Sürükleme süreklidir; o sırada değişen başlığın ve geri çağrının en günceli okunsun.
    val currentLaid by rememberUpdatedState(laid)
    val currentOnMove by rememberUpdatedState(onMove)
    val canvasWidth = stage.canvas.width
    val canvasHeight = stage.canvas.height

    val drag = if (onMove == null) {
        Modifier
    } else {
        Modifier.pointerInput(stage) {
            var position = TitlePosition(0.0, 0.0)
            detectDragGestures(
                onDragStart = {
                    val b = currentLaid.geometry.bounds
                    position = TitlePosition(b.left.toDouble() / canvasWidth, b.top.toDouble() / canvasHeight)
                    dragging = true
                },
                onDragEnd = {
                    dragging = false
                    replay++
                },
                onDragCancel = {
                    dragging = false
                    replay++
                }
            ) { change, amount ->
                change.consume()
                val b = currentLaid.geometry.bounds
                position = TitlePosition(
                    (position.x + amount.x / size.width).coerceIn(0.0, max(0.0, 1.0 - b.width / canvasWidth)),
                    (position.y + amount.y / size.height).coerceIn(0.0, max(0.0, 1.0 - b.height / canvasHeight))
                )
                currentOnMove?.invoke(position)
            }
        }
    }

    Box(
        modifier
            .aspectRatio(canvasWidth.toFloat() / canvasHeight)
            .clip(RoundedCornerShape(10.dp))
            .background(Brush.verticalGradient(listOf(Color(0xFF2E3A46), Color(0xFFC9D3DA))))
    ) {
        Canvas(Modifier.matchParentSize().then(drag)) {
            val scale = size.width / canvasWidth
            val plan = stage.plan
            if (plan == null) {
                image?.let {
                    drawImage(it, dstSize = IntSize(size.width.roundToInt(), size.height.roundToInt()), filterQuality = FilterQuality.High)
                }
            } else {
                when (vertical) {
                    VerticalFill.WHITE -> drawRect(Color.White)
                    VerticalFill.BLUR -> {
                        drawRect(Color.Black)
                        soft?.let { drawCover(it) }
                        drawRect(Color.Black.copy(alpha = 1f - VerticalFrame.BLUR_DIM))
                    }
                    else -> drawRect(Color.Black)
                }
                image?.let {
                    drawImage(
                        it,
                        dstOffset = IntOffset((plan.videoLeft * scale).roundToInt(), (plan.videoTop * scale).roundToInt()),
                        dstSize = IntSize((plan.videoWidth * scale).roundToInt(), (plan.videoHeight * scale).roundToInt()),
                        filterQuality = FilterQuality.High
                    )
                }
            }
            drawTitle(laid, if (dragging) STILL_US else timeUs, left = 0f, top = 0f, scale = scale)
        }
    }
}

/** [image]'ı tuvali kaplayacak kadar büyütüp ortalayarak çizer ("cover"). */
private fun DrawScope.drawCover(image: ImageBitmap) {
    val cover = max(size.width / image.width, size.height / image.height)
    val width = image.width * cover
    val height = image.height * cover
    drawImage(
        image,
        dstOffset = IntOffset(((size.width - width) / 2).roundToInt(), ((size.height - height) / 2).roundToInt()),
        dstSize = IntSize(width.roundToInt(), height.roundToInt()),
        filterQuality = FilterQuality.High
    )
}

private val TitleStyle.label: Int
    get() = when (this) {
        TitleStyle.BRACKET -> R.string.title_style_bracket
        TitleStyle.HIGHLIGHT -> R.string.title_style_highlight
        TitleStyle.POP -> R.string.title_style_pop
        TitleStyle.FLASH -> R.string.title_style_flash
    }

/** Önizlemenin döngüsü: başlığın bütün ömrü ve ardından kısa bir boşluk, sonra baştan. */
private const val PREVIEW_LOOP_US = TitleMotion.END_US + 500_000L

/** Sürüklerken gösterilen an: efekt bitmiş, solma başlamamış. */
private const val STILL_US = TitleMotion.END_US - TitleMotion.FADE_US - 1

/** Kare alınamazsa dikey bir Reels karesi varsayılıyor (bkz. FramePreview). */
private const val NOMINAL_VIDEO_WIDTH = 1080
private const val PORTRAIT = 9f / 16f
