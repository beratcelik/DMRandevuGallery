package com.dmrandevu.gallery.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import com.dmrandevu.gallery.media.censor.TimedWord
import com.dmrandevu.gallery.media.subtitle.SubtitleCues
import com.dmrandevu.gallery.media.subtitle.SubtitleLayout
import com.dmrandevu.gallery.media.subtitle.SubtitleRenderer
import com.dmrandevu.gallery.media.subtitle.SubtitleStyle
import kotlin.math.roundToInt

/**
 * Seçilen altyazı biçimi, videonun bir karesi üstünde, örnek bir cümleyle.
 *
 * Örnek cümle dışa aktarmanın yolundan geçiyor: [SubtitleCues] onu altyazılara bölüyor (kelime
 * kelimede yalnızca ilk birkaç kelime görünüyor, ikincisi "söyleniyor"), [SubtitleRenderer]
 * çiziyor, [SubtitleLayout] yerleştiriyor.
 */
@Composable
fun SubtitlePreview(style: SubtitleStyle, sample: String, frame: PreviewFrame?, modifier: Modifier = Modifier) {
    val cue = remember(style, sample) {
        val words = sample.split(' ').filter { it.isNotBlank() }.mapIndexed { i, word ->
            TimedWord(word, i * WORD_US, i * WORD_US + WORD_US * 3 / 4)
        }
        SubtitleCues.build(words, style).firstOrNull()
    }
    FramePreview(frame, modifier) { videoWidth, videoHeight ->
        cue ?: return@FramePreview
        val activeWord = if (style == SubtitleStyle.WORDS) minOf(1, cue.words.size - 1) else -1
        // Önizleme durağan; Canvas yalnızca boyu ya da biçim değişince yeniden çiziyor.
        val bitmap = SubtitleRenderer.render(cue, activeWord, style, videoWidth, videoHeight).asImageBitmap()
        val scale = size.width / videoWidth
        val drawWidth = bitmap.width * scale
        val drawHeight = bitmap.height * scale
        val y = SubtitleLayout.centreY(style, bitmap.height.toDouble() / videoHeight)
        val centreY = size.height / 2 * (1 - y.toFloat())
        drawImage(
            image = bitmap,
            dstOffset = IntOffset(
                ((size.width - drawWidth) / 2).roundToInt(),
                (centreY - drawHeight / 2).roundToInt()
            ),
            dstSize = IntSize(drawWidth.roundToInt(), drawHeight.roundToInt()),
            filterQuality = FilterQuality.High
        )
    }
}

/** Örnek cümlede kelimeler arası süre. */
private const val WORD_US = 400_000L
