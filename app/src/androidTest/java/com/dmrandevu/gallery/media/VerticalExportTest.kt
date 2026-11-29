package com.dmrandevu.gallery.media

import android.graphics.Bitmap
import android.graphics.Color
import android.media.MediaMetadataRetriever
import androidx.media3.common.util.UnstableApi
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.dmrandevu.gallery.media.censor.AudioCensor
import com.dmrandevu.gallery.media.censor.CensorModels
import com.dmrandevu.gallery.media.frame.VerticalFill
import com.dmrandevu.gallery.media.title.TitlePosition
import com.dmrandevu.gallery.media.title.TitleStyle
import com.dmrandevu.gallery.media.title.VideoTitle
import kotlinx.coroutines.runBlocking
import okhttp3.OkHttpClient
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File
import kotlin.math.abs

/**
 * 9:16 dışa aktarma: yatay bir video 1080×1920 bir kareye ortalanıyor, bantlar seçilen dolguda;
 * zaten dikey olan video hiç yeniden kodlanmıyor.
 *
 * Yatay örnek klip elle konuyor (müşteri videosu değil, herhangi bir 16:9 klip):
 *
 *     adb push landscape.mp4 /sdcard/Android/data/ai.cheto.gallery/files/landscape_test.mp4
 *
 * Dikey örnek [WatermarkExportTest]'inki. Klibi olmayan test atlanıyor. Çıktılar
 * `files/vertical/`'da kalıyor, gözle de bakılabilsin diye.
 */
@UnstableApi
@RunWith(AndroidJUnit4::class)
class VerticalExportTest {

    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val landscape = File(context.getExternalFilesDir(null), "landscape_test.mp4")
    private val portrait = File(context.getExternalFilesDir(null), "faceblur_test.mp4")
    private val out = File(context.getExternalFilesDir(null), "vertical").apply { mkdirs() }

    @Test
    fun blackBarsAboveAndBelow() = runBlocking {
        val frame = exportLandscape(VerticalFill.BLACK)
        assertTrue("bars are not black", share(frame, 0.05f, 0.25f) { r, g, b -> r < 20 && g < 20 && b < 20 } > 0.98)
        assertTrue("bars are not black", share(frame, 0.75f, 0.95f) { r, g, b -> r < 20 && g < 20 && b < 20 } > 0.98)
        // Ortadaki video duruyor: siyah değil.
        assertTrue("the video is missing", share(frame, 0.40f, 0.60f) { r, g, b -> r < 20 && g < 20 && b < 20 } < 0.5)
    }

    @Test
    fun whiteBars() = runBlocking {
        val frame = exportLandscape(VerticalFill.WHITE)
        assertTrue("bars are not white", share(frame, 0.05f, 0.25f) { r, g, b -> r > 235 && g > 235 && b > 235 } > 0.98)
    }

    @Test
    fun blurredBarsCarryThePicture() = runBlocking {
        val frame = exportLandscape(VerticalFill.BLUR)
        // Ne düz siyah ne düz beyaz: videonun kendisi, bulanık.
        val flat = share(frame, 0.05f, 0.25f) { r, g, b -> (r < 20 && g < 20 && b < 20) || (r > 235 && g > 235 && b > 235) }
        assertTrue("bars are flat ($flat)", flat < 0.2)
        assertTrue("bars are not soft", meanStep(frame, 0.05f, 0.25f) < meanStep(frame, 0.40f, 0.60f))
    }

    @Test
    fun aTitleSitsInTheBarAboveTheVideo() = runBlocking {
        // Videonun üstünde bant kalıyorsa başlık oraya, videonun hemen üstüne iniyor (TitleLayout.autoTop).
        val frame = exportLandscape(
            VerticalFill.BLACK,
            ExportOptions(title = VideoTitle("Köprüde zincirleme kaza", TitleStyle.FLASH), vertical = VerticalFill.BLACK),
            "vertical_title.mp4"
        )
        val red: (Int, Int, Int) -> Boolean = { r, g, b -> r > 190 && g < 60 && b < 60 }
        // Video 656..1264 arasında (karenin %34'ü ile %66'sı).
        assertTrue("no title in the bar", share(frame, 0.12f, 0.34f, red) > 0.01)
        assertTrue("the title is on the picture", share(frame, 0.35f, 0.65f, red) < 0.001)
    }

