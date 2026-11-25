package com.dmrandevu.gallery.media.subtitle

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.text.Layout
import android.text.SpannableString
import android.text.Spanned
import android.text.StaticLayout
import android.text.TextPaint
import android.text.style.ForegroundColorSpan
import kotlin.math.ceil

/**
 * Bir altyazıyı, kareye basılacağı piksel boyunda bir bitmap'e çizer.
 *
 * Dışa aktarma ([SubtitleOverlay]) ve Ayarlar'daki önizleme aynı çizimi kullanıyor: ayrı bir
 * çizim, dışa aktarılandan sessizce ayrışabilirdi.
 *
 * Bitmap karenin tam genişliğinde değil, [SubtitleLayout.maxTextWidth] kadar; satırlar ortalı.
 */
object SubtitleRenderer {

    fun render(
        cue: SubtitleCue,
        activeWord: Int,
        style: SubtitleStyle,
        frameWidth: Int,
        frameHeight: Int
    ): Bitmap {
        val textPx = SubtitleLayout.textPixels(style, frameWidth, frameHeight)
        val width = SubtitleLayout.maxTextWidth(frameWidth).toInt().coerceAtLeast(1)
        val text = SubtitleCues.displayText(cue, style)

        val fill = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            textSize = textPx
            color = WHITE
            typeface = Typeface.create(Typeface.DEFAULT, if (style == SubtitleStyle.WORDS) 800 else 600, false)
        }
        val filled: CharSequence = if (style == SubtitleStyle.WORDS) {
            SpannableString(text).apply {
                val range = wordRange(cue, activeWord)
                setSpan(ForegroundColorSpan(HIGHLIGHT), range.first, range.last + 1, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            }
        } else {
            text
        }
        val fillLayout = layout(filled, fill, width)

        // Kontur, yazının arkasında ayrı bir katman: aynı metin, yalnızca çizgisi. Renkli
        // aralıklar konturu da boyardı, o yüzden bu katman düz metinle kuruluyor.
        val strokeLayout = if (style == SubtitleStyle.BOXED) {
            null
        } else {
            val stroke = TextPaint(fill).apply {
                this.style = Paint.Style.STROKE
                strokeWidth = textPx * STROKE
                strokeJoin = Paint.Join.ROUND
                color = BLACK
            }
            layout(text, stroke, width)
        }

        val padX = if (style == SubtitleStyle.BOXED) textPx * BOX_PAD_X else textPx * STROKE
        val padY = if (style == SubtitleStyle.BOXED) textPx * BOX_PAD_Y else textPx * STROKE
        val bitmap = Bitmap.createBitmap(
            width + ceil(padX * 2).toInt(),
            fillLayout.height + ceil(padY * 2).toInt(),
            Bitmap.Config.ARGB_8888
        )
        val canvas = Canvas(bitmap)
        if (style == SubtitleStyle.BOXED) {
            // Bütün bloğun arkasında tek kutu, satırların en genişi kadar.
            var left = Float.MAX_VALUE
            var right = 0f
            for (line in 0 until fillLayout.lineCount) {
                left = minOf(left, fillLayout.getLineLeft(line))
                right = maxOf(right, fillLayout.getLineRight(line))
            }
            val radius = textPx * BOX_RADIUS
            canvas.drawRoundRect(
                RectF(left, 0f, right + padX * 2, bitmap.height.toFloat()),
                radius,
                radius,
                Paint(Paint.ANTI_ALIAS_FLAG).apply { color = BOX }
            )
        }
        canvas.translate(padX, padY)
        strokeLayout?.draw(canvas)
        fillLayout.draw(canvas)
        return bitmap
    }

    /** [activeWord]'ün altyazı metnindeki karakter aralığı. */
    private fun wordRange(cue: SubtitleCue, activeWord: Int): IntRange {
        var start = 0
        cue.words.forEachIndexed { i, word ->
            if (i == activeWord) return start until start + word.text.length
            start += word.text.length + 1
        }
        return 0 until 0
    }

    private fun layout(text: CharSequence, paint: TextPaint, width: Int): StaticLayout =
        StaticLayout.Builder.obtain(text, 0, text.length, paint, width)
            .setAlignment(Layout.Alignment.ALIGN_CENTER)
            .setIncludePad(false)
            .setLineSpacing(0f, LINE_SPACING)
            .build()

    private const val WHITE = 0xFFFFFFFF.toInt()
    private const val BLACK = 0xFF000000.toInt()

    /** "Kelime kelime"de söylenen kelimenin rengi; filigranın sarısıyla aynı. */
    private const val HIGHLIGHT = 0xFFFFD400.toInt()
    private const val BOX = 0xA6000000.toInt()

    // Yazı boyuna oranla.
    private const val STROKE = 0.14f
    private const val BOX_PAD_X = 0.4f
    private const val BOX_PAD_Y = 0.22f
    private const val BOX_RADIUS = 0.3f
    private const val LINE_SPACING = 1.05f
}
