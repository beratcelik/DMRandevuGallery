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
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.unit.dp
import com.dmrandevu.gallery.ServiceLocator
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.HttpUrl.Companion.toHttpUrl

/**
 * Ekrandaki videonun bir karesi, filtresiz; Ayarlar'daki önizlemelerin (filigran, altyazı) zemini.
 *
 * [videoWidth] videonun dik duruştaki gerçek genişliği. Etiketin ve yazının boyu ona göre
 * hesaplanıyor, kare ise önizleme için küçültülmüş geliyor.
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
 * [frame]'i (ya da gelmediyse düz bir zemini) videonun en boy oranında çizer, [draw] ile
 * üstüne ekler. [draw]'a videonun piksel boyu veriliyor: üstüne çizilen, dışa aktarmanın o
 * boydaki karede çizeceğinin küçültülmüş hâli olsun diye.
 */
@Composable
fun FramePreview(
    frame: PreviewFrame?,
    modifier: Modifier = Modifier,
    draw: DrawScope.(videoWidth: Int, videoHeight: Int) -> Unit
) {
    val image = remember(frame) { frame?.image?.asImageBitmap() }
    val aspect = frame?.let { it.image.width.toFloat() / it.image.height } ?: PORTRAIT
    val videoWidth = frame?.videoWidth ?: NOMINAL_VIDEO_WIDTH
    val videoHeight = (videoWidth / aspect).toInt()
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
        Canvas(Modifier.matchParentSize()) { draw(videoWidth, videoHeight) }
    }
}

/** Yatay bir kare tam genişlikte, dikey olan yarım genişlikte gösteriliyor. */
val PreviewFrame?.isLandscape: Boolean
    get() = this != null && image.width > image.height

/** Kare alınamazsa dikey bir Reels karesi varsayılıyor. */
private const val PORTRAIT = 9f / 16f
private const val NOMINAL_VIDEO_WIDTH = 1080

/** Önizleme karesinin uzun kenarı: ekrandaki kutu için fazlasıyla yeter, belleği şişirmez. */
private const val PREVIEW_PIXELS = 720