    @Test
    fun aDraggedTitleStaysWhereItWasPut() = runBlocking {
        // Elle verilen yer çerçevenin oranı: alt banda konan başlık orada çıkıyor.
        val title = VideoTitle("Köprüde zincirleme kaza", TitleStyle.FLASH, TitlePosition(0.1, 0.75))
        val frame = exportLandscape(
            VerticalFill.BLACK,
            ExportOptions(title = title, vertical = VerticalFill.BLACK),
            "vertical_title_dragged.mp4"
        )
        val red: (Int, Int, Int) -> Boolean = { r, g, b -> r > 190 && g < 60 && b < 60 }
        assertTrue("no title in the lower bar", share(frame, 0.74f, 0.90f, red) > 0.01)
        assertTrue("the title is still at the top", share(frame, 0.05f, 0.66f, red) < 0.001)
    }

    @Test
    fun anAlreadyVerticalVideoIsNotReencoded() = runBlocking {
        assumeTrue("No sample video at ${portrait.path}", portrait.exists())
        val output = File(out, "untouched.mp4").also { it.delete() }
        val result = exporter().export(portrait, output, ExportOptions(vertical = VerticalFill.BLUR)) {}
        assertEquals(VideoExporter.Result.NothingToDo, result)
    }

    private suspend fun exportLandscape(
        fill: VerticalFill,
        options: ExportOptions = ExportOptions(vertical = fill),
        name: String = "vertical_${fill.id}.mp4"
    ): Bitmap {
        assumeTrue("No landscape sample at ${landscape.path}", landscape.exists())
        val output = File(out, name).also { it.delete() }
        val result = exporter().export(landscape, output, options) {}
        assertTrue("A landscape video has to be reframed; got $result", result is VideoExporter.Result.Exported)
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(output.absolutePath)
            val w = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)!!.toInt()
            val h = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)!!.toInt()
            val rotation = retriever.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION)?.toInt() ?: 0
            val (uw, uh) = if (rotation % 180 == 0) w to h else h to w
            assertEquals("not 1080 wide", 1080, uw)
            assertEquals("not 1920 tall", 1920, uh)
            retriever.getFrameAtTime(2_000_000, MediaMetadataRetriever.OPTION_CLOSEST)!!
        } finally {
            retriever.release()
        }
    }

    private fun exporter() = VideoExporter(context, AudioCensor(context, CensorModels(context, OkHttpClient())))

    /** Karenin [from]..[to] yükseklik bandındaki piksellerin [test]'e uyan payı. */
    private fun share(frame: Bitmap, from: Float, to: Float, test: (Int, Int, Int) -> Boolean): Double {
        var hits = 0
        var all = 0
        for (y in (frame.height * from).toInt() until (frame.height * to).toInt() step 2) {
            for (x in 0 until frame.width step 2) {
                val p = frame.getPixel(x, y)
                if (test(Color.red(p), Color.green(p), Color.blue(p))) hits++
                all++
            }
        }
        return hits.toDouble() / all
    }

    /** Yan yana piksellerin ortalama parlaklık farkı: keskin görüntüde büyük, bulanıkta küçük. */
    private fun meanStep(frame: Bitmap, from: Float, to: Float): Double {
        var sum = 0.0
        var n = 0
        for (y in (frame.height * from).toInt() until (frame.height * to).toInt() step 3) {
            for (x in 1 until frame.width) {
                sum += abs(luma(frame.getPixel(x, y)) - luma(frame.getPixel(x - 1, y)))
                n++
            }
        }
        return sum / n
    }

    private fun luma(p: Int) = 0.299 * Color.red(p) + 0.587 * Color.green(p) + 0.114 * Color.blue(p)
}
