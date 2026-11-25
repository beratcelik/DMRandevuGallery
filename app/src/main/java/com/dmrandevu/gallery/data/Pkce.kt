package com.dmrandevu.gallery.data

import java.security.MessageDigest
import java.security.SecureRandom
import java.util.Base64

/**
 * PKCE (RFC 7636) for the Instagram sign-in handoff. Cheto business app'inin aynısı.
 *
 * Instagram girişi tarayıcıda yürüyor ve sunucu sonucu `ai.cheto.gallery://auth?code=…` bağlantısıyla
 * geri veriyor. Telefondaki herhangi bir uygulama da bu şemayı kaydedebilir; o yüzden kod tek başına
 * işe yaramıyor: onu bozdurmak, bu uygulamadan hiç çıkmayan doğrulayıcıyı (verifier) istiyor. Sunucu
 * yalnızca onun SHA-256'sını gördü (giriş adresindeki challenge).
 */
object Pkce {

    private val urlEncoder = Base64.getUrlEncoder().withoutPadding()

    /** 32 rastgele bayt → 43 karakter base64url; sunucunun beklediği uzunluk. */
    fun newVerifier(random: SecureRandom = SecureRandom()): String {
        val bytes = ByteArray(32)
        random.nextBytes(bytes)
        return urlEncoder.encodeToString(bytes)
    }

    /** `S256`: base64url(SHA-256(ASCII(verifier))), dolgusuz. */
    fun challenge(verifier: String): String {
        val digest = MessageDigest.getInstance("SHA-256").digest(verifier.toByteArray(Charsets.US_ASCII))
        return urlEncoder.encodeToString(digest)
    }
}
