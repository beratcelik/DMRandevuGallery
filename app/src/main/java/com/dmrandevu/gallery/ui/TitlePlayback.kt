package com.dmrandevu.gallery.ui

import androidx.compose.foundation.Canvas
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.nativeCanvas
import androidx.media3.exoplayer.ExoPlayer
import com.dmrandevu.gallery.media.frame.VerticalFill
import com.dmrandevu.gallery.media.title.TitleMotion
import com.dmrandevu.gallery.media.title.TitleRenderer
import com.dmrandevu.gallery.media.title.VideoTitle
import com.dmrandevu.gallery.media.title.titleStage
import com.dmrandevu.gallery.media.watermark.Watermark
import kotlin.math.min

/**
 * Videonun başlığı, oynatılan videonun üstünde, videonun kendi zamanında: video döngüye girince
 * başlık da baştan beliriyor, Instagram'da da öyle olacak.
 *
 * DIŞA AKTARILANLA AYNI: [TitleRenderer] başlığı videonun piksel boyunda, [TitleLayout]'un dediği
 * yere çiziyor; burada yalnızca o çizim videonun ekrandaki dikdörtgenine küçültülüyor.
 *
 * NEDEN OYNATICININ EFEKTİ DEĞİL (altyazıyla aynı gerekçe, bkz. SubtitlePlaybackOverlay): başlık
 * video oynarken yazılıyor ve bir efekt ancak oynatıcı yeniden hazırlanırken takılıyor — video
 * durup siyah bir boşlukla yeniden başlardı.
 *
 * [watermark] açıksa ve "üstte sabit" ise başlık onun altına iniyor, dışa aktarmadaki gibi.
 */
@Composable
fun TitlePlaybackOverlay(
    player: () -> ExoPlayer?,
    title: VideoTitle,
    watermark: Watermark?,
    /** 9:16 dışa aktarma açıksa dolgusu: başlık yatay videoda videonun üstündeki banda iniyor. */
    vertical: VerticalFill?,
    modifier: Modifier = Modifier
) {
    var timeUs by remember { mutableLongStateOf(-1L) }
    var videoWidth by remember { mutableIntStateOf(0) }
    var videoHeight by remember { mutableIntStateOf(0) }
    LaunchedEffect(Unit) {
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
    val stage = remember(watermark, vertical, videoWidth, videoHeight) {
        if (videoWidth <= 0 || videoHeight <= 0) null else titleStage(videoWidth, videoHeight, watermark, vertical)
    }
    val laid = remember(title, stage) { stage?.let { TitleRenderer.layout(title, it.canvas) } }

    Canvas(modifier) {
        val drawn = laid ?: return@Canvas
        val placed = stage ?: return@Canvas
        if (!TitleMotion.visible(timeUs)) return@Canvas
        // Videonun ekrandaki dikdörtgeni: oynatıcı onu sığdırıyor ("fit"), kalanı siyah.
        val fit = min(size.width / videoWidth, size.height / videoHeight)
        val videoLeft = (size.width - videoWidth * fit) / 2
        val videoTop = (size.height - videoHeight * fit) / 2
        val plan = placed.plan
        if (plan == null) {
            drawTitle(drawn, timeUs, left = videoLeft, top = videoTop, scale = fit)
        } else {
            // Başlık 9:16 çerçevede: çerçeve ekranda videonun etrafına, dışa aktarmadaki ölçekle
            // oturuyor; başlık videonun üstündeki siyah alana düşüyor, indirilende olduğu gibi.
            val scale = videoWidth * fit / plan.videoWidth
            drawTitle(
                drawn,
                timeUs,
                left = videoLeft - plan.videoLeft * scale,
                top = videoTop - plan.videoTop * scale,
                scale = scale
            )
        }
    }
}

/** [laid]'i, videonun sol üst köşesi ([left], [top]) ve küçültmesiyle ([scale]) tuvale çizer. */
internal fun DrawScope.drawTitle(laid: TitleRenderer.Laid, timeUs: Long, left: Float, top: Float, scale: Float) {
    drawIntoCanvas { canvas ->
        val native = canvas.nativeCanvas
        val saved = native.save()
        native.translate(left, top)
        native.scale(scale, scale)
        TitleRenderer.draw(native, laid, timeUs)
        native.restoreToCount(saved)
    }
}
