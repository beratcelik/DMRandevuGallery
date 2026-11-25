package com.dmrandevu.gallery.media.censor

import android.content.Context
import android.util.Log
import androidx.media3.common.util.UnstableApi
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File

/**
 * Works out what to censor in a video, and renders the audio that will replace it.
 *
 * WHERE THE SWEARING COMES FROM: the video's transcript, which the server gets from ElevenLabs
 * Scribe (see `media/speech/Transcripts`) — the same words the subtitles use. This used to be
 * found on the phone by several whisper passes plus a timing pass, a minute or more per clip and
 * a third of a gigabyte of models. Whisper also wrote the swearing around: on the operator's own
 * clip small heard "Ama ne kodumu" for "Amına kodumun", and base timed it 700 ms early. Scribe
 * wrote it as said, at the right time, in a second and a half. The lexicon still decides what is
 * swearing; only the hearing moved.
 *
 * The separation model still runs here, on the phone: it is what keeps the music playing under
 * the beep, and it only runs inside the windows, so it costs seconds.
 *
 * Nothing here falls back to leaving the audio alone. Every failure throws, because the quiet
 * alternative is an export with the swearing still in it — which is the only thing this filter
 * was ever asked to prevent.
 */
@UnstableApi
class AudioCensor(
    private val context: Context,
    private val models: CensorModels,
    private val lexicon: ProfanityLexicon = ProfanityLexicon()
) {

    class CensorFailedException(message: String, cause: Throwable? = null) : Exception(message, cause)

    /**
     * Decodes [input], finds the swearing in [words], and renders the replacement audio.
     *
     * [words] is the video's transcript; it is not needed when [byHand], where only [manual] is
     * beeped and nothing is listened to. Returns an empty plan when there is nothing to do — no
     * audio track, or no swearing — which the caller treats as "leave this video alone" rather
     * than as a failure.
     *
     * [onProgress] reports 0..100 across every stage.
     */
    suspend fun analyze(
        input: File,
        tiers: Set<ProfanityLexicon.Tier>,
        manual: List<CensorWindow> = emptyList(),
        byHand: Boolean = false,
        words: List<TimedWord>? = null,
        onProgress: (Int) -> Unit
    ): CensorPlan = withContext(Dispatchers.Default) {
        try {
            analyzeOrThrow(input, tiers, manual, byHand, words, onProgress)
        } catch (e: CensorFailedException) {
            throw e
        } catch (e: kotlinx.coroutines.CancellationException) {
            throw e
        } catch (e: Exception) {
            throw CensorFailedException("Censoring the audio failed", e)
        }
    }

    private suspend fun analyzeOrThrow(
        input: File,
        tiers: Set<ProfanityLexicon.Tier>,
        manual: List<CensorWindow>,
        byHand: Boolean,
        words: List<TimedWord>?,
        onProgress: (Int) -> Unit
    ): CensorPlan {
        if (!models.allInstalled) {
            throw CensorFailedException("The separation model is not on the phone yet")
        }
        // Checked before anything is decoded: a censor asked to listen with nothing to listen to
        // must fail, not quietly beep nothing.
        if (!byHand && words == null) {
            throw CensorFailedException("Censoring needs the video's transcript, and none was given")
        }

        val audio = AudioTrackDecoder().decode(input) { fraction ->
            onProgress(band(DECODE_FROM, DECODE_TO, fraction))
        } ?: return CensorPlan.nothing()

        if (audio.frameCount == 0L) return CensorPlan.nothing()

        // By hand means the listening is already done, by someone who can hear what the
        // transcript missed. A choice rather than a guess: deciding this by whether any marks
        // exist would silently stop listening to the rest of a clip once one word was marked.
        val windows = if (byHand) {
            Log.i(TAG, "by hand: beeping ${manual.size} marked stretches, not listening")
            mergeAll(manual, audio)
        } else {
            val heard = requireNotNull(words)
            val hits = lexicon.hits(heard.map { it.text }, tiers)
            Log.i(TAG, "transcript: ${heard.size} words, ${hits.size} to beep")
            val found = CensorWindows.build(
                heard,
                hits,
                audio.durationUs,
                padUs = CensorWindows.SPEECH_PAD_US,
                shiftAllowanceUs = CensorWindows.RESIDUAL_ALLOWANCE_US
            )
            // Marks stand alongside whatever was heard: the operator saw something the
            // transcript might not, and both belong in the same export. Joined without padding
            // again: the heard windows already carry theirs, and padding them twice made the beep
            // on the operator's clip 1.67 s for a 1.1 s phrase.
            join(found + mergeAll(manual, audio), audio)
        }
        onProgress(DECODE_TO)
        if (windows.isEmpty()) return CensorPlan.nothing()

        val patches = VocalSeparator(models.fileFor(CensorModels.Model.VOCAL_SEPARATOR)).use {
            BeepPatcher.render(audio, windows, it) { fraction ->
                onProgress(band(SEPARATE_FROM, SEPARATE_TO, fraction))
            }
        }

        onProgress(SEPARATE_TO)
        return CensorPlan(
            sampleRate = audio.sampleRate,
            channelCount = audio.channelCount,
            sourceFrameCount = audio.frameCount,
            windows = windows,
            patches = patches
        )
    }

    /** Through the same arithmetic the rest uses, so overlapping beeps become one. */
    private fun mergeAll(
        windows: List<CensorWindow>,
        audio: AudioTrackDecoder.DecodedAudio
    ): List<CensorWindow> {
        val asWords = windows.map { TimedWord("", it.startUs, it.endUs) }
        return CensorWindows.build(
            asWords,
            asWords.indices.toSet(),
            audio.durationUs,
            // Already placed; they need no allowance for a timing that was never guessed.
            shiftAllowanceUs = 0
        )
    }

    /** Overlapping or nearly touching windows become one; nothing is widened. */
    private fun join(
        windows: List<CensorWindow>,
        audio: AudioTrackDecoder.DecodedAudio
    ): List<CensorWindow> {
        val asWords = windows.map { TimedWord("", it.startUs, it.endUs) }
        return CensorWindows.build(asWords, asWords.indices.toSet(), audio.durationUs, padUs = 0, shiftAllowanceUs = 0)
    }

    private fun band(from: Int, to: Int, fraction: Float) =
        from + ((to - from) * fraction).toInt().coerceIn(0, to - from)

    private companion object {
        // Separation dominates now that recognition is the server's: one decode, then the model
        // over each window.
        const val DECODE_FROM = 0
        const val DECODE_TO = 20
        const val SEPARATE_FROM = 20
        const val SEPARATE_TO = 100

        const val TAG = "Censor"
    }
}
