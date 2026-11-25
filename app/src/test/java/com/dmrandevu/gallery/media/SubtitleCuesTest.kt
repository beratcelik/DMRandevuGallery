package com.dmrandevu.gallery.media

import com.dmrandevu.gallery.media.censor.CensorWindow
import com.dmrandevu.gallery.media.censor.TimedWord
import com.dmrandevu.gallery.media.subtitle.SubtitleCues
import com.dmrandevu.gallery.media.subtitle.SubtitleLayout
import com.dmrandevu.gallery.media.subtitle.SubtitleStyle
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** The iOS twin is `SubtitleCuesTests.swift`; the cases match one for one. */
class SubtitleCuesTest {

    /** Words a third of a second apart, each 250 ms long, starting at [fromMs]. */
    private fun words(text: String, fromMs: Long = 0, stepMs: Long = 330): List<TimedWord> =
        text.split(' ').mapIndexed { i, word ->
            val start = (fromMs + i * stepMs) * 1_000
            TimedWord(word, start, start + 250_000)
        }

    @Test
    fun `stored ids are the ones both platforms write`() {
        assertEquals(listOf("klasik", "kutulu", "kelime"), SubtitleStyle.entries.map { it.id })
        assertEquals(SubtitleStyle.CLASSIC, SubtitleStyle.fromId(null))
        assertEquals(SubtitleStyle.CLASSIC, SubtitleStyle.fromId("mor"))
        SubtitleStyle.entries.forEach { assertEquals(it, SubtitleStyle.fromId(it.id)) }
    }

    @Test
    fun `every word appears once, in order`() {
        val heard = words("bugün trafikte bir araç kırmızı ışıkta geçti ve yayaya çarpmak üzereydi ama son anda durdu")
        SubtitleStyle.entries.forEach { style ->
            val cues = SubtitleCues.build(heard, style)
            assertEquals(heard.map { it.text }, cues.flatMap { cue -> cue.words.map { it.text } })
        }
    }

    @Test
    fun `classic cues fit two short lines and words cues a few words`() {
        val heard = words("bugün trafikte bir araç kırmızı ışıkta geçti ve yayaya çarpmak üzereydi ama son anda durdu")
        SubtitleCues.build(heard, SubtitleStyle.CLASSIC).forEach { assertTrue(it.text, it.text.length <= 42) }
        SubtitleCues.build(heard, SubtitleStyle.WORDS).forEach {
            assertTrue(it.text, it.words.size <= 3)
            // A single long word may stand alone over the limit; more than one may not.
            assertTrue(it.text, it.words.size == 1 || it.text.length <= 18)
        }
    }

    @Test
    fun `a long cue is split into two even lines without moving its words`() {
        val cue = SubtitleCues.build(words("Sürücü yayaya çarpmak üzereydi ama son"), SubtitleStyle.BOXED).single()
        val shown = SubtitleCues.displayText(cue, SubtitleStyle.BOXED)
        assertEquals("Sürücü yayaya çarpmak\nüzereydi ama son", shown)
        // Same length and the same characters apart from the break, so word offsets still hold.
        assertEquals(cue.text, shown.replace('\n', ' '))
        val short = SubtitleCues.build(words("tamam dur"), SubtitleStyle.CLASSIC).single()
        assertEquals("tamam dur", SubtitleCues.displayText(short, SubtitleStyle.CLASSIC))
    }

    @Test
    fun `a pause or the end of a sentence starts a new cue`() {
        val first = words("dur dedim.")
        val second = words("sonra gitti", fromMs = 700)
        val paused = words("sessizlikten sonra", fromMs = 3_000)
        val cues = SubtitleCues.build(first + second + paused, SubtitleStyle.CLASSIC)
        assertEquals(listOf("dur dedim.", "sonra gitti", "sessizlikten sonra"), cues.map { it.text })
    }

