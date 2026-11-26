package com.dmrandevu.gallery.media

import android.util.Log
import androidx.media3.common.util.UnstableApi
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import com.dmrandevu.gallery.media.censor.AudioCensor
import com.dmrandevu.gallery.media.censor.CensorModels
import com.dmrandevu.gallery.media.censor.TimedWord
import com.dmrandevu.gallery.media.speech.SpeechSource
import com.dmrandevu.gallery.media.speech.Transcriber
import com.dmrandevu.gallery.media.subtitle.SubtitleStyle
import com.dmrandevu.gallery.media.watermark.Watermark
import com.dmrandevu.gallery.media.watermark.WatermarkLook
import com.dmrandevu.gallery.media.watermark.WatermarkStyle
import kotlinx.coroutines.runBlocking
import okhttp3.OkHttpClient
import org.json.JSONArray
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import org.junit.runner.RunWith
import java.io.File

/**
 * gallery.cheto.ai'nin ve mağaza görsellerinin "önce / sonra" klipleri: her filtre, uygulamanın
 * kendi dışa aktarma hattından geçiyor (ML Kit yüz, ONNX plaka, filigran, altyazı, bip).
 *
 * NEDEN UYGULAMANIN KENDİ HATTI: sayfa "uygulama bunu yapar" diyor. Aynı görünümü masaüstünde
 * taklit etmek, uygulamanın gerçekte verdiğinden daha iyi (ya da başka) bir sonuç gösterebilirdi.
 *
 * Klipler stok videolar, depoya girmiyor. Diğer enstrümantasyon testleri gibi elle konuyor:
 *
 *     adb push face.mp4 plate.mp4 watermark.mp4 subtitles.mp4 censor.mp4 \
 *         subtitles.words.json censor.words.json /data/local/tmp/landing/
 *
 * `*.words.json`, sunucunun /admin/transcribe'ının Scribe'dan aldığı biçimde zamanlı kelimeler
 * (`[{text, startMs, endMs}]`); test ağdan konuşma istemiyor. Çıktılar uygulamanın kendi
 * klasörüne yazılıyor (adb pull /sdcard/Android/data/ai.cheto.gallery/files/landing/). Klibi
 * olmayan dışa aktarma atlanıyor.
 */
@UnstableApi
@RunWith(AndroidJUnit4::class)
class LandingClipsExport {

    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val dir = File("/data/local/tmp/landing")
    private val out = File(context.getExternalFilesDir(null), "landing").apply { mkdirs() }
    private val models = CensorModels(context, OkHttpClient())

    @Test
    fun faces() = export("face", ExportOptions(blurFaces = true))

    @Test
    fun plates() = export("plate", ExportOptions(blurPlates = true, fastPlates = false))

    @Test
    fun watermark() = export(
        "watermark",
        ExportOptions(watermark = Watermark("cheto.ai", WatermarkStyle(look = WatermarkLook.YELLOW)))
    )

    @Test
    fun subtitles() = export("subtitles", ExportOptions(subtitles = SubtitleStyle.WORDS, speech = SOURCE))

    /** Bip ve altyazı birlikte: biplenen kelime altyazıda da yıldızlı görünüyor. */
    @Test
    fun censor() = runBlocking {
        assumeTrue("no clip", File(dir, "censor.mp4").exists())
        models.ensureAvailable { }
        export("censor", ExportOptions(censorAudio = true, subtitles = SubtitleStyle.BOXED, speech = SOURCE))
    }

    private fun export(name: String, options: ExportOptions) = runBlocking {
        val input = File(dir, "$name.mp4")
        assumeTrue("no clip at ${input.path}", input.exists())
        val output = File(out, "$name.mp4").also { it.delete() }
        val started = System.currentTimeMillis()
        val result = VideoExporter(context, AudioCensor(context, models), wordsOf(name))
            .export(input, output, options) { Log.i(TAG, "$name $it%") }
        Log.i(TAG, "$name: $result in ${System.currentTimeMillis() - started} ms")
        assertTrue("$name changed nothing: $result", result is VideoExporter.Result.Exported)
    }

    /** Kelimeler klibin yanındaki JSON'dan; yoksa konuşma istenmemiş demektir. */
    private fun wordsOf(name: String) = Transcriber { _, _ ->
        val json = JSONArray(File(dir, "$name.words.json").readText())
        (0 until json.length()).map { i ->
            val w = json.getJSONObject(i)
            TimedWord(w.getString("text"), w.getLong("startMs") * 1000, w.getLong("endMs") * 1000)
        }
    }

    private companion object {
        const val TAG = "LandingClips"
        val SOURCE = SpeechSource("test://landing", "landing")
    }
}
