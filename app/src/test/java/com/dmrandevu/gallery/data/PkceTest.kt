package com.dmrandevu.gallery.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** PKCE sunucunun kuralıyla bire bir uyuşmalı; uyuşmazsa her giriş "invalid_code" ile biter. */
class PkceTest {

    /** RFC 7636, Ek B. */
    @Test
    fun `RFC'deki örnek doğrulayıcı doğru challenge'ı veriyor`() {
        assertEquals(
            "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM",
            Pkce.challenge("dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk")
        )
    }

    /** Sunucu `^[A-Za-z0-9._~-]{43,128}$` bekliyor (mobileAuth.VERIFIER_RE). */
    @Test
    fun `yeni doğrulayıcı sunucunun kabul ettiği biçimde ve her seferinde farklı`() {
        val a = Pkce.newVerifier()
        val b = Pkce.newVerifier()
        assertTrue(a.matches(Regex("^[A-Za-z0-9._~-]{43,128}$")))
        assertNotEquals(a, b)
        assertTrue(Pkce.challenge(a).matches(Regex("^[A-Za-z0-9_-]{43}$")))
    }
}
