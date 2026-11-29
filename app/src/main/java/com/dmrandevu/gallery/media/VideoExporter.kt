package com.dmrandevu.gallery.media

import android.content.Context
import android.media.MediaMetadataRetriever
import android.net.Uri
import android.os.Handler
import android.os.Looper
import androidx.media3.common.Effect
import androidx.media3.common.MediaItem
import androidx.media3.common.audio.AudioProcessor
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.OverlayEffect
import androidx.media3.effect.TextureOverlay
import androidx.media3.transformer.Composition
import androidx.media3.transformer.EditedMediaItem
import androidx.media3.transformer.EditedMediaItemSequence
import androidx.media3.transformer.Effects
import androidx.media3.transformer.ExportException
import androidx.media3.transformer.ExportResult
import androidx.media3.transformer.ProgressHolder
import androidx.media3.transformer.Transformer
import com.dmrandevu.gallery.media.blur.BlurEffect
import com.dmrandevu.gallery.media.blur.BlurTimeline
import com.dmrandevu.gallery.media.blur.FaceFinder
import com.dmrandevu.gallery.media.blur.PlateFinder
import com.dmrandevu.gallery.media.blur.RegionFinder
import com.dmrandevu.gallery.media.blur.RegionScanner
import com.dmrandevu.gallery.media.censor.AudioCensor
import com.dmrandevu.gallery.media.censor.CensorPlan
import com.dmrandevu.gallery.media.censor.CensorWindow
import com.dmrandevu.gallery.media.censor.PatchingAudioProcessor
import com.dmrandevu.gallery.media.censor.ProfanityLexicon
import com.dmrandevu.gallery.media.frame.VerticalFrame
import com.dmrandevu.gallery.media.frame.VerticalFrameEffect
import com.dmrandevu.gallery.media.speech.Transcriber
import com.dmrandevu.gallery.media.subtitle.SubtitleCues
import com.dmrandevu.gallery.media.subtitle.SubtitleOverlay
import com.dmrandevu.gallery.media.title.TitleCanvas
import com.dmrandevu.gallery.media.title.TitleOverlay
import com.dmrandevu.gallery.media.title.titleStage
import com.dmrandevu.gallery.media.watermark.WatermarkOverlay
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import java.io.File
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

/**
 * Re-encodes a video with whatever [ExportOptions] asks for: faces mosaicked, licence plates
 * mosaicked, the account handle drifting across the picture, subtitles, a title, or any combination.
 *
 * Nothing here ever falls back to handing over the untouched video when something was asked for —
 * a silent unprotected export is exactly the failure these options exist to prevent, so a failed
 * pass throws instead.
 */
