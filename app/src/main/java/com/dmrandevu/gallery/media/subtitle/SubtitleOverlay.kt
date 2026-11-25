package com.dmrandevu.gallery.media.subtitle

import android.graphics.Bitmap
import androidx.media3.common.OverlaySettings
import androidx.media3.common.util.Size
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.BitmapOverlay
import androidx.media3.effect.StaticOverlaySettings

/**
 * Altyazıları dışa aktarılan videoya basar.
 *
 * Bir altyazı ancak ekrana geldiğinde ([SubtitleRenderer] ile) çiziliyor ve ekranda kaldığı sürece
 * aynı bitmap dönüyor: BitmapOverlay dokuyu yalnızca bitmap değişince yeniden yüklüyor. Hepsini
 * baştan çizmek, "kelime kelime"de her kelime için ayrı bir tam genişlik bitmap demekti.
 */
@UnstableApi
class SubtitleOverlay(
    private val cues: List<SubtitleCue>,
    private val style: SubtitleStyle
) : BitmapOverlay() {

    private var frame = Size(1, 1)
    private var shownKey: Pair<Int, Int>? = null
    private var shown: Bitmap = EMPTY

    override fun configure(videoSize: Size) {
        super.configure(videoSize)
        frame = videoSize
        shownKey = null
    }

    override fun getBitmap(presentationTimeUs: Long): Bitmap {
        val index = SubtitleCues.at(cues, presentationTimeUs) ?: return EMPTY.also {
            shownKey = null
            shown = EMPTY
        }
        val cue = cues[index]
        // Yalnızca "kelime kelime" söylenen kelimeye göre değişiyor; ötekiler bütün altyazı boyunca aynı.
        val word = if (style == SubtitleStyle.WORDS) cue.activeWord(presentationTimeUs) else -1
        val key = index to word
        if (key != shownKey) {
            shown = SubtitleRenderer.render(cue, word, style, frame.width, frame.height)
            shownKey = key
        }
        return shown
    }

    override fun getOverlaySettings(presentationTimeUs: Long): OverlaySettings {
        val bitmap = getBitmap(presentationTimeUs)
        val y = SubtitleLayout.centreY(style, bitmap.height.toDouble() / frame.height)
        return StaticOverlaySettings.Builder()
            .setBackgroundFrameAnchor(0f, y.toFloat())
            .build()
    }

    private companion object {
        /** Altyazı yokken: tek saydam piksel. */
        val EMPTY: Bitmap = Bitmap.createBitmap(1, 1, Bitmap.Config.ARGB_8888)
    }
}
