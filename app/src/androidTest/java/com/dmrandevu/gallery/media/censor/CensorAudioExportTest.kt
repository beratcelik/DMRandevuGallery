package com.dmrandevu.gallery.media.censor

import android.media.MediaExtractor
import android.media.MediaFormat
import android.util.Log
import androidx.media3.common.util.UnstableApi
import androidx.test.platform.app.InstrumentationRegistry
import com.dmrandevu.gallery.media.ExportOptions
import com.dmrandevu.gallery.media.VideoExporter
import com.dmrandevu.gallery.media.speech.SpeechSource
import com.dmrandevu.gallery.media.speech.Transcriber
import kotlinx.coroutines.runBlocking
import okhttp3.OkHttpClient
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import java.io.File
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.sin

/**
 * The whole censor path over a real clip, on the phone that has to run it.
 *
 * The clip is one of the operator's own, pushed to /data/local/tmp/censor_test.mp4 rather than
 * committed — it is a customer's video. It contains "Amına kodumun" at about 30.7 s, the phrase
 * the timings were measured against by cutting the audio by hand. Skips when it is not there.
 *
 * The transcript is the one ElevenLabs Scribe returned for these very clips (2026-11-25), fixed
 * here rather than fetched: the test is about where the beep lands given what the server says, and
 * must not depend on the network or a key.
 */
@UnstableApi
class CensorAudioExportTest {

    private val context = InstrumentationRegistry.getInstrumentation().targetContext
    private val models = CensorModels(context, OkHttpClient())

    /** What the server hands back for a clip, as Scribe timed it. */
    private fun scribe(words: List<TimedWord>) = Transcriber { _, _ -> words }
    private val source = SpeechSource("test://censor", "test")

    @Test
    fun beepsTheSwearingAndLeavesTheRestAlone() = runBlocking {
        val input = File("/data/local/tmp/censor_test.mp4")
        assumeTrue("no test clip", input.exists())
        assumeTrue("separation model not installed", models.allInstalled)

        val output = File(context.cacheDir, "censored.mp4")
        output.delete()

        val startedAt = System.currentTimeMillis()
        val result = VideoExporter(context, AudioCensor(context, models), scribe(SWEARING)).export(
            input, output, ExportOptions(censorAudio = true, speech = source)
        ) { Log.i(TAG, "progress $it") }
        Log.i(TAG, "export took ${System.currentTimeMillis() - startedAt} ms")

        val exported = result as? VideoExporter.Result.Exported
        assertTrue("nothing was censored: $result", exported != null)
        val windows = exported!!.censored.orEmpty()
        Log.i(TAG, "windows: " + windows.joinToString { "${it.startUs / 1000}-${it.endUs / 1000}ms" })
        assertTrue("no censor windows", windows.isNotEmpty())

        // The phrase the spike located, verified by cutting the audio at those times and hearing
        // exactly it. Containment, not overlap: the first version of this test asked only that
        // some window touch the phrase, and passed while the beep sat 700 ms early — which is
        // what the operator heard and the test did not.
        val knownFrom = 30_680_000L
        val knownTo = 31_780_000L
        val covering = windows.filter { it.startUs <= knownFrom && it.endUs >= knownTo }
        assertTrue(
            "no window covers ${knownFrom / 1000}-${knownTo / 1000}ms; got " +
                windows.joinToString { "${it.startUs / 1000}-${it.endUs / 1000}" },
            covering.isNotEmpty()
        )
        // And not by being enormous. The phrase is 1.1 s and the beep should be about 1.4 s:
        // measured, not padded out to be safe. Beeping two seconds to be sure of covering it was
        // an earlier behaviour and the operator rejected it.
        assertTrue(
            "the covering window is too wide: " +
                covering.joinToString { "${(it.endUs - it.startUs) / 1000}ms" },
            covering.any { it.endUs - it.startUs < 1_600_000 }
        )

        assertTrue("no output", output.exists() && output.length() > 0)
        assertVideoIntact(input, output)
        assertBeepInside(output, windows)
    }

    @Test
    fun aClipWithNoSwearingIsLeftCompletelyAlone() = runBlocking {
        val input = File("/data/local/tmp/censor_clean.mp4")
        assumeTrue("no clean clip", input.exists())
        assumeTrue("separation model not installed", models.allInstalled)

        val output = File(context.cacheDir, "clean.mp4")
        output.delete()

        val result = VideoExporter(context, AudioCensor(context, models), scribe(CLEAN)).export(
            input, output, ExportOptions(censorAudio = true, speech = source)
        ) {}

        // Nothing to censor and no picture filter, so the original is handed over untouched
        // rather than re-encoded to change nothing.
        assertEquals(VideoExporter.Result.NothingToDo, result)
    }

