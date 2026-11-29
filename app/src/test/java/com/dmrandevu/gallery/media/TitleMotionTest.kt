package com.dmrandevu.gallery.media

import com.dmrandevu.gallery.media.title.TitleMotion
import com.dmrandevu.gallery.media.title.TitleStyle
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.abs

/** iOS ikizi `TitleMotionTests.swift`; durumlar bire bir aynı. */
class TitleMotionTest {

    private val ms = 1_000L

    @Test
    fun `the title shows for the first four seconds and fades at the end`() {
        assertFalse(TitleMotion.visible(-1))
        assertTrue(TitleMotion.visible(0))
        assertTrue(TitleMotion.visible(3_999 * ms))
        assertFalse(TitleMotion.visible(4_000 * ms))
        assertEquals(1f, TitleMotion.fade(3_000 * ms))
        assertEquals(1f, TitleMotion.fade(TitleMotion.END_US - TitleMotion.FADE_US))
        assertEquals(0.5f, TitleMotion.fade(TitleMotion.END_US - TitleMotion.FADE_US / 2), 1e-4f)
        assertEquals(0f, TitleMotion.fade(TitleMotion.END_US))
    }

    @Test
    fun `the bracket opens first and the boxes slide out of it, slowing down`() {
        assertEquals(0f, TitleMotion.bar(0))
        assertEquals(1f, TitleMotion.bar(TitleMotion.BAR_US))
        // Kutular bant açılmaya başladıktan sonra yola çıkıyor.
        assertEquals(0f, TitleMotion.slide(TitleMotion.SLIDE_DELAY_US))
        assertEquals(1f, TitleMotion.slide(TitleMotion.SLIDE_DELAY_US + TitleMotion.SLIDE_US))
        // Yavaşlayarak: yolun ilk yarısı sürenin yarısından çok önce bitiyor.
        assertTrue(TitleMotion.slide(TitleMotion.SLIDE_DELAY_US + TitleMotion.SLIDE_US / 4) > 0.5f)
        assertMonotonic { TitleMotion.slide(it) }
    }

    @Test
    fun `highlighter lines open one after another`() {
        val t = TitleMotion.WIPE_US / 2
        assertTrue(TitleMotion.wipe(t, 0) > TitleMotion.wipe(t, 1))
        assertEquals(0f, TitleMotion.wipe(TitleMotion.WIPE_STAGGER_US, 1))
        assertEquals(1f, TitleMotion.wipe(TitleMotion.WIPE_STAGGER_US * 2 + TitleMotion.WIPE_US, 2))
        assertMonotonic { TitleMotion.wipe(it, 1) }
    }

    @Test
    fun `pop words overshoot and settle at full size`() {
        assertEquals(0f, TitleMotion.popScale(0f))
        assertEquals(1f, TitleMotion.popScale(1f), 1e-5f)
        val peak = (1..99).maxOf { TitleMotion.popScale(it / 100f) }
        assertTrue("peak $peak", peak in 1.05f..1.15f)
        // Görünür olmak büyümeden önce: sıfır boyda kelime yok.
        assertEquals(1f, TitleMotion.popAlpha(0.25f))
    }

    @Test
    fun `a long pop title has all its words moving within a second`() {
        val words = 15
        val lastStart = (words - 1) * TitleMotion.popStagger(words)
        assertTrue(lastStart <= TitleMotion.POP_SPREAD_US)
        assertEquals(0f, TitleMotion.pop(lastStart, words - 1, words))
        assertEquals(TitleMotion.POP_STAGGER_US, TitleMotion.popStagger(3))
        assertEquals(TitleMotion.POP_STAGGER_US, TitleMotion.popStagger(1))
    }

    @Test
    fun `flash slams down from large, flashes on impact and its shake dies out`() {
        assertEquals(TitleMotion.SLAM_FROM, TitleMotion.slam(0))
        assertEquals(1f, TitleMotion.slam(TitleMotion.SLAM_US))
        assertEquals(0f, TitleMotion.flash(TitleMotion.SLAM_US - 1))
        assertEquals(1f, TitleMotion.flash(TitleMotion.SLAM_US))
        assertEquals(0f, TitleMotion.flash(TitleMotion.SLAM_US + TitleMotion.FLASH_US))
        assertEquals(0f, TitleMotion.shake(TitleMotion.SLAM_US - 1))
        assertEquals(0f, TitleMotion.shake(TitleMotion.SLAM_US + TitleMotion.SHAKE_US))
        val early = (0 until 45).maxOf { abs(TitleMotion.shake(TitleMotion.SLAM_US + it * ms)) }
        val late = (300 until 345).maxOf { abs(TitleMotion.shake(TitleMotion.SLAM_US + it * ms)) }
        assertTrue("early $early late $late", early > late)
        assertTrue(early <= TitleMotion.SHAKE_AMPLITUDE)
    }

    @Test
    fun `nothing moves between the end of the effect and the fade`() {
        // Dışa aktarma bu aralıkta tek bir çizimi yeniden kullanıyor; bir efekt orada hâlâ sürseydi
        // donmuş görünürdü.
        TitleStyle.entries.forEach { style ->
            listOf(1, 3, 12).forEach { units ->
                val settled = TitleMotion.settledUs(style, units)
                assertTrue("$style $units: $settled", settled < TitleMotion.END_US - TitleMotion.FADE_US)
                if (style == TitleStyle.BRACKET) {
                    assertEquals(1f, TitleMotion.bar(settled))
                    assertEquals(1f, TitleMotion.slide(settled))
                }
                if (style == TitleStyle.HIGHLIGHT) assertEquals(1f, TitleMotion.wipe(settled, units - 1))
                if (style == TitleStyle.POP) assertEquals(1f, TitleMotion.pop(settled, units - 1, units))
                if (style == TitleStyle.FLASH) {
                    assertEquals(1f, TitleMotion.slam(settled))
                    assertEquals(0f, TitleMotion.flash(settled))
                    assertEquals(0f, TitleMotion.shake(settled))
                }
                assertTrue(TitleMotion.still(style, units, settled))
                assertFalse(TitleMotion.still(style, units, settled - 1))
                assertFalse(TitleMotion.still(style, units, TitleMotion.END_US - TitleMotion.FADE_US))
            }
        }
    }

    private fun assertMonotonic(value: (Long) -> Float) {
        var last = -1f
        for (t in 0..2_000 step 10) {
            val v = value(t * ms)
            assertTrue("t=$t: $v < $last", v >= last)
            last = v
        }
    }
}
