package com.dmrandevu.gallery.data

import android.content.SharedPreferences
import androidx.core.content.edit

/**
 * Instagram ile girişin taşıdığı iki şey: sunucunun verdiği anahtar (bearer token) ve giriş sürerken
 * bekleyen PKCE doğrulayıcısı.
 *
 * NEDEN DOĞRULAYICI DA DİSKTE: giriş tarayıcıda sürerken Android uygulamanın sürecini öldürebiliyor;
 * bellekte kalsaydı dönen kod bozdurulamaz ve giriş sessizce başa dönerdi. Yarım saat sonra geçersiz:
 * yarım kalmış bir girişin doğrulayıcısı günler sonra gelen bir bağlantıyı bozduramamalı.
 *
 * Yedeklemeye girmiyor (manifest: allowBackup=false): anahtar bu telefona verildi, başka bir
 * telefona geri yüklenmemeli.
 */
class SessionStore(private val prefs: SharedPreferences) {

    @get:Synchronized
    @set:Synchronized
    var token: String?
        get() = prefs.getString(KEY_TOKEN, null)
        set(value) = prefs.edit { if (value == null) remove(KEY_TOKEN) else putString(KEY_TOKEN, value) }

    /**
     * Anahtarı siler; [expected] verilmişse yalnızca hâlâ o anahtarsa. İki istek aynı anda 401 alırsa
     * ikincisi, arada yeniden girilip alınmış YENİ anahtarı silmemeli.
     */
    @Synchronized
    fun clearToken(expected: String? = null): Boolean {
        val current = token ?: return false
        if (expected != null && expected != current) return false
        token = null
        return true
    }

    /** Bekleyen girişin doğrulayıcısı; yoksa ya da yarım saati geçtiyse null. */
    var pendingVerifier: String?
        get() {
            val at = prefs.getLong(KEY_VERIFIER_AT, 0L)
            if (System.currentTimeMillis() - at > VERIFIER_TTL_MS) return null
            return prefs.getString(KEY_VERIFIER, null)
        }
        set(value) = prefs.edit {
            if (value == null) {
                remove(KEY_VERIFIER)
                remove(KEY_VERIFIER_AT)
            } else {
                putString(KEY_VERIFIER, value)
                putLong(KEY_VERIFIER_AT, System.currentTimeMillis())
            }
        }

    private companion object {
        const val KEY_TOKEN = "gallery_token"
        const val KEY_VERIFIER = "pending_verifier"
        const val KEY_VERIFIER_AT = "pending_verifier_at"
        const val VERIFIER_TTL_MS = 30 * 60 * 1000L
    }
}
