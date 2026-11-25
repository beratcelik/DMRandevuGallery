package com.dmrandevu.gallery.data

import java.net.URI
import java.net.URLDecoder

/**
 * Uygulamaya tarayıcıdan dönen bağlantılar (sunucu: utils/appReturnPage, mobileAuth.appLink).
 *
 *   ai.cheto.gallery://auth?code=…          Instagram girişi bitti; kod PKCE doğrulayıcısıyla bozdurulacak
 *   ai.cheto.gallery://return?msg=…|err=…    WhatsApp/Messenger bağlama bitti
 *
 * Saf: Android'e bağlı değil, JVM testinde çalışıyor. iOS ikizi: `DeepLinks.swift`.
 */
object DeepLinks {

    const val SCHEME = "ai.cheto.gallery"

    sealed interface Link {
        data class Auth(val code: String) : Link
        data class Return(val message: String?, val error: String?) : Link
    }

    /** Bağlantı tanınmıyorsa null: başka bir şema, bilinmeyen bir yol ya da kodsuz bir giriş dönüşü. */
    fun parse(raw: String?): Link? {
        if (raw.isNullOrBlank()) return null
        val uri = runCatching { URI(raw) }.getOrNull() ?: return null
        if (!SCHEME.equals(uri.scheme, ignoreCase = true)) return null
        val params = query(uri.rawQuery)
        return when (uri.host) {
            "auth" -> params["code"]?.takeIf { it.isNotBlank() }?.let { Link.Auth(it) }
            "return" -> Link.Return(params["msg"]?.takeIf { it.isNotBlank() }, params["err"]?.takeIf { it.isNotBlank() })
            else -> null
        }
    }

    private fun query(raw: String?): Map<String, String> {
        if (raw.isNullOrEmpty()) return emptyMap()
        return raw.split('&').mapNotNull { part ->
            val i = part.indexOf('=')
            if (i <= 0) return@mapNotNull null
            val key = URLDecoder.decode(part.substring(0, i), "UTF-8")
            val value = URLDecoder.decode(part.substring(i + 1), "UTF-8")
            key to value
        }.toMap()
    }
}
