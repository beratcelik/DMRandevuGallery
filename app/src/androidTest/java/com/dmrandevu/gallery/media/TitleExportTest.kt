package com.dmrandevu.gallery.media

import android.graphics.Bitmap
import android.graphics.Color
import android.media.MediaMetadataRetriever
import androidx.media3.common.util.UnstableApi
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.dmrandevu.gallery.media.censor.AudioCensor
import com.dmrandevu.gallery.media.censor.CensorModels
import com.dmrandevu.gallery.media.title.TitleStyle
import com.dmrandevu.gallery.media.title.VideoTitle
import kotlinx.coroutines.runBlocking
import okhttp3.OkHttpClient
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/**
 * Başlık gerçekten videoya basılıyor mu: üstteki bantta, ilk saniyelerde, biçimin renginde — ve
 * dört saniyeden sonra kalkmış mı.
 *
 * Örnek klip [WatermarkExportTest]'inki; yoksa atlanıyor. Dışa aktarılanlar uygulamanın kendi
 * klasöründe kalıyor (`adb pull /sdcard/Android/data/ai.cheto.gallery/files/titles/`), efekte
 * gözle de bakılabilsin diye.
 */
@UnstableApi
@RunWith(AndroidJUnit4::class)
class TitleExportTest {

    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val sample = File(context.getExternalFilesDir(null), "faceblur_test.mp4")
    private val out = File(context.getExternalFilesDir(null), "titles").apply { mkdirs() }
    private val text = "Sonunda Kaynakçılar\nÖğrenci çocukları da\nİsyan ettirdi!"

    @Test
    fun bracketIsWhiteBoxesBesideARedBar() = runBlocking {
        val frames = exportAndGrab(TitleStyle.BRACKET)
        assertTrue("no red bar (${frames.gain(::red)})", frames.gain(::red) > 2_000)
        assertTrue("no white boxes (${frames.gain(::white)})", frames.gain(::white) > 20_000)
        frames.assertGone()
    }

    @Test
    fun highlightIsYellow() = runBlocking {
        val frames = exportAndGrab(TitleStyle.HIGHLIGHT)
        assertTrue("no yellow (${frames.gain(::yellow)})", frames.gain(::yellow) > 20_000)
        frames.assertGone()
    }

    @Test
    fun popIsWhiteLettering() = runBlocking {
        val frames = exportAndGrab(TitleStyle.POP)
        assertTrue("no lettering (${frames.gain(::white)})", frames.gain(::white) > 5_000)
        frames.assertGone()
    }

    @Test
    fun flashIsRedBoxes() = runBlocking {
        val frames = exportAndGrab(TitleStyle.FLASH)
        assertTrue("no red boxes (${frames.gain(::red)})", frames.gain(::red) > 20_000)
        frames.assertGone()
    }

    /** Kaynağın ve dışa aktarılanın karesi, başlık dururken (2 sn) ve kalktıktan sonra (4,6 sn). */
    private class Frames(val before: Bitmap, val shown: Bitmap, val beforeLate: Bitmap, val late: Bitmap) {
        /** Başlık bandında, [test]'e uyan piksel artışı. */
        fun gain(test: (Int, Int, Int) -> Boolean): Int = count(shown, test) - count(before, test)

        fun assertGone() {
            listOf(::red, ::yellow).forEach { test ->
                val left = count(late, test) - count(beforeLate, test)
                assertTrue("title still there after four seconds ($left)", left < 1_500)
            }
        }
    }

    private suspend fun exportAndGrab(style: TitleStyle): Frames {
        assumeTrue("No sample video at ${sample.path}", sample.exists())
        val input = File(context.cacheDir, "title_input.mp4").also { sample.copyTo(it, true) }
        val output = File(out, "title_${style.id}.mp4").also { it.delete() }
        val result = VideoExporter(context, AudioCensor(context, CensorModels(context, OkHttpClient())))
            .export(input, output, ExportOptions(title = VideoTitle(text, style))) {}
        assertTrue("A title has to re-encode; got $result", result is VideoExporter.Result.Exported)
        return Frames(frameAt(input, 2_000), frameAt(output, 2_000), frameAt(input, 4_600), frameAt(output, 4_600))
    }

    private fun frameAt(file: File, ms: Long): Bitmap {
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(file.absolutePath)
            retriever.getFrameAtTime(ms * 1_000, MediaMetadataRetriever.OPTION_CLOSEST)!!
        } finally {
            retriever.release()
        }
    }

    private companion object {
        fun red(r: Int, g: Int, b: Int) = r > 190 && g < 60 && b < 60
        fun white(r: Int, g: Int, b: Int) = r > 235 && g > 235 && b > 235
        fun yellow(r: Int, g: Int, b: Int) = r > 200 && g > 170 && b < 80

        /** Başlığın bandı: karenin üstten %10'u ile %45'i arası. */
        fun count(frame: Bitmap, test: (Int, Int, Int) -> Boolean): Int {
            var n = 0
            for (y in (frame.height * 0.10f).toInt() until (frame.height * 0.45f).toInt()) {
                for (x in 0 until frame.width) {
                    val p = frame.getPixel(x, y)
                    if (test(Color.red(p), Color.green(p), Color.blue(p))) n++
                }
            }
            return n
        }
    }
}
