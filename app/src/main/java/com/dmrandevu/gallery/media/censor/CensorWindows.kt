package com.dmrandevu.gallery.media.censor

/** One word the recognizer heard, and when it heard it. */
data class TimedWord(val text: String, val startUs: Long, val endUs: Long)

/** A stretch of audio to beep over. */
data class CensorWindow(val startUs: Long, val endUs: Long) {
    val durationUs: Long get() = endUs - startUs
}

/**
 * Turns the words that matched the lexicon into the stretches of audio to beep.
 *
 * Word timings are close but not exact — the recognizer places the boundary somewhere inside the
 * silence around the word rather than on the consonant — so every window is padded. Windows that
 * nearly touch are merged, because two beeps a fifth of a second apart sound like a stutter and
 * the speech between them is a syllable of the same swearing anyway.
 */
object CensorWindows {

    /**
     * [hits] are indices into [words]. [durationUs] bounds the last window so padding cannot run
     * off the end of the audio.
     */
    fun build(
        words: List<TimedWord>,
        hits: Set<Int>,
        durationUs: Long,
        padUs: Long = PAD_US,
        mergeGapUs: Long = MERGE_GAP_US,
        shiftAllowanceUs: Long = SHIFT_ALLOWANCE_US
    ): List<CensorWindow> {
        if (hits.isEmpty()) return emptyList()
        val spans = hits.asSequence()
            .filter { it in words.indices }
            .map { index ->
                val word = words[index]
                // Runs past where the word reportedly ends, by however much the timing source is
                // known to miss. With whisper on the phone that was a lot: it put "Amına koydu mu"
                // at 30.00-30.97 s where the words really are at 30.68-31.78 s, and ending the beep
                // where the word reportedly ended stopped in the middle of the swearing.
                // [SHIFT_ALLOWANCE_US] was sized for that. Scribe's timings are good to a fraction
                // of that, so the censor passes [RESIDUAL_ALLOWANCE_US] (see AudioCensor).
                val end = word.endUs + shiftAllowanceUs
                (word.startUs - padUs).coerceAtLeast(0) to (end + padUs).coerceAtMost(durationUs)
            }
            .filter { (start, end) -> end > start }
            .sortedBy { it.first }
            .toList()

        val merged = ArrayList<CensorWindow>()
        for ((start, end) in spans) {
            val last = merged.lastOrNull()
            if (last != null && start - last.endUs < mergeGapUs) {
                merged[merged.size - 1] = CensorWindow(last.startUs, maxOf(last.endUs, end))
            } else {
                merged.add(CensorWindow(start, end))
            }
        }
        return merged
    }

    /**
     * How far past a word's reported end the beep may reach to find the word itself.
     *
     * Sized from the measured error — 680 to 810 ms on the operator's own clip — with enough
     * margin that the end of a phrase, where the drift is largest, is still covered.
     */
    const val SHIFT_ALLOWANCE_US = 900_000L

    /**
     * What is left to cover once the offset has actually been measured: the residual error of
     * the measurement itself, which is a frame or two either way, plus a little for the word
     * boundary.
     */
    const val RESIDUAL_ALLOWANCE_US = 350_000L

    /**
     * How far either side of a word the beep reaches when the timings are ElevenLabs Scribe's.
     *
     * Measured on the operator's clip: Scribe puts "Amına" at 30.84 s, where cutting the audio by
     * hand finds the phrase starting at 30.68 s — the opening consonant, 160 ms before the word
     * Scribe times. 200 ms covers it; the tail is [RESIDUAL_ALLOWANCE_US] on top.
     */
    const val SPEECH_PAD_US = 200_000L

    /**
     * How far either side of the word the beep reaches.
     *
     * Sized against the measured error: cutting the audio at the timings the recognizer reported
     * for "Amına koydum" played back the whole phrase and nothing else, so the timings are good
     * to well inside this. The padding is there for the cases that are not that clean, and for
     * the leading consonant that starts before the recognizer says the word does.
     */
    private const val PAD_US = 120_000L

    /** Two windows closer than this become one, rather than a beep-gap-beep stutter. */
    private const val MERGE_GAP_US = 300_000L
}
