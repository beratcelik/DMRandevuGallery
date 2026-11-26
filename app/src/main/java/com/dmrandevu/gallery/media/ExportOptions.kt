package com.dmrandevu.gallery.media

import com.dmrandevu.gallery.media.censor.CensorWindow
import com.dmrandevu.gallery.media.speech.SpeechSource
import com.dmrandevu.gallery.media.subtitle.SubtitleStyle
import com.dmrandevu.gallery.media.watermark.Watermark

/**
 * What should be changed about a video on its way out of the app.
 *
 * All off by default: an untouched video is delivered by streaming it straight through, which is
 * far quicker than the decode-and-re-encode any of these needs.
 */
data class ExportOptions(
    val blurFaces: Boolean = false,
    val blurPlates: Boolean = false,
    /** Account handle to burn into the picture and how it looks, or null to leave the video unmarked. */
    val watermark: Watermark? = null,
    /**
     * Konuşmayı yazıya döküp bu biçimde videoya bas, ya da null. Biplenen kelimeler altyazıda
     * yıldızlı.
     */
    val subtitles: SubtitleStyle? = null,
    /**
     * Videonun konuşmasının nereden alınacağı (sunucu, ElevenLabs Scribe). Altyazı da küfür
     * filtresi de buna dayanıyor; ikisinden biri istenip bu yoksa dışa aktarma bozuluyor.
     */
    val speech: SpeechSource? = null,
    /** Beep over Turkish swearing, leaving the background sound playing underneath. */
    val censorAudio: Boolean = false,
    /** Whether milder insults are beeped too, or only outright profanity. */
    val censorInsults: Boolean = false,
) {
    val changesNothing: Boolean
        get() = !blurFaces && !blurPlates && watermark == null && subtitles == null && !censorAudio

    companion object {
        val NONE = ExportOptions()
    }
}
