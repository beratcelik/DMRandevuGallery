package com.dmrandevu.gallery.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.media3.exoplayer.ExoPlayer
import com.dmrandevu.gallery.R
import com.dmrandevu.gallery.media.subtitle.SubtitleCue
import com.dmrandevu.gallery.media.subtitle.SubtitleCues
import com.dmrandevu.gallery.media.subtitle.SubtitleLayout
import com.dmrandevu.gallery.media.subtitle.SubtitleRenderer
import com.dmrandevu.gallery.media.subtitle.SubtitleStyle
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * Oynatılan videonun altyazısı, videonun üstünde; ve alınamadığında küçük bir "yeniden dene" yazısı.
 *
 * NEDEN "HAZIRLANIYOR" YOK: konuşma her videoda 5. saniyede kendiliğinden isteniyor ve altyazı
 * gelince sessizce beliriyor. Her videonun ilk saniyelerinde bir bekleme yazısı göstermek arkadaki
 * bir işi operatörün önüne koyuyordu; sahibi bunu istemedi. Yalnızca gerçekten alınamadığında,
 * yeniden denemek için dokunulacak bir şey çıkıyor.
 *
 * DIŞA AKTARILANLA AYNI: altyazı [SubtitleRenderer] ile videonun kendi piksel boyunda çiziliyor ve
 * [SubtitleLayout]'un dediği yere, videonun ekrandaki dikdörtgeni içinde konuyor. Yani oynatırken
 * görülen, indirilende görülecek olan.
 *
 * NEDEN OYNATICININ EFEKTİ DEĞİL (filigran gibi): bir efekt ancak oynatıcı yeniden hazırlanırken
 * takılıyor; altyazı sunucudan video oynarken geliyor ve o anda yeniden hazırlamak videoyu durdurup
 * siyah bir boşlukla yeniden başlatırdı. Üstüne çizmek, gelir gelmez görünmesini sağlıyor.
 */
@Composable
fun SubtitlePlaybackOverlay(
    player: () -> ExoPlayer?,
    cues: List<SubtitleCue>?,
    style: SubtitleStyle,
    failed: Boolean,
    onRetry: () -> Unit,
    modifier: Modifier = Modifier
) {
    Box(modifier) {
        if (!cues.isNullOrEmpty()) {
            var timeUs by remember { mutableLongStateOf(0L) }
            var videoWidth by remember { mutableIntStateOf(0) }
            var videoHeight by remember { mutableIntStateOf(0) }
            LaunchedEffect(cues) {
                while (true) {
                    withFrameNanos {
                        val p = player() ?: return@withFrameNanos
                        timeUs = p.currentPosition * 1_000
                        uprightVideoSize(p)?.let { (w, h) ->
                            videoWidth = w
                            videoHeight = h
                        }
                    }
                }
            }

            val index = SubtitleCues.at(cues, timeUs)
            val word = if (index != null && style == SubtitleStyle.WORDS) cues[index].activeWord(timeUs) else -1
            val bitmap = remember(cues, index, word, style, videoWidth, videoHeight) {
                if (index == null || videoWidth <= 0 || videoHeight <= 0) {
                    null
                } else {
                    SubtitleRenderer.render(cues[index], word, style, videoWidth, videoHeight).asImageBitmap()
                }
            }

            Canvas(Modifier.matchParentSize()) {
                bitmap ?: return@Canvas
                // Videonun ekrandaki dikdörtgeni: oynatıcı onu sığdırıyor ("fit"), kalanı siyah.
                val scale = min(size.width / videoWidth, size.height / videoHeight)
                val rectWidth = videoWidth * scale
                val rectHeight = videoHeight * scale
                val left = (size.width - rectWidth) / 2
                val top = (size.height - rectHeight) / 2

                val drawWidth = bitmap.width * scale
                val drawHeight = bitmap.height * scale
                val y = SubtitleLayout.centreY(style, bitmap.height.toDouble() / videoHeight)
                val centreY = top + rectHeight / 2 * (1 - y.toFloat())
                drawImage(
                    image = bitmap,
                    dstOffset = IntOffset(
                        (left + (rectWidth - drawWidth) / 2).roundToInt(),
                        (centreY - drawHeight / 2).roundToInt()
                    ),
                    dstSize = IntSize(drawWidth.roundToInt(), drawHeight.roundToInt()),
                    filterQuality = FilterQuality.High
                )
            }
        }

        if (failed) {
            Text(
                text = stringResource(R.string.subtitles_failed),
                color = Color.White,
                style = MaterialTheme.typography.labelMedium,
                modifier = Modifier
                    .align(Alignment.TopCenter)
                    .padding(top = STATUS_TOP)
                    .background(Color.Black.copy(alpha = 0.55f), RoundedCornerShape(12.dp))
                    .clickable(onClick = onRetry)
                    .padding(horizontal = 12.dp, vertical = 6.dp)
            )
        }
    }
}

/**
 * Oynatılan videonun ekranda dik durduğu hâliyle eni ve boyu, ya da henüz bilinmiyorsa null.
 * Döndürülmüş bir video yan yatık kodlanmış olabilir. Altyazı da başlık da buna göre yerleşiyor.
 *
 * NEDEN BİÇİME DÜŞÜYOR: filigran açıkken oynatıcı efekt hattından geçiyor ve videoSize hiç
 * gelmiyor (0x0). Boyut bilinmeyince altyazı hiç çizilmiyordu; filigranı açık olan herkes için
 * canlı altyazı yoktu. Biçim, kaynağın kendi eni, boyu ve dönüşü; hattan bağımsız.
 */
internal fun uprightVideoSize(player: ExoPlayer): Pair<Int, Int>? {
    val size = player.videoSize
    val format = player.videoFormat
    return if (size.width > 0 && size.height > 0) {
        val turned = size.unappliedRotationDegrees % 180 != 0
        val w = (size.width * size.pixelWidthHeightRatio).roundToInt()
        if (turned) size.height to w else w to size.height
    } else if (format != null && format.width > 0 && format.height > 0) {
        val turned = format.rotationDegrees % 180 != 0
        val w = (format.width * format.pixelWidthHeightRatio).roundToInt()
        if (turned) format.height to w else w to format.height
    } else {
        null
    }
}

/** Başlığın ve ihbar çipinin altında. */
private val STATUS_TOP = 116.dp
