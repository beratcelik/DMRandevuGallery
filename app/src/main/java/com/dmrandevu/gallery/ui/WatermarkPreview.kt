package com.dmrandevu.gallery.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import com.dmrandevu.gallery.media.watermark.WanderPath
import com.dmrandevu.gallery.media.watermark.Watermark
import com.dmrandevu.gallery.media.watermark.WatermarkLayout
import com.dmrandevu.gallery.media.watermark.WatermarkOverlay
import com.dmrandevu.gallery.media.watermark.WatermarkPlacement
import kotlin.math.roundToInt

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

    var seconds by remember { mutableDoubleStateOf(0.0) }
    if (placement == WatermarkPlacement.WANDER) {
        LaunchedEffect(Unit) {
            val start = withFrameNanos { it }
            while (true) withFrameNanos { seconds = (it - start) / 1e9 }
        }
    }

    FramePreview(frame, modifier) { videoWidth, videoHeight ->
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
