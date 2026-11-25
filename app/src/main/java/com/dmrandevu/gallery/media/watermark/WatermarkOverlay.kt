package com.dmrandevu.gallery.media.watermark

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import androidx.media3.common.OverlaySettings
import androidx.media3.common.util.Size
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.BitmapOverlay
import androidx.media3.effect.StaticOverlaySettings

/**
 * Burns the account handle into the video, in the colours and at the place [Watermark.style] asks
 * for. The preview and the export both use this class, so what plays is what gets written.
 *
 * Wandering is the default, and the reason the others are options rather than the rule: a corner
 * watermark is one crop away from gone, while one that visits the whole frame over a few minutes
 * leaves no safe crop. Each instance takes its own [WanderPath], so no two videos start in the
 * same place or move the same way — which also means the preview and the export of one video do
 * not follow the same path.
 *
 * NEDEN BitmapOverlay, TextOverlay DEĞİL: TextOverlay şeridi harflerin tam sınırına çiziyor —
 * iç boşluk yok, köşe yuvarlatılamıyor, gölge verilemiyor. Sarı bir etiket öyle bir yapışkan
 * bant gibi duruyordu. Etiket burada bir kez, iOS'takiyle aynı ölçülerle çiziliyor.
 */
@UnstableApi
class WatermarkOverlay(
    private val watermark: Watermark,
    private val path: WanderPath = WanderPath()
) : BitmapOverlay() {

    private val placement = watermark.style.placement
    private val label: Bitmap = renderLabel(watermark)
    private val alpha = WatermarkLayout.opacity(watermark.style)

    private var frame = Size(1, 1)

    // The same bitmap every frame: BitmapOverlay only re-uploads the texture when it changes.
    override fun getBitmap(presentationTimeUs: Long): Bitmap = label

    override fun configure(videoSize: Size) {
        super.configure(videoSize)
        frame = videoSize
    }

    override fun getOverlaySettings(presentationTimeUs: Long): OverlaySettings {
        val scale = WatermarkLayout.scale(placement, label.width, frame.width)
        val (x, y) = WatermarkLayout.centre(
            placement,
            path,
            seconds = presentationTimeUs / 1_000_000.0,
            labelWidth = label.width * scale / frame.width,
            labelHeight = label.height * scale / frame.height
        )
        return StaticOverlaySettings.Builder()
            .setScale(scale.toFloat(), scale.toFloat())
            .setAlphaScale(alpha)
            .setBackgroundFrameAnchor(x.toFloat(), y.toFloat())
            .build()
    }

    companion object {
        /** Şeridin yazı çevresindeki boşluğu, yazı boyuna oranla (iOS'ta 96 pikselde 22). */
        private const val PADDING = 22f / 96f
        private const val CORNER = 0.18f

        // Gölgeli görünümün gölgesi, yazı boyuna oranla. Şerit olmayınca açık zeminde yazıyı
        // okutan tek şey bu.
        private const val SHADOW_RADIUS = 0.11f
        private const val SHADOW_DY = 0.04f
        private const val SHADOW_COLOUR = 0xCC000000.toInt()

        /**
         * The label, drawn once and scaled per frame, so a video's worth of frames costs one layout.
         *
         * Saydamlık burada değil, kareye basılırken uygulanıyor ([WatermarkLayout.opacity]).
         * Ayarlar'daki önizleme de bu bitmap'i kullanıyor: ayrı bir çizim, dışa aktarılandan
         * sessizce ayrışabilirdi.
         */
        fun renderLabel(watermark: Watermark): Bitmap {
            val look = watermark.style.look
            val textPx = WatermarkLayout.textPixels(watermark.style.placement)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                textSize = textPx
                typeface = Typeface.create(Typeface.DEFAULT, 600, false)
                color = look.text
                if (look.shadow) {
                    setShadowLayer(SHADOW_RADIUS * textPx, 0f, SHADOW_DY * textPx, SHADOW_COLOUR)
                }
            }
            val text = watermark.label
            val metrics = paint.fontMetrics
            val padding = PADDING * textPx
            // Gölge şeridin dışına taşıyor; tuval onu da kapsasın ki kenarda kesilmesin.
            val shadowRoom = if (look.shadow) (SHADOW_RADIUS + SHADOW_DY) * textPx else 0f

            val bandWidth = paint.measureText(text) + padding * 2
            val bandHeight = (metrics.descent - metrics.ascent) + padding
            val bitmap = Bitmap.createBitmap(
                kotlin.math.ceil(bandWidth + shadowRoom * 2).toInt(),
                kotlin.math.ceil(bandHeight + shadowRoom * 2).toInt(),
                Bitmap.Config.ARGB_8888
            )
            val canvas = Canvas(bitmap)
            look.band?.let { band ->
                val rect = RectF(shadowRoom, shadowRoom, shadowRoom + bandWidth, shadowRoom + bandHeight)
                val radius = bandHeight * CORNER
                canvas.drawRoundRect(rect, radius, radius, Paint(Paint.ANTI_ALIAS_FLAG).apply { color = band })
            }
            canvas.drawText(text, shadowRoom + padding, shadowRoom + padding / 2 - metrics.ascent, paint)
            return bitmap
        }
    }
}
