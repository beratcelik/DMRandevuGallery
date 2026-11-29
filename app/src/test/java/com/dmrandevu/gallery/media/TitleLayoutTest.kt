package com.dmrandevu.gallery.media

import com.dmrandevu.gallery.media.frame.VerticalFrame
import com.dmrandevu.gallery.media.title.TitleLayout
import com.dmrandevu.gallery.media.title.TitlePosition
import com.dmrandevu.gallery.media.title.TitleStyle
import com.dmrandevu.gallery.media.watermark.WatermarkLayout
import com.dmrandevu.gallery.media.watermark.WatermarkPlacement
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** iOS ikizi `TitleLayoutTests.swift`; durumlar bire bir aynı. */
class TitleLayoutTest {

    @Test
    fun `stored ids are the ones both platforms write`() {
        assertEquals(listOf("koseli", "fosforlu", "patlama", "flas"), TitleStyle.entries.map { it.id })
        TitleStyle.entries.forEach { assertEquals(it, TitleStyle.fromId(it.id)) }
        // Hiç seçmemiş ya da tanınmayan bir değer, sahibinin örneğine düşüyor.
        assertEquals(TitleStyle.BRACKET, TitleStyle.fromId(null))
        assertEquals(TitleStyle.BRACKET, TitleStyle.fromId("neon"))
    }

    @Test
    fun `the title sits just under the Reels header unless a fixed top watermark is there`() {
        assertEquals(TitleLayout.TOP_INSET, TitleLayout.top(null), 1e-9)
        assertEquals(TitleLayout.TOP_INSET, WatermarkLayout.TOP_INSET, 1e-9)
        val below = TitleLayout.top(0.16)
        assertEquals(0.16 + TitleLayout.WATERMARK_GAP, below, 1e-9)
    }

    @Test
    fun `in a 9 by 16 frame the title sits in the bar just above the video when it fits`() {
        // 1920'lik karede video 656'da başlıyor: 0,1 boyundaki başlık videonun hemen üstüne.
        val videoTop = 656.0 / 1920
        val top = TitleLayout.autoTop(TitleLayout.TOP_INSET, 0.1, videoTop)
        assertEquals(videoTop - TitleLayout.VIDEO_GAP - 0.1, top, 1e-9)
        assertTrue(top >= TitleLayout.TOP_INSET)
        // Banda sığmıyorsa (4:5 videonun 285 piksellik bandı) her zamanki yerinde.
        assertEquals(TitleLayout.TOP_INSET, TitleLayout.autoTop(TitleLayout.TOP_INSET, 0.1, 285.0 / 1920), 1e-9)
        // Çerçeve yoksa her zamanki yerinde.
        assertEquals(TitleLayout.TOP_INSET, TitleLayout.autoTop(TitleLayout.TOP_INSET, 0.1, null), 1e-9)
    }

    @Test
    fun `the title goes into the frame only when the bars are above and below`() {
        assertTrue(TitleLayout.usesFrame(VerticalFrame.plan(1920, 1080)))
        assertTrue(TitleLayout.usesFrame(VerticalFrame.plan(1080, 1350)))
        // Telefon ekranı kaydı: bantlar yanlarda; başlık videonun kendi karesinde kalıyor.
        assertFalse(TitleLayout.usesFrame(VerticalFrame.plan(1080, 2340)))
        assertFalse(TitleLayout.usesFrame(null))
        val canvas = TitleLayout.canvasInFrame(VerticalFrame.plan(1920, 1080)!!, watermarkBottomOnVideo = 0.2)
        assertEquals(1080, canvas.width)
        assertEquals(1920, canvas.height)
        assertEquals(656.0 / 1920, canvas.videoTop!!, 1e-9)
        // Videodaki filigran çerçeveye çevriliyor: videonun %20'si, 656'dan başlayan 608'lik videoda.
        assertEquals((656 + 0.2 * 608) / 1920, canvas.watermarkBottom!!, 1e-9)
    }

