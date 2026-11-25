package com.dmrandevu.gallery.data

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Locale

/**
 * API ile paylaşım düğmesinin görünürlüğü. Yanlış tarafa düşmenin bedeli: doğru hesapta
 * kaybolursa sahip sıraya video ekleyemez; yanlış hesapta belirirse Meta izni olmayan bir hesap
 * için düğme görünür ve her basış sunucudan ret alır.
 *
 * iOS'taki PublishAccountTests ile aynı senaryolar.
 */
class PublishAccountTest {

    @Test
    fun `kendi hesabımız her yazımda eşleşiyor`() {
        assertTrue(PublishAccount.matches("trafik_cezasi"))
        assertTrue(PublishAccount.matches("@trafik_cezasi"))
        assertTrue(PublishAccount.matches("  @trafik_cezasi  "))
        assertTrue(PublishAccount.matches("@ trafik_cezasi"))
    }

    /** Türkçe yerelde bile: "I" noktasız "ı"ya düşerse eşleşme sessizce kaybolurdu. */
    @Test
    fun `harf durumu Türkçe yerelde de kararı değiştirmiyor`() {
        val saved = Locale.getDefault()
        try {
            Locale.setDefault(Locale.forLanguageTag("tr-TR"))
            assertTrue(PublishAccount.matches("TRAFIK_CEZASI"))
            assertTrue(PublishAccount.matches("Trafik_Cezasi"))
        } finally {
            Locale.setDefault(saved)
        }
    }

    @Test
    fun `sayısal kimlik de kabul ediliyor`() {
        assertTrue(PublishAccount.matches("17841468848724091"))
        assertTrue(PublishAccount.matches(" 17841468848724091 "))
    }

    /** Meta izni gelene kadar öteki hesap kapalı. */
    @Test
    fun `öteki hesap eşleşmiyor`() {
        assertFalse(PublishAccount.matches("trafykamerasi"))
        assertFalse(PublishAccount.matches("17841472755272054"))
    }

    @Test
    fun `boş girdi hesap sayılmıyor`() {
        assertFalse(PublishAccount.matches(null))
        assertFalse(PublishAccount.matches(""))
        assertFalse(PublishAccount.matches("   "))
        assertFalse(PublishAccount.matches("@"))
    }

    @Test
    fun `benzeyen ad o hesap değil`() {
        assertFalse(PublishAccount.matches("trafik_cezasi_2"))
        assertFalse(PublishAccount.matches("xtrafik_cezasi"))
    }
}
