package com.dmrandevu.gallery.media

import com.dmrandevu.gallery.media.frame.VerticalFill
import com.dmrandevu.gallery.media.frame.VerticalFrame
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** iOS ikizi `VerticalFrameTests.swift`; durumlar bire bir aynı. */
class VerticalFrameTest {

    @Test
    fun `stored ids are the ones both platforms write`() {
        assertEquals(listOf("siyah", "beyaz", "bulanik"), VerticalFill.entries.map { it.id })
        VerticalFill.entries.forEach { assertEquals(it, VerticalFill.fromId(it.id)) }
        assertEquals(VerticalFill.BLACK, VerticalFill.fromId(null))
        assertEquals(VerticalFill.BLACK, VerticalFill.fromId("mor"))
    }

    @Test
    fun `a video that is already 9 by 16 is left alone`() {
        assertTrue(VerticalFrame.isVertical(1080, 1920))
        assertTrue(VerticalFrame.isVertical(720, 1280))
        // Kodlayıcının bir iki piksel kırpması 9:16'yı bozmuyor.
        assertTrue(VerticalFrame.isVertical(1080, 1918))
        assertNull(VerticalFrame.plan(1080, 1920))
        assertNull(VerticalFrame.plan(576, 1024))
        // Boyu bilinmeyen videoya da dokunulmuyor.
        assertNull(VerticalFrame.plan(0, 0))
        assertFalse(VerticalFrame.isVertical(1920, 1080))
    }

    @Test
    fun `a landscape video is centred full width with bars above and below`() {
        assertEquals(VerticalFrame.Plan(1080, 1920, 0, 656, 1080, 608), VerticalFrame.plan(1920, 1080))
        // Kare ve 4:5 de aynı yoldan.
        assertEquals(VerticalFrame.Plan(1080, 1920, 0, 420, 1080, 1080), VerticalFrame.plan(1080, 1080))
        assertEquals(VerticalFrame.Plan(1080, 1920, 0, 285, 1080, 1350), VerticalFrame.plan(1080, 1350))
    }

    @Test
    fun `a video taller than 9 by 16 gets bars at the sides`() {
        assertEquals(VerticalFrame.Plan(1080, 1920, 97, 0, 886, 1920), VerticalFrame.plan(1080, 2340))
    }

    @Test
    fun `a small video is never enlarged`() {
        assertEquals(VerticalFrame.Plan(640, 1138, 0, 389, 640, 360), VerticalFrame.plan(640, 360))
    }

    @Test
    fun `every plan is even sized, centred and holds the whole video`() {
        val sizes = listOf(1920 to 1080, 1280 to 720, 1080 to 1080, 1080 to 1350, 1080 to 2340, 3840 to 2160,
            480 to 270, 720 to 1600, 2160 to 3840 + 200, 1000 to 999)
        sizes.forEach { (w, h) ->
            val plan = VerticalFrame.plan(w, h) ?: error("$w×$h has no plan")
            listOf(plan.width, plan.height, plan.videoWidth, plan.videoHeight).forEach {
                assertEquals("$w×$h: $it is odd", 0, it % 2)
            }
            assertTrue("$w×$h is not 9:16: $plan", VerticalFrame.isVertical(plan.width, plan.height))
            assertTrue(plan.width <= VerticalFrame.MAX_WIDTH)
            assertEquals(plan.width, plan.videoLeft * 2 + plan.videoWidth)
            assertEquals(plan.height, plan.videoTop * 2 + plan.videoHeight)
            assertTrue("$w×$h enlarged: $plan", plan.videoWidth <= w && plan.videoHeight <= h)
            // Oran korunuyor (yuvarlama payıyla).
            val ratio = plan.videoWidth.toDouble() / plan.videoHeight
            assertEquals("$w×$h distorted", w.toDouble() / h, ratio, ratio * 0.01)
        }
    }
}