    /** The picture and the track layout have to survive the audio being rebuilt. */
    private fun assertVideoIntact(input: File, output: File) {
        val before = probe(input)
        val after = probe(output)
        assertEquals("width", before.width, after.width)
        assertEquals("height", before.height, after.height)
        assertEquals("rotation", before.rotation, after.rotation)
        assertTrue("audio track missing", after.hasAudio)
        assertTrue(
            "duration moved: ${before.durationUs} to ${after.durationUs}",
            abs(before.durationUs - after.durationUs) < 500_000
        )
    }

    /**
     * Listens for the beep where it should be, and for its absence where it should not.
     *
     * A Goertzel filter at 1 kHz rather than a full transform: one bin is all this needs, and the
     * question is only whether that bin dominates.
     */
    private fun assertBeepInside(output: File, windows: List<CensorWindow>) = runBlocking {
        val audio = AudioTrackDecoder().decode(output) {} ?: error("exported file has no audio")
        val window = windows.first()

        val inside = goertzelShare(audio, window.startUs, window.endUs)
        // Well clear of the window, and of the crossfades at its edges.
        val outsideFrom = (window.endUs + 2_000_000).coerceAtMost(audio.durationUs - 1_000_000)
        val outside = goertzelShare(audio, outsideFrom, outsideFrom + 800_000)

        Log.i(TAG, "1 kHz share inside=$inside outside=$outside")
        assertTrue("no beep inside the window (share $inside)", inside > 0.2)
        assertTrue(
            "the beep leaked outside the window (inside $inside, outside $outside)",
            inside > outside * 10
        )
    }

    /** How much of the energy in a stretch sits at 1 kHz. */
    private fun goertzelShare(
        audio: AudioTrackDecoder.DecodedAudio,
        fromUs: Long,
        toUs: Long
    ): Double {
        val channels = audio.channelCount
        val from = (fromUs * audio.sampleRate / 1_000_000L).toInt()
        val to = (toUs * audio.sampleRate / 1_000_000L).toInt()
        val count = to - from
        if (count <= 0) return 0.0

        val k = 2.0 * cos(2.0 * Math.PI * PcmOps.BEEP_HZ / audio.sampleRate)
        var s1 = 0.0
        var s2 = 0.0
        var total = 0.0
        for (i in 0 until count) {
            val index = (from + i) * channels
            if (index >= audio.samples.size) break
            val sample = audio.samples[index] / 32768.0
            val s0 = sample + k * s1 - s2
            s2 = s1
            s1 = s0
            total += sample * sample
        }
        val power = s1 * s1 + s2 * s2 - k * s1 * s2
        return if (total > 0) (power / count) / (total / count) else 0.0
    }

    private class Probe(
        val width: Int,
        val height: Int,
        val rotation: Int,
        val durationUs: Long,
        val hasAudio: Boolean
    )

    private fun probe(file: File): Probe {
        val extractor = MediaExtractor()
        try {
            extractor.setDataSource(file.absolutePath)
            var width = 0
            var height = 0
            var rotation = 0
            var durationUs = 0L
            var hasAudio = false
            for (i in 0 until extractor.trackCount) {
                val format = extractor.getTrackFormat(i)
                val mime = format.getString(MediaFormat.KEY_MIME).orEmpty()
                if (format.containsKey(MediaFormat.KEY_DURATION)) {
                    durationUs = maxOf(durationUs, format.getLong(MediaFormat.KEY_DURATION))
                }
                when {
                    mime.startsWith("video/") -> {
                        width = format.getInteger(MediaFormat.KEY_WIDTH)
                        height = format.getInteger(MediaFormat.KEY_HEIGHT)
                        if (format.containsKey(MediaFormat.KEY_ROTATION)) {
                            rotation = format.getInteger(MediaFormat.KEY_ROTATION)
                        }
                    }

                    mime.startsWith("audio/") -> hasAudio = true
                }
            }
            return Probe(width, height, rotation, durationUs, hasAudio)
        } finally {
            extractor.release()
        }
    }

