package com.dmrandevu.gallery.media

import com.dmrandevu.gallery.media.censor.CensorWindow
import com.dmrandevu.gallery.media.subtitle.SubtitleRequest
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
    /** Whether the plate pass runs at the quicker, less thorough setting. */
    val fastPlates: Boolean = true,
    /** Account handle to burn into the picture and how it looks, or null to leave the video unmarked. */
    val watermark: Watermark? = null,
    /**
     * Konuşmayı yazıya döküp bu biçimde videoya bas, ya da null. Biplenen kelimeler altyazıda
     * yıldızlı.
     */
    val subtitles: SubtitleRequest? = null,
    /** Beep over Turkish swearing, leaving the background sound playing underneath. */
    val censorAudio: Boolean = false,
    /** Whether milder insults are beeped too, or only outright profanity. */
    val censorInsults: Boolean = false,
    /** Beep only what was marked by hand, without listening to the video at all. */
    val censorByHand: Boolean = false,
    /**
     * Stretches the operator marked by hand, which are beeped whatever the recognizer makes of
     * them. On a clip it cannot place these are the only thing standing between the swearing and
     * Instagram.
     */
    val manualWindows: List<CensorWindow> = emptyList()
) {
    val changesNothing: Boolean
        get() = !blurFaces && !blurPlates && watermark == null && subtitles == null && !censorAudio

    companion object {
        val NONE = ExportOptions()
    }
}