@UnstableApi
class VideoExporter(
    private val context: Context,
    private val audioCensor: AudioCensor,
    /** Videonun konuşmasını veriyor (altyazı ve küfür filtresi); uygulamada sunucudan (bkz. Transcripts). */
    private val transcriber: Transcriber = Transcriber.NONE
) {

    sealed interface Result {
        /**
         * [file] is the re-encoded video. [blurred] is what the scan actually covered, or null
         * when no blurring was asked for; it is worth handing back rather than re-running, since
         * a second scan would not agree with the first in every detail.
         */
        data class Exported(
            val file: File,
            val blurred: BlurTimeline?,
            /** The stretches that were beeped, or null when no censoring was asked for. */
            val censored: List<CensorWindow>? = null
        ) : Result

        /** Nothing to change, so the input was left alone — the caller delivers it as-is. */
        data object NothingToDo : Result
    }

    class ExportFailedException(message: String, cause: Throwable? = null) :
        Exception(message, cause)

    /**
     * Applies [options] to [input], writing to [output]. [onProgress] reports 0..100. Cancelling
     * the calling coroutine stops the export and removes [output].
     *
     * Every failure surfaces as [ExportFailedException] so callers have one thing to catch and no
     * way to mistake a broken export for a finished one.
     */
    suspend fun export(
        input: File,
        output: File,
        options: ExportOptions,
        onProgress: (Int) -> Unit
    ): Result {
        if (options.changesNothing) return Result.NothingToDo

        val finders = buildList<RegionFinder> {
            if (options.blurFaces) add(FaceFinder())
            if (options.blurPlates) {
                add(PlateFinder(context))
            }
        }

        // Konuşma bir kez alınıyor ve hem küfür filtresi hem altyazı onu kullanıyor. Sunucudan geliyor
        // (bkz. Transcripts); oynatırken zaten alınmışsa bekleme yok, ama çubukta yine kendi payı var.
        val listens = options.subtitles != null || options.censorAudio

        // The analysis passes share the run-up to the encode. One alone takes the whole of it, so
        // switching the others off leaves the old numbers alone.
        val stages = listOf(finders.isNotEmpty(), listens, options.censorAudio).count { it }
        val share = when (stages) {
            0, 1 -> SCAN_SHARE
            2 -> SPLIT_SHARE
            else -> THREE_WAY_SHARE
        }
        val scanShare = if (finders.isEmpty()) 0 else share
        val speechFloor = if (listens) scanShare + share else scanShare
        val censorFloor = if (options.censorAudio) speechFloor + share else speechFloor

        val blurred = if (finders.isEmpty()) {
            null
        } else {
            wrapFailures("Scanning for faces and plates failed") {
                withContext(Dispatchers.Default) {
                    RegionScanner().scan(input, finders) { onProgress((it * scanShare).toInt()) }
                }
            }
        }

        val words = if (!listens) {
            null
        } else {
            wrapFailures("Transcribing the speech failed") {
                // Konuşmanın nereden geleceği bilinmiyorsa durmak gerekiyor: sessizce altyazısız ya da
                // biplenmemiş bir video vermek, bu seçeneklerin önlemek için var olduğu şey.
                val source = options.speech
                    ?: throw ExportFailedException("Subtitles or the censor were asked for without the video's source")
                transcriber.transcribe(input, source).also { onProgress(speechFloor) }
            }
        }

        val plan = if (!options.censorAudio) {
            null
        } else {
            wrapFailures("Censoring the audio failed") {
                audioCensor.analyze(
                    input,
                    tiersFor(options),
                    words = words
                ) { percent ->
                    onProgress(speechFloor + percent * (censorFloor - speechFloor) / 100)
                }
            }
        }

        val cues = options.subtitles?.let { style ->
            wrapFailures("Building the subtitles failed") {
                val heard = requireNotNull(words)
                // Biplenen her kelime altyazıda da yıldızlı; filtre kapalıysa hiçbiri.
                val masked = if (plan == null) {
                    emptySet()
                } else {
                    SubtitleCues.maskedIndices(
                        heard,
                        plan.windows,
                        ProfanityLexicon().hits(heard.map { it.text }, tiersFor(options))
                    )
                }
                SubtitleCues.build(heard, style, masked)
            }
        }

        val effects = buildList<Effect> {
            // An empty timeline means nothing to cover; adding the effect anyway would re-encode
            // the whole video to change nothing.
            if (blurred != null && !blurred.isEmpty) add(BlurEffect(blurred))
            // Videonun dik duruşuyla boyu: 9:16 çerçeve ve başlığın yeri buna bakıyor.
            val (width, height) = if (options.vertical != null || options.title != null) uprightSize(input) else 0 to 0
            // Zaten 9:16 olan videoda çerçeve hiç yok.
            val framed = options.vertical?.takeIf { VerticalFrame.plan(width, height) != null }
            val stage = options.title?.let { titleStage(width, height, options.watermark, framed) }
            val title = options.title?.let { title ->
                TitleOverlay(title) { w, h ->
                    stage?.canvas?.takeIf { it.width == w && it.height == h }
                        ?: TitleCanvas(w, h, WatermarkOverlay.bottomEdge(options.watermark, w, h))
                }
            }
            // Konuşma duyulmadıysa altyazı yok; videonun geri kalanı yine de işleniyor.
            val overlays = buildList<TextureOverlay> {
                if (options.subtitles != null && !cues.isNullOrEmpty()) {
                    add(SubtitleOverlay(cues, options.subtitles))
                }
                // Başlık altyazının üstünde, filigranın altında; "üstte sabit" filigran varsa onun
                // altına iniyor.
                if (title != null && stage?.inFrame != true) add(title)
                // Filigran en üstte: bir altyazı onu örtmesin.
                options.watermark?.let { add(WatermarkOverlay(it)) }
            }
            if (overlays.isNotEmpty()) add(OverlayEffect(overlays))
            // 9:16 çerçeve videoya basılanlardan SONRA: mozaik, altyazı ve filigran videonun kendi
            // karesinde, oynatıcıda görüldüğü gibi; çerçeve yalnızca dolgu ekliyor.
            framed?.let { add(VerticalFrameEffect(it)) }
            // Videonun üstünde bant kalıyorsa başlık çerçeveden de SONRA, o banda basılıyor (sahibi
            // 9:16'yı açınca başlığın siyah alana gelmesini istedi; bkz. TitleLayout.autoTop).
            if (title != null && stage?.inFrame == true) add(OverlayEffect(listOf(title)))
        }
        val processors = buildList<AudioProcessor> {
            if (plan != null && !plan.isEmpty) add(PatchingAudioProcessor(plan))
        }
        // Nothing found anywhere: the caller hands over the original, untouched and un-re-encoded.
        if (effects.isEmpty() && processors.isEmpty()) return Result.NothingToDo

        wrapFailures("Export failed") {
            runExport(input, output, effects, processors, censorFloor, onProgress)
        }
        // Raised here rather than mid-stream: media3 swallows what a processor throws while the
        // encode is running, and a mis-timed beep must fail the export, not ship.
        (processors.firstOrNull() as? PatchingAudioProcessor)?.failureOrNull()?.let {
            output.delete()
            throw ExportFailedException("Censoring the audio failed", it)
        }
        return Result.Exported(output, blurred, plan?.windows)
    }

    /** Videonun dik duruşuyla eni ve boyu; okunamazsa 0×0 (çerçeve o zaman eklenmiyor). */
    private fun uprightSize(file: File): Pair<Int, Int> {
        val retriever = MediaMetadataRetriever()
        return try {
            retriever.setDataSource(file.absolutePath)
            fun meta(key: Int) = retriever.extractMetadata(key)?.toIntOrNull() ?: 0
            val width = meta(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH)
            val height = meta(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT)
            if (meta(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION) % 180 == 0) width to height else height to width
        } catch (e: Exception) {
            0 to 0
        } finally {
            runCatching { retriever.release() }
        }
    }

    private fun tiersFor(options: ExportOptions) = buildSet {
        add(ProfanityLexicon.Tier.PROFANITY)
        if (options.censorInsults) add(ProfanityLexicon.Tier.INSULT)
    }

    private suspend fun <T> wrapFailures(message: String, block: suspend () -> T): T = try {
        block()
    } catch (e: CancellationException) {
        throw e
    } catch (e: ExportFailedException) {
        throw e
    } catch (e: Exception) {
        throw ExportFailedException(message, e)
    }

    /**
     * Runs the Transformer export. Every touch of it — construction, start, progress, cancel —
     * has to happen on the main looper, which is why the whole body sits in [Dispatchers.Main].
     */
    private suspend fun runExport(
        input: File,
        output: File,
        effects: List<Effect>,
        audioProcessors: List<AudioProcessor>,
        progressFloor: Int,
        onProgress: (Int) -> Unit
    ) = withContext(Dispatchers.Main) {
        val editedMediaItem = EditedMediaItem.Builder(MediaItem.fromUri(Uri.fromFile(input)))
            .setEffects(Effects(audioProcessors, effects))
            .build()
        val sequence = EditedMediaItemSequence.Builder(editedMediaItem).build()
        val composition = Composition.Builder(sequence)
            // Copies the audio across untouched when nothing is censoring it. With a processor
            // in the list media3 transcodes regardless of this flag — for a single-item
            // composition it never consults it — but saying so keeps the intent on the record.
            .setTransmuxAudio(audioProcessors.isEmpty())
            // The shaders are ES 2.0 and cannot read HDR input. Tone mapping is a no-op for the
            // SDR videos Instagram actually delivers.
            .setHdrMode(Composition.HDR_MODE_TONE_MAP_HDR_TO_SDR_USING_OPEN_GL)
            .build()

        var poller: Job? = null
        try {
            suspendCancellableCoroutine { continuation ->
                val transformer = Transformer.Builder(context)
                    // Encode a portrait clip as portrait. Left off, media3 encodes it landscape
                    // and writes a rotation instead — correct, but players that ignore the
                    // rotation show the video on its side, and Instagram is not worth the gamble.
                    .setPortraitEncodingEnabled(true)
                    .addListener(object : Transformer.Listener {
                        override fun onCompleted(composition: Composition, result: ExportResult) {
                            if (continuation.isActive) continuation.resume(Unit)
                        }

                        override fun onError(
                            composition: Composition,
                            result: ExportResult,
                            exception: ExportException
                        ) {
                            if (continuation.isActive) {
                                continuation.resumeWithException(
                                    ExportFailedException("Transformer failed", exception)
                                )
                            }
                        }
                    })
                    .build()
                transformer.start(composition, output.absolutePath)

                poller = launch {
                    val holder = ProgressHolder()
                    while (true) {
                        delay(PROGRESS_POLL_MS)
                        if (transformer.getProgress(holder) == Transformer.PROGRESS_STATE_AVAILABLE) {
                            onProgress(progressFloor + holder.progress * (100 - progressFloor) / 100)
                        }
                    }
                }

                continuation.invokeOnCancellation {
                    // Cancellation arrives on whatever thread cancelled us, but Transformer only
                    // tolerates its own looper. This cannot go through `launch`: by now the scope
                    // is cancelled, so a new child would never run and the export would keep
                    // going with nobody left to stop it.
                    Handler(Looper.getMainLooper()).post {
                        runCatching { transformer.cancel() }
                        output.delete()
                    }
                }
            }
        } finally {
            poller?.cancel()
        }

        if (!output.exists() || output.length() == 0L) {
            throw ExportFailedException("Export produced no file")
        }
        onProgress(100)
    }

    private companion object {
        /** Share of the progress bar one analysis pass gets; the export takes the rest. */
        const val SCAN_SHARE = 35

        /** What each gets when the picture and the audio are both being analysed. */
        const val SPLIT_SHARE = 20

        /** Görüntü taraması, konuşma ve küfür üçü birden. */
        const val THREE_WAY_SHARE = 15
        const val PROGRESS_POLL_MS = 500L
    }
}