    private companion object {
        const val TAG = "CensorExport"

        fun W(text: String, startMs: Long, endMs: Long) = TimedWord(text, startMs * 1_000, endMs * 1_000)

        /** Scribe on censor_test.mp4. */
        val SWEARING = listOf(
            W("Gel", 10420, 10560),
            W("buraya", 10600, 10760),
            W("gel,", 10800, 10900),
            W("gel", 11120, 11260),
            W("buraya", 11300, 11480),
            W("gel.", 11520, 11660),
            W("Yaptığın,", 15280, 15780),
            W("yaptığın", 15920, 16280),
            W("doğru", 16340, 16600),
            W("bir", 16620, 16740),
            W("hareket", 16780, 17060),
            W("mi?", 17100, 17200),
            W("Oğlum", 17620, 17800),
            W("kaynak", 17860, 18200),
            W("yapıyorsun.", 18220, 18580),
            W("Manyak", 18620, 18980),
            W("mısın", 19000, 19220),
            W("sen?", 19280, 19480),
            W("Lan", 20260, 20420),
            W("kaynak", 20480, 20820),
            W("yapıyor", 20840, 21140),
            W("kaynak.", 21200, 21680),
            W("Sinyal", 22100, 22300),
            W("vermiştin.", 22340, 22720),
            W("Lan", 23200, 23360),
            W("sinyal", 23440, 23720),
            W("verince", 23740, 23960),
            W("kaynak", 24000, 24280),
            W("yapılmıyor", 24300, 24680),
            W("mu?", 24720, 24800),
            W("Bak", 25140, 25280),
            W("dayı", 25400, 25580),
            W("arabada", 25800, 26140),
            W("çocuk", 26200, 26460),
            W("var.", 26480, 26660),
            W("Kafanı", 26920, 27200),
            W("kırarım", 27260, 27560),
            W("senin.", 27620, 27880),
            W("Lan", 28180, 28300),
            W("senin", 28380, 28560),
            W("kafanı", 28620, 28900),
            W("kırarım.", 28980, 29200),
            W("Amına", 30840, 31140),
            W("kodumun", 31180, 31520),
            W("oğlu", 31560, 31760),
            W("seni.", 31840, 32100)
        )

        /** Scribe on censor_clean.mp4: speech, plate numbers, no swearing. */
        val CLEAN = listOf(
            W("Plakaları", 2400, 3120),
            W("net", 3140, 3340),
            W("çek.", 3380, 3580),
            W("Eee", 4260, 4380),
            W("hareket", 4420, 4760),
            W("ediyorsun,", 4820, 5220),
            W("nasıl", 5260, 5440),
            W("çekeyim", 5480, 5740),
            W("plakaları", 5780, 6320),
            W("net?", 6380, 6620),
            W("On", 7160, 7260),
            W("altı", 7340, 7600),
            W("Bursa", 7840, 8320),
            W("Van", 8440, 8720),
            W("Bulavarı", 8900, 9320),
            W("dokuz", 9580, 9880),
            W("yüz", 9900, 10000),
            W("elli", 10060, 10280),
            W("sekiz.", 10360, 10760),
            W("Bu", 10920, 11020),
            W("bir.", 11080, 11400),
            W("Müsaade", 13320, 13940),
            W("et", 13960, 14020),
            W("oğlum.", 14120, 14420),
            W("Altmış", 15880, 16239),
            W("bir", 16280, 16379),
            W("AKN", 16500, 16880),
            W("iki", 16900, 17260),
            W("yüz", 17320, 17420),
            W("otuz", 17420, 17640),
            W("sekiz.", 17660, 18160),
            W("Altmış", 18420, 18700),
            W("bir", 18740, 18860),
            W("AKP", 18920, 19440),
            W("dört", 19520, 19740),
            W("yüz", 19780, 19960),
            W("yirmi", 20000, 20240),
            W("bir.", 20300, 20600),
            W("Yeminle", 21360, 21700),
            W("bakıyorum,", 21740, 22040),
            W("net", 22100, 22220),
            W("çek.", 22280, 22460),
            W("Altmış", 22520, 22820),
            W("bir", 22880, 23000),
            W("AİZ", 23100, 23600),
            W("dokuz", 23940, 24140),
            W("yüz", 24180, 24320),
            W("kırk", 24420, 24680),
            W("bir.", 24760, 24920),
            W("Altmış", 27800, 28100),
            W("bir", 28180, 28320),
            W("SC", 28440, 28600),
            W("dört", 29040, 29280),
            W("yüz", 29320, 29320),
            W("altmış", 29440, 29760),
            W("altı.", 29820, 30220),
            W("Otuz", 30300, 30520),
            W("dokuz", 30580, 30800),
            W("ADK", 30960, 31280),
            W("altı", 31380, 31860),
            W("yüz", 31880, 32060),
            W("yirmi", 32080, 32640),
            W("yedi.", 33420, 33600),
            W("Çek,", 33700, 33700),
            W("çek,", 33700, 33900),
            W("çek,", 33980, 33980),
            W("çek.", 34000, 34180)
        )
    }
}
