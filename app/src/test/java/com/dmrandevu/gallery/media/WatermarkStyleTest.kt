package com.dmrandevu.gallery.media

import com.dmrandevu.gallery.media.watermark.WanderPath
import com.dmrandevu.gallery.media.watermark.Watermark
import com.dmrandevu.gallery.media.watermark.WatermarkLayout
import com.dmrandevu.gallery.media.watermark.WatermarkLook
import com.dmrandevu.gallery.media.watermark.WatermarkPlacement
import com.dmrandevu.gallery.media.watermark.WatermarkStyle
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.abs
import kotlin.random.Random

class WatermarkStyleTest {

    @Test
    fun `an install that never chose keeps the drifting dark label`() {
        assertEquals(WatermarkLook.DARK, WatermarkLook.fromId(null))
        assertEquals(WatermarkPlacement.WANDER, WatermarkPlacement.fromId(null))
        // A value written by a later build, or a typo, falls back the same way rather than crashing.
        assertEquals(WatermarkLook.DARK, WatermarkLook.fromId("mor"))
        assertEquals(WatermarkPlacement.WANDER, WatermarkPlacement.fromId(""))
    }

    @Test
    fun `stored ids are the ones both platforms write`() {
        // Renaming one silently resets everyone who picked it, so they are pinned here and in the
        // iOS twin.
        assertEquals(
            listOf("koyu", "sari", "beyaz", "golgeli"),
            WatermarkLook.entries.map { it.id }
        )
        assertEquals(listOf("gezinen", "ust", "orta"), WatermarkPlacement.entries.map { it.id })
        WatermarkLook.entries.forEach { assertEquals(it, WatermarkLook.fromId(it.id)) }
        WatermarkPlacement.entries.forEach { assertEquals(it, WatermarkPlacement.fromId(it.id)) }
    }

    @Test
    fun `the label stays inside the frame wherever it is placed`() {
        // Label sizes from a short handle on a landscape frame to a long one on a narrow portrait.
        val sizes = listOf(0.10 to 0.02, 0.34 to 0.04, 0.34 to 0.12, 0.62 to 0.08, 0.62 to 0.30)
        val seconds = (0..3_000).map { it * 0.1 } // five minutes
        WatermarkPlacement.entries.forEach { placement ->
            repeat(20) { seed ->
                val path = WanderPath(Random(seed))
                sizes.forEach { (w, h) ->
                    seconds.forEach { t ->
                        val (x, y) = WatermarkLayout.centre(placement, path, t, w, h)
                        assertTrue("$placement $w×$h at $t: x=$x", abs(x) + w <= 1 + 1e-9)
                        assertTrue("$placement $w×$h at $t: y=$y", abs(y) + h <= 1 + 1e-9)
                    }
                }
            }
        }
    }

    @Test
    fun `the top label sits below the Reels header and above its caption`() {
        val path = WanderPath(Random(1))
        listOf(0.03, 0.05, 0.08).forEach { h ->
            val (x, y) = WatermarkLayout.centre(WatermarkPlacement.TOP, path, 12.0, 0.34, h)
            assertEquals(0.0, x, 0.0)
            // Top edge, as a share of the frame height from the top.
            val topEdge = (1 - (y + h)) / 2
            assertEquals(WatermarkLayout.TOP_INSET, topEdge, 1e-9)
            // Bottom edge well clear of the lower third, where Reels puts the caption and buttons.
            assertTrue((1 - (y - h)) / 2 < 0.3)
        }
    }

    @Test
    fun `fixed placements do not move`() {
        val path = WanderPath(Random(7))
        listOf(WatermarkPlacement.TOP, WatermarkPlacement.CENTER).forEach { placement ->
            val start = WatermarkLayout.centre(placement, path, 0.0, 0.34, 0.04)
            (1..600).forEach { t ->
                assertEquals(start, WatermarkLayout.centre(placement, path, t * 0.5, 0.34, 0.04))
            }
        }
        assertEquals(0.0 to 0.0, WatermarkLayout.centre(WatermarkPlacement.CENTER, path, 3.0, 0.6, 0.1))
    }

    @Test
    fun `the centre label is bigger but fainter than the others`() {
        val centre = WatermarkStyle(placement = WatermarkPlacement.CENTER)
        val wander = WatermarkStyle(placement = WatermarkPlacement.WANDER)
        assertTrue(
            WatermarkLayout.widthFraction(WatermarkPlacement.CENTER) >
                WatermarkLayout.widthFraction(WatermarkPlacement.WANDER)
        )
        WatermarkLook.entries.forEach { look ->
            assertTrue(
                WatermarkLayout.opacity(centre.copy(look = look)) <
                    WatermarkLayout.opacity(wander.copy(look = look))
            )
        }
    }

    @Test
    fun `the default looks exactly as the watermark always has`() {
        val style = WatermarkStyle.DEFAULT
        assertEquals(0.62f, WatermarkLayout.opacity(style))
        assertEquals(0.34, WatermarkLayout.widthFraction(style.placement), 0.0)
        assertEquals(0xFFFFFFFF.toInt(), style.look.text)
        assertEquals(0x73000000, style.look.band)
    }

    @Test
    fun `the label is shrunk to its share of the frame but never enlarged`() {
        WatermarkPlacement.entries.forEach { placement ->
            val share = WatermarkLayout.widthFraction(placement)
            // A long handle on a 1080-wide frame: shrunk to exactly its share.
            val long = WatermarkLayout.scale(placement, labelPixels = 2000, framePixels = 1080)
            assertEquals(share, 2000 * long / 1080, 1e-9)
            // A short handle on a 4K frame: left at its drawn size, smaller than its share.
            assertEquals(1.0, WatermarkLayout.scale(placement, labelPixels = 300, framePixels = 3840), 0.0)
        }
    }

    @Test
    fun `the label always carries exactly one at sign`() {
        assertEquals("@trafik_cezasi", Watermark("trafik_cezasi").label)
        assertEquals("@trafik_cezasi", Watermark("@trafik_cezasi").label)
    }
}
