package com.dmrandevu.gallery.media

import android.graphics.Bitmap
import android.graphics.Color
import android.media.MediaMetadataRetriever
import androidx.media3.common.util.UnstableApi
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.dmrandevu.gallery.media.censor.AudioCensor
import com.dmrandevu.gallery.media.censor.CensorModels
import com.dmrandevu.gallery.media.censor.TimedWord
import com.dmrandevu.gallery.media.subtitle.SubtitleRequest
import com.dmrandevu.gallery.media.subtitle.SubtitleStyle
import com.dmrandevu.gallery.media.subtitle.Transcriber
import kotlinx.coroutines.runBlocking
import okhttp3.OkHttpClient
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/**
 * Altyazı gerçekten videoya basılıyor mu, ve doğru yere mi.
 *
 * Konuşmanın kendisi sunucudan geliyor; testler onun yerine sahte bir [Transcriber] koyuyor, çünkü
 * sınanan şey altyazının çizilip doğru yere basılması — ne ağa ne konuşmalı bir klibe gerek var.
 *
 * Görüntü testleri [WatermarkExportTest]'in örnek klibini kullanıyor; o da yoksa atlanıyor.
 */
@UnstableApi
@RunWith(AndroidJUnit4::class)
class SubtitleExportTest {

    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val sample = File(context.getExternalFilesDir(null), "faceblur_test.mp4")
    private val models = CensorModels(context, OkHttpClient())

    /** İlk üç saniye boyunca konuşulan altı kelime. */
    private val fakeWords = Transcriber { _, _ ->
        "bugün trafikte kırmızı ışıkta geçen bir araç".split(' ').mapIndexed { i, word ->
            TimedWord(word, i * 450_000L, i * 450_000L + 400_000L)
        }
    }

    @Test
    fun classicSubtitlesAreBurnedInAboveTheBottomBand() = runBlocking {
        assumeTrue("No sample video at ${sample.path}", sample.exists())
        val (before, after) = exportAndGrab(SubtitleStyle.CLASSIC, fakeWords, "sub_classic.mp4")

        // Beyaz yazı ve siyah kontur: altyazının durduğu bantta beyaz piksel belirgin biçimde artıyor,
        // karenin üst yarısında artmıyor.
        val bandGain = whitePixels(after, 0.55f, 0.78f) - whitePixels(before, 0.55f, 0.78f)
        val topGain = whitePixels(after, 0f, 0.5f) - whitePixels(before, 0f, 0.5f)
        assertTrue("No subtitle in the lower band (gain $bandGain)", bandGain > 1_500)
        assertTrue("Subtitle pixels in the top half (gain $topGain)", topGain < bandGain / 10)
    }

    @Test
    fun wordsStyleHighlightsTheWordBeingSaid() = runBlocking {
        assumeTrue("No sample video at ${sample.path}", sample.exists())
        val (before, after) = exportAndGrab(SubtitleStyle.WORDS, fakeWords, "sub_words.mp4")
        // Saniye 1'de ikinci altyazının bir kelimesi söyleniyor: sarı.
        val yellowGain = yellowPixels(after) - yellowPixels(before)
        assertTrue("No highlighted word (gain $yellowGain)", yellowGain > 500)
    }

    private suspend fun exportAndGrab(
        style: SubtitleStyle,
        transcriber: Transcriber,
        name: String
    ): Pair<Bitmap, Bitmap> {
        val input = File(context.cacheDir, "sub_input.mp4").also { sample.copyTo(it, true) }
        val output = File(context.cacheDir, name).also { it.delete() }
        val result = VideoExporter(context, AudioCensor(context, models), transcriber).export(
            input, output, ExportOptions(subtitles = SubtitleRequest(style, "test://clip", "test"))
        ) {}
        assertTrue("Subtitles have to re-encode; got $result", result is VideoExporter.Result.Exported)
        return frameAt(input) to frameAt(output)
    }

    private fun frameAt(file: File): Bitmap {
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(file.absolutePath)
            retriever.getFrameAtTime(1_000_000, MediaMetadataRetriever.OPTION_CLOSEST)!!
        } finally {
            retriever.release()
        }
    }

    private fun whitePixels(frame: Bitmap, from: Float, to: Float): Int =
        count(frame, from, to) { r, g, b -> r > 235 && g > 235 && b > 235 }

    private fun yellowPixels(frame: Bitmap): Int =
        count(frame, 0f, 1f) { r, g, b -> r > 200 && g > 170 && b < 80 }

    private fun count(frame: Bitmap, from: Float, to: Float, test: (Int, Int, Int) -> Boolean): Int {
        var n = 0
        for (y in (frame.height * from).toInt() until (frame.height * to).toInt()) {
            for (x in 0 until frame.width) {
                val p = frame.getPixel(x, y)
                if (test(Color.red(p), Color.green(p), Color.blue(p))) n++
            }
        }
        return n
    }
}
