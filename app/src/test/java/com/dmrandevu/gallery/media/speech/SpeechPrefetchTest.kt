package com.dmrandevu.gallery.media.speech

import com.dmrandevu.gallery.media.censor.TimedWord
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SpeechPrefetchTest {

    @Test
    fun theFirstFiveSecondsAreTheOperatorsToDecide() {
        assertFalse(SpeechPrefetch.due(watchedMs = 0, asked = false))
        assertFalse(SpeechPrefetch.due(watchedMs = 3_000, asked = false))
        assertFalse(SpeechPrefetch.due(watchedMs = 4_999, asked = false))
    }

    @Test
    fun atFiveSecondsTheSpeechIsAskedFor() {
        assertTrue(SpeechPrefetch.due(watchedMs = 5_000, asked = false))
        assertTrue(SpeechPrefetch.due(watchedMs = 12_000, asked = false))
    }

    @Test
    fun onceOnly() {
        assertFalse(SpeechPrefetch.due(watchedMs = 5_000, asked = true))
        assertFalse(SpeechPrefetch.due(watchedMs = 60_000, asked = true))
    }

    @Test
    fun theTranscriptIsTheWordsInOrder() {
        val words = listOf(word("Abi"), word("şu"), word("manzaraya"), word("bak"), word("ya."))
        assertEquals("Abi şu manzaraya bak ya.", SpeechPrefetch.transcriptText(words))
    }

    @Test
    fun noSpeechMeansNoTranscriptRatherThanAnEmptyOne() {
        assertNull(SpeechPrefetch.transcriptText(emptyList()))
        assertNull(SpeechPrefetch.transcriptText(listOf(word(" "), word(""))))
    }

    @Test
    fun aLongTranscriptIsCut() {
        val words = List(2_000) { word("kelime") }
        val text = SpeechPrefetch.transcriptText(words)!!
        assertTrue(text.length <= SpeechPrefetch.MAX_TRANSCRIPT_CHARS)
        assertFalse(text.endsWith(" "))
    }

    private fun word(text: String) = TimedWord(text, 0, 1)
}
