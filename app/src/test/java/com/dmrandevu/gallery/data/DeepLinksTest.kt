package com.dmrandevu.gallery.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/**
 * Tarayıcıdan dönen bağlantılar. Yanlış okunursa ya giriş hiç bitmez (kod kaybolur) ya da başka bir
 * uygulamanın şeması bu uygulamada giriş sayılır. iOS'taki DeepLinksTests ile aynı senaryolar.
 */
class DeepLinksTest {

    @Test
    fun `giriş dönüşü kodu taşıyor`() {
        assertEquals(DeepLinks.Link.Auth("abc_DEF-123"), DeepLinks.parse("ai.cheto.gallery://auth?code=abc_DEF-123"))
    }

    @Test
    fun `bağlama dönüşü mesajı ya da hatayı taşıyor, kodlanmış Türkçeyle`() {
        assertEquals(
            DeepLinks.Link.Return("WhatsApp bağlandı", null),
            DeepLinks.parse("ai.cheto.gallery://return?msg=WhatsApp%20ba%C4%9Fland%C4%B1")
        )
        assertEquals(DeepLinks.Link.Return(null, "İptal"), DeepLinks.parse("ai.cheto.gallery://return?err=%C4%B0ptal"))
        assertEquals(DeepLinks.Link.Return(null, null), DeepLinks.parse("ai.cheto.gallery://return"))
    }

    @Test
    fun `iş uygulamasının şeması burada giriş sayılmıyor`() {
        assertNull(DeepLinks.parse("ai.cheto.business://auth?code=abc"))
        assertNull(DeepLinks.parse("https://cheto.ai/auth?code=abc"))
    }

    @Test
    fun `kodsuz ya da bilinmeyen bağlantı yok sayılıyor`() {
        assertNull(DeepLinks.parse("ai.cheto.gallery://auth"))
        assertNull(DeepLinks.parse("ai.cheto.gallery://auth?code="))
        assertNull(DeepLinks.parse("ai.cheto.gallery://settings?x=1"))
        assertNull(DeepLinks.parse(null))
        assertNull(DeepLinks.parse("not a uri at all"))
    }
}