    @Test
    fun `a dragged title never leaves the frame`() {
        assertEquals(108f to 384f, TitleLayout.clampPosition(TitlePosition(0.1, 0.2), 500f, 300f, 1080, 1920))
        // Sağa ve aşağı taşan konum kenara yaslanıyor.
        assertEquals(580f to 1620f, TitleLayout.clampPosition(TitlePosition(0.9, 0.95), 500f, 300f, 1080, 1920))
        assertEquals(0f to 0f, TitleLayout.clampPosition(TitlePosition(-0.3, -1.0), 500f, 300f, 1080, 1920))
        // Kareden büyük blok sol üste yaslanıyor.
        assertEquals(0f to 0f, TitleLayout.clampPosition(TitlePosition(0.5, 0.5), 2000f, 3000f, 1080, 1920))
    }

    @Test
    fun `only the fixed top watermark has a bottom edge the title must clear`() {
        assertNull(WatermarkLayout.bottomEdge(WatermarkPlacement.WANDER, 800, 134, 1080, 1920))
        assertNull(WatermarkLayout.bottomEdge(WatermarkPlacement.CENTER, 800, 134, 1080, 1920))
        // 800 piksellik etiket 1080'lik karede payına (0,34) küçülüyor.
        val scale = 0.34 * 1080 / 800
        assertEquals(
            WatermarkLayout.TOP_INSET + 134 * scale / 1920,
            WatermarkLayout.bottomEdge(WatermarkPlacement.TOP, 800, 134, 1080, 1920)!!,
            1e-9
        )
    }

    @Test
    fun `the bracket's boxes start inside the bar so it reads as a bracket`() {
        val size = 70f
        val g = TitleLayout.geometry(TitleStyle.BRACKET, 1080, 1920, 0.12, size, listOf(600f, 700f, 300f))
        val bar = g.bar!!
        assertEquals(3, g.boxes.size)
        g.boxes.forEach { box ->
            // Kutu bandın içinden başlıyor: bandın solunda kırmızı bir şerit açıkta, sağı örtülü.
            assertTrue(box.left > bar.left && box.left < bar.right)
        }
        // Kutular arasında boşluk yok; bant üstten ve alttan taşıyor.
        assertEquals(g.boxes[0].bottom, g.boxes[1].top, 1e-3f)
        assertTrue(bar.top < g.boxes.first().top && bar.bottom > g.boxes.last().bottom)
        // Üst kenar istenen yerde: bandın tepesi.
        assertEquals(0.12f * 1920, bar.top, 1e-2f)
        // Her satırın kutusu kendi genişliğinde.
        assertEquals(700f + 2 * TitleLayout.PAD_X * size, g.boxes[1].width, 1e-3f)
    }

    @Test
    fun `pop and flash are centred, bracket and highlighter hang from the left margin`() {
        listOf(TitleStyle.POP, TitleStyle.FLASH).forEach { style ->
            val g = TitleLayout.geometry(style, 1080, 1920, 0.12, 80f, listOf(400f, 900f))
            g.boxes.forEach { assertEquals(540f, it.centreX, 1e-3f) }
        }
        val g = TitleLayout.geometry(TitleStyle.HIGHLIGHT, 1080, 1920, 0.12, 80f, listOf(400f, 900f))
        g.boxes.forEach { assertEquals(1080 * TitleLayout.MARGIN, it.left, 1e-3f) }
        // Fosforlu satırlar arasında küçük bir boşluk var.
        assertTrue(g.boxes[1].top > g.boxes[0].bottom)
    }

    @Test
    fun `a full width line still fits between the margins`() {
        TitleStyle.entries.forEach { style ->
            val size = TitleLayout.textPixels(style, 1080, 1920)
            val widest = TitleLayout.maxTextWidth(style, 1080, size)
            val g = TitleLayout.geometry(style, 1080, 1920, 0.12, size, listOf(widest))
            val box = g.boxes.single()
            assertTrue("$style ${box.left}", box.left >= 1080 * minOf(TitleLayout.MARGIN, TitleLayout.POP_MARGIN) - 1e-3f)
            assertTrue("$style ${box.right}", box.right <= 1080 * (1 - minOf(TitleLayout.MARGIN, TitleLayout.POP_MARGIN)) + 1e-3f)
        }
    }

    @Test
    fun `type is sized from the short side so a landscape title does not span the frame`() {
        TitleStyle.entries.forEach { style ->
            assertEquals(
                TitleLayout.textPixels(style, 1080, 1920),
                TitleLayout.textPixels(style, 1920, 1080),
                1e-3f
            )
        }
    }
}
