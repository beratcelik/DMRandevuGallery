package com.dmrandevu.gallery.media

import com.dmrandevu.gallery.media.title.TitleText
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** iOS ikizi `TitleTextTests.swift`; durumlar bire bir aynı. */
class TitleTextTest {

    /** Her karakter bir birim: bölmenin kuralını yazı tipinden bağımsız sınamak için. */
    private val chars: (String) -> Float = { it.length.toFloat() }

    @Test
    fun `typing noise is cleaned but the operator's own line breaks stay`() {
        assertEquals(
            "Sonunda Kaynakçılar\nÖğrenci çocukları da\nİsyan ettirdi!",
            TitleText.normalize("  Sonunda   Kaynakçılar \n\n Öğrenci çocukları da\r\nİsyan ettirdi!  \n")
        )
        assertEquals("", TitleText.normalize(" \n \t "))
    }

    @Test
    fun `letter case is left as typed`() {
        // Türkçe "i"yi büyütmek yerel ayara bağlı; başlık yazıldığı gibi basılıyor.
        assertEquals("istanbul İZMİR ılgaz", TitleText.normalize("istanbul İZMİR ılgaz"))
    }

    @Test
    fun `a title is capped at the field's length`() {
        val long = "a".repeat(TitleText.MAX_CHARS + 30)
        assertEquals(TitleText.MAX_CHARS, TitleText.normalize(long).length)
        // Kesilen yerde boşluk kalmıyor.
        val spaced = "ab ".repeat(TitleText.MAX_CHARS)
        assertTrue(!TitleText.normalize(spaced).endsWith(" "))
    }

    @Test
    fun `words fill a line greedily and never split`() {
        assertEquals(
            listOf("bir iki", "üç dört", "beş"),
            TitleText.wrap("bir iki üç dört beş", limit = 7f, measure = chars)
        )
        // Sığmayan bir kelime kendi satırında, bölünmeden.
        assertEquals(listOf("a", "uzunkelime", "b"), TitleText.wrap("a uzunkelime b", 4f, chars))
    }

    @Test
    fun `each typed line starts a new line`() {
        assertEquals(listOf("kısa", "ikinci satır"), TitleText.wrap("kısa\nikinci satır", 20f, chars))
    }

    @Test
    fun `a title that fits is kept at full size`() {
        val fit = TitleText.fit("Sonunda geldi", maxWidth = 20f, measure = chars)
        assertEquals(listOf("Sonunda geldi"), fit.lines)
        assertEquals(1f, fit.scale)
    }

    @Test
    fun `too many lines shrink the type until they fit`() {
        // 20 birimde beş satır tutuyor; yazı küçülünce sınır büyüyor ve dörde iniyor.
        val text = "aaaa bbbb cccc dddd eeee ffff gggg hhhh iiii jjjj"
        val fit = TitleText.fit(text, maxWidth = 10f, measure = chars)
        assertTrue(fit.lines.size <= TitleText.MAX_LINES)
        assertTrue(fit.scale < 1f)
        fit.lines.forEach { assertTrue(it, it.length * fit.scale <= 10f + 1e-4f) }
    }

    @Test
    fun `a word wider than the frame shrinks the type`() {
        val fit = TitleText.fit("çokçokuzunkelime", maxWidth = 14f, measure = chars)
        assertEquals(listOf("çokçokuzunkelime"), fit.lines)
        assertTrue(16 * fit.scale <= 14f)
    }

    @Test
    fun `when even the smallest size cannot fit, that size is used anyway`() {
        val fit = TitleText.fit("x".repeat(40), maxWidth = 10f, measure = chars)
        assertEquals(0.6f, fit.scale)
        assertEquals(1, fit.lines.size)
    }

    @Test
    fun `pop words come in reading order across lines`() {
        assertEquals(listOf("bir", "iki", "üç"), TitleText.words(listOf("bir iki", "üç")))
    }
}