    @Test
    fun `cues are held a little but never overlap the next`() {
        val cues = SubtitleCues.build(
            words("bir iki üç dört beş altı yedi sekiz dokuz on on bir on iki", stepMs = 200),
            SubtitleStyle.WORDS
        )
        cues.zipWithNext().forEach { (a, b) -> assertTrue(a.endUs <= b.startUs) }
        val lone = SubtitleCues.build(words("tamam"), SubtitleStyle.CLASSIC).single()
        // Shown for at least the minimum, even though the word lasted a quarter of a second.
        assertTrue(lone.endUs - lone.startUs >= SubtitleCues.MIN_CUE_US)
    }

    @Test
    fun `the cue on screen and the word being said are found by time`() {
        val cues = SubtitleCues.build(words("bir iki üç dört beş altı"), SubtitleStyle.WORDS)
        val first = cues.first()
        assertEquals(0, SubtitleCues.at(cues, 0))
        assertEquals(0, SubtitleCues.at(cues, first.words[1].startUs + 1))
        assertEquals(1, first.activeWord(first.words[1].startUs + 1))
        assertEquals(0, first.activeWord(first.startUs))
        assertNull(SubtitleCues.at(cues, cues.last().endUs + 1))
        assertNull(SubtitleCues.at(emptyList(), 0))
    }

    @Test
    fun `beeped words keep only their first letter`() {
        assertEquals("s********", SubtitleCues.mask("sikeceğim"))
        assertEquals("a****,", SubtitleCues.mask("amına,"))
        assertEquals("\"o***!\"", SubtitleCues.mask("\"oğlu!\""))
        assertEquals("...", SubtitleCues.mask("..."))
        val heard = words("sen ne yapıyorsun")
        val cue = SubtitleCues.build(heard, SubtitleStyle.CLASSIC, masked = setOf(1)).single()
        assertEquals("sen n* yapıyorsun", cue.text)
    }

    @Test
    fun `a word is masked when a beep touches it or the lexicon flags it`() {
        val heard = words("bir iki üç dört")
        val beep = CensorWindow(heard[1].startUs + 100_000, heard[1].endUs + 50_000)
        assertEquals(setOf(1, 3), SubtitleCues.maskedIndices(heard, listOf(beep), flagged = setOf(3)))
        assertEquals(emptySet<Int>(), SubtitleCues.maskedIndices(heard, emptyList(), emptySet()))
    }

    @Test
    fun `what whisper writes for silence never reaches the picture`() {
        val heard = words("[MÜZİK ÇALIYOR] merhaba (alkış) nasılsın ♪ Altyazı M.K.")
        val cues = SubtitleCues.build(heard, SubtitleStyle.CLASSIC)
        assertEquals("merhaba nasılsın", cues.joinToString(" ") { it.text })
        assertTrue(SubtitleCues.build(words("Altyazı M.K."), SubtitleStyle.CLASSIC).isEmpty())
        // Speaker-change dashes go too, whether alone or stuck to the word.
        assertEquals(
            "Dur dur. Ay tamam",
            SubtitleCues.build(words("- Dur dur. -Ay tamam"), SubtitleStyle.CLASSIC).joinToString(" ") { it.text }
        )
        // Indices still refer to the original list, so masking lines up with what was heard.
        assertEquals(listOf(2, 4), SubtitleCues.speechOnly(heard).map { it.index })
    }

    @Test
    fun `the subtitles stay inside the frame and clear of the Reels caption`() {
        SubtitleStyle.entries.forEach { style ->
            listOf(0.04, 0.1, 0.2, 0.5).forEach { h ->
                val y = SubtitleLayout.centreY(style, h)
                assertTrue("$style $h", y - h >= -1 - 1e-9 && y + h <= 1 + 1e-9)
            }
            // A two-line block sits with its bottom edge above the bottom quarter.
            val h = 0.06
            val bottomFromBottom = (SubtitleLayout.centreY(style, h) - h + 1) / 2
            assertTrue("$style $bottomFromBottom", bottomFromBottom >= SubtitleLayout.BOTTOM_INSET - 1e-9)
        }
        // Text scales with the short side, so a landscape clip gets the same size letters.
        assertEquals(
            SubtitleLayout.textPixels(SubtitleStyle.CLASSIC, 1080, 1920),
            SubtitleLayout.textPixels(SubtitleStyle.CLASSIC, 1920, 1080)
        )
    }
}
