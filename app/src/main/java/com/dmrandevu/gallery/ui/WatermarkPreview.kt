package com.dmrandevu.gallery.ui

import android.graphics.Bitmap
import android.media.MediaMetadataRetriever
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import com.dmrandevu.gallery.ServiceLocator
import com.dmrandevu.gallery.media.watermark.WanderPath
import com.dmrandevu.gallery.media.watermark.Watermark
import com.dmrandevu.gallery.media.watermark.WatermarkLayout
import com.dmrandevu.gallery.media.watermark.WatermarkOverlay
import com.dmrandevu.gallery.media.watermark.WatermarkPlacement
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.HttpUrl.Companion.toHttpUrl
import kotlin.math.roundToInt

/**
 * Ekrandaki videonun bir karesi, filtresiz; Ayarlar'daki filigran önizlemesinin zemini.
 *
 * [videoWidth] videonun dik duruştaki gerçek genişliği. Etiketin boyu ona göre hesaplanıyor
 * ([WatermarkLayout.scale] büyütmüyor), kare ise önizleme için küçültülmüş geliyor.
 */
class PreviewFrame(val image: Bitmap, val videoWidth: Int)

/**
 * [url]'deki videonun [positionMs] anındaki karesi, ya da alınamazsa null (önizleme o zaman
 * düz bir zeminle yetiniyor).
 *
 * NEDEN KAYNAKTAN: ekrandaki doku yüzeyinden almak anlık olurdu, ama filigran açıksa o görüntüde
 * eski etiket zaten basılı — önizlemede iki etiket üst üste dururdu. Vekil adres oturuma bağlı,
 * o yüzden çerez ve uygulamanın User-Agent'ı istekle gidiyor.
 */
suspend fun grabPreviewFrame(url: String, positionMs: Long): PreviewFrame? = withContext(Dispatchers.IO) {
    val retriever = MediaMetadataRetriever()
    try {
        val cookies = ServiceLocator.cookieJar.loadForRequest(url.toHttpUrl())
            .joinToString("; ") { "${it.name}=${it.value}" }
        retriever.setDataSource(
            url,
            buildMap {
                put("User-Agent", ServiceLocator.USER_AGENT)
                if (cookies.isNotEmpty()) put("Cookie", cookies)
            }
        )
        fun meta(key: Int) = retriever.extractMetadata(key)?.toIntOrNull() ?: 0
        val rotation = meta(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)
        val videoWidth = if (rotation % 180 == 0) {
            meta(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)
        } else {
            meta(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)
        }
        // En yakın anahtar kare: tam kareyi çözmek ağ üstünden saniyeler sürebiliyor, önizleme
        // için bir iki saniye öncesi aynı işi görüyor.
        val image = retriever.getScaledFrameAtTime(
            positionMs * 1000,
            MediaMetadataRetriever.OPTION_CLOSEST_SYNC,
            PREVIEW_PIXELS,
            PREVIEW_PIXELS
        ) ?: return@withContext null
        PreviewFrame(image, videoWidth.takeIf { it > 0 } ?: NOMINAL_VIDEO_WIDTH)
    } catch (e: Exception) {
        null
    } finally {
        runCatching { retriever.release() }
    }
}

/**
 * Seçilen filigran, videonun bir karesi üstünde: rengi, boyu ve yeri dışa aktarılandaki gibi.
 *
 * Etiket [WatermarkOverlay.renderLabel]'ın çizdiği bitmap'in kendisi, yeri [WatermarkLayout]'tan;
 * yani burada yeniden yorumlanan bir şey yok. Gezinen filigran burada da gerçek hızında geziniyor.
 */
@Composable
fun WatermarkPreview(watermark: Watermark, frame: PreviewFrame?, modifier: Modifier = Modifier) {
    val placement = watermark.style.placement
    val label = remember(watermark) { WatermarkOverlay.renderLabel(watermark).asImageBitmap() }
    val alpha = WatermarkLayout.opacity(watermark.style)
    val path = remember { WanderPath() }
    val image = remember(frame) { frame?.image?.asImageBitmap() }
    val aspect = frame?.let { it.image.width.toFloat() / it.image.height } ?: PORTRAIT

    var seconds by remember { mutableDoubleStateOf(0.0) }
    if (placement == WatermarkPlacement.WANDER) {
        LaunchedEffect(Unit) {
            val start = withFrameNanos { it }
            while (true) withFrameNanos { seconds = (it - start) / 1e9 }
        }
    }

    Box(
        modifier
            .aspectRatio(aspect)
            .clip(RoundedCornerShape(10.dp))
            .background(Brush.verticalGradient(listOf(Color(0xFF2E3A46), Color(0xFFC9D3DA))))
    ) {
        if (image != null) {
            Image(
                bitmap = image,
                contentDescription = null,
                contentScale = ContentScale.FillBounds,
                modifier = Modifier.matchParentSize()
            )
        }
        Canvas(Modifier.matchParentSize()) {
            val videoWidth = frame?.videoWidth ?: NOMINAL_VIDEO_WIDTH
            val videoHeight = videoWidth / aspect
            val scale = WatermarkLayout.scale(placement, label.width, videoWidth)
            val widthShare = label.width * scale / videoWidth
            val heightShare = label.height * scale / videoHeight
            val (x, y) = WatermarkLayout.centre(placement, path, seconds, widthShare, heightShare)

            val drawWidth = (widthShare * size.width).toFloat()
            val drawHeight = (heightShare * size.height).toFloat()
            // Merkezden yarım kare birimi, y yukarı; ekranda y aşağı.
            val centreX = size.width / 2 * (1 + x.toFloat())
            val centreY = size.height / 2 * (1 - y.toFloat())
            drawImage(
                image = label,
                dstOffset = IntOffset(
                    (centreX - drawWidth / 2).roundToInt(),
                    (centreY - drawHeight / 2).roundToInt()
                ),
                dstSize = IntSize(drawWidth.roundToInt(), drawHeight.roundToInt()),
                alpha = alpha,
                filterQuality = FilterQuality.High
            )
        }
    }
}

/** Kare alınamazsa dikey bir Reels karesi varsayılıyor. */
private const val PORTRAIT = 9f / 16f
private const val NOMINAL_VIDEO_WIDTH = 1080

/** Önizleme karesinin uzun kenarı: ekrandaki kutu için fazlasıyla yeter, belleği şişirmez. */
private const val PREVIEW_PIXELS = 720
