package com.dmrandevu.gallery.data

import android.content.SharedPreferences
import androidx.core.content.edit
import com.dmrandevu.gallery.media.subtitle.SubtitleStyle
import com.dmrandevu.gallery.media.watermark.Watermark
import com.dmrandevu.gallery.media.watermark.WatermarkLook
import com.dmrandevu.gallery.media.watermark.WatermarkPlacement
import com.dmrandevu.gallery.media.watermark.WatermarkStyle

/**
 * Kişinin seçimleri (filtreler, filigran, altyazı) ve giriş yapan hesabın adı.
 *
 * [allowServerOverride] yalnızca hata ayıklama yapısında: sunucu her zaman cheto.ai, giriş
 * ekranında adres sorulmuyor. Yerel bir deneme sunucusu için bkz. MainActivity (`--es server`).
 */
class SettingsStore(private val prefs: SharedPreferences, private val allowServerOverride: Boolean = false) {

    /** Sunucu: [DEFAULT_BASE_URL], hata ayıklama yapısında elle verilmişse o. */
    val baseUrl: String
        get() = serverOverride ?: DEFAULT_BASE_URL

    /** Yalnızca hata ayıklama yapısında okunuyor; null → cheto.ai. */
    var serverOverride: String?
        get() = prefs.getString(KEY_SERVER_OVERRIDE, null)?.takeIf { allowServerOverride && it.isNotBlank() }
        set(value) = prefs.edit {
            if (value.isNullOrBlank()) remove(KEY_SERVER_OVERRIDE) else putString(KEY_SERVER_OVERRIDE, value.trimEnd('/'))
        }

    /** Giriş yapan Instagram hesabının adı (sunucudan, /me). Filigran ve hesap kuralları okuyor. */
    var igUsername: String
        get() = prefs.getString(KEY_IG, DEFAULT_IG_ACCOUNT)!!
        set(value) = prefs.edit { putString(KEY_IG, value.trim().removePrefix("@")) }

    /** Blur faces in every exported video. Off by default: it re-encodes, which takes a while. */
    var blurFaces: Boolean
        get() = prefs.getBoolean(KEY_BLUR_FACES, DEFAULT_BLUR_FACES)
        set(value) = prefs.edit { putBoolean(KEY_BLUR_FACES, value) }

    /** Blur licence plates in every exported video. Off by default, like the face filter. */
    var blurPlates: Boolean
        get() = prefs.getBoolean(KEY_BLUR_PLATES, DEFAULT_BLUR_PLATES)
        set(value) = prefs.edit { putBoolean(KEY_BLUR_PLATES, value) }

    /**
     * Run the plate detector at the smaller input size: about 40% quicker, and it finds roughly
     * two thirds as many plates. On by default while the trade is being lived with.
     */
    var fastPlates: Boolean
        get() = prefs.getBoolean(KEY_FAST_PLATES, DEFAULT_FAST_PLATES)
        set(value) = prefs.edit { putBoolean(KEY_FAST_PLATES, value) }

    /**
     * Beep over Turkish swearing in every exported video. Off by default: it needs a third of a
     * gigabyte of models downloaded before it can do anything.
     */
    var censorAudio: Boolean
        get() = prefs.getBoolean(KEY_CENSOR_AUDIO, DEFAULT_CENSOR_AUDIO)
        set(value) = prefs.edit { putBoolean(KEY_CENSOR_AUDIO, value) }

    /**
     * Whether the censor listens to the video or only beeps what was marked by hand.
     *
     * Automatic on a clip the recognizer manages; by hand on the ones it does not, where running
     * it costs minutes to be told what the operator has already said.
     */
    var censorByHand: Boolean
        get() = prefs.getBoolean(KEY_CENSOR_BY_HAND, DEFAULT_CENSOR_BY_HAND)
        set(value) = prefs.edit { putBoolean(KEY_CENSOR_BY_HAND, value) }

    /**
     * Beep milder insults too, not only outright profanity. Off by default — the spike had
     * "manyak" firing on a clip where nobody swore.
     */
    var censorInsults: Boolean
        get() = prefs.getBoolean(KEY_CENSOR_INSULTS, DEFAULT_CENSOR_INSULTS)
        set(value) = prefs.edit { putBoolean(KEY_CENSOR_INSULTS, value) }

    /** Drift the account handle across every exported video, so a repost still shows whose it is. */
    var watermark: Boolean
        get() = prefs.getBoolean(KEY_WATERMARK, DEFAULT_WATERMARK)
        set(value) = prefs.edit { putBoolean(KEY_WATERMARK, value) }

    /** Filigranın rengi ve yeri (Ayarlar). Hiç seçilmemişse bugünkü gezinen koyu etiket. */
    var watermarkStyle: WatermarkStyle
        get() = WatermarkStyle(
            look = WatermarkLook.fromId(prefs.getString(KEY_WATERMARK_LOOK, null)),
            placement = WatermarkPlacement.fromId(prefs.getString(KEY_WATERMARK_PLACEMENT, null))
        )
        set(value) = prefs.edit {
            putString(KEY_WATERMARK_LOOK, value.look.id)
            putString(KEY_WATERMARK_PLACEMENT, value.placement.id)
        }

    /**
     * Konuşmayı yazıya döküp videonun üstünde göster ve dışa aktarılana bas. Kapalı başlıyor: her
     * açılan videonun sesi yazıya dökülmek üzere sunucuya gidiyor.
     */
    var subtitles: Boolean
        get() = prefs.getBoolean(KEY_SUBTITLES, false)
        set(value) = prefs.edit { putBoolean(KEY_SUBTITLES, value) }

    /** Altyazının görünümü (Ayarlar). */
    var subtitleStyle: SubtitleStyle
        get() = SubtitleStyle.fromId(prefs.getString(KEY_SUBTITLE_STYLE, null))
        set(value) = prefs.edit { putString(KEY_SUBTITLE_STYLE, value.id) }

    /** Basılacak altyazının biçimi, ya da kapalıysa null; bkz. [activeWatermark] neden tek yerde. */
    fun activeSubtitles(): SubtitleStyle? = subtitleStyle.takeIf { subtitles }

    /**
     * Basılacak filigran, ya da kapalıysa null. Önizleme de, her dışa aktarma da buradan alıyor.
     *
     * NEDEN TEK YERDE: Caption sayfası ExportOptions'ı kendisi kuruyor (ViewModel'i yok). Ayrı
     * ayrı kurulduğunda biri bir alanı unutuyordu — elle işaretleme kipi tam böyle düşmüştü.
     */
    fun activeWatermark(): Watermark? =
        igUsername.takeIf { watermark && it.isNotBlank() }?.let { Watermark(it, watermarkStyle) }

    /**
     * Akış tanıtımının en son gösterildiği yapı ("1.0+1"); boş ise hiç gösterilmedi.
     *
     * BAYRAK DEĞİL YAPI ADI: hareketler değiştiğinde versionCode artırılarak tanıtım bir kez
     * daha gösterilebiliyor. Düz bir Boolean olsaydı, değişen bir hareketi öğrenmenin tek yolu
     * uygulamayı silip yeniden kurmak olurdu.
     */
    var tourShownBuild: String
        get() = prefs.getString(KEY_TOUR_BUILD, "")!!
        set(value) = prefs.edit { putString(KEY_TOUR_BUILD, value) }

    /**
     * "Planla" (API ile paylaşım) düğmesi video sayfasında görünsün mü. Yalnızca paylaşımın açık
     * olduğu hesapta anlamlı ([PublishAccount]).
     *
     * NEDEN VAR: tanıtım videosu çekilirken bu özellik ekranda görünmemeli; o kişiler henüz
     * kullanamıyor. Kapatmak yalnızca düğmeyi gizliyor — sıra ve sunucudaki zamanlayıcı çalışmaya
     * devam ediyor, Ayarlar'daki bölüm de yerinde duruyor.
     */
    var publishButton: Boolean
        get() = prefs.getBoolean(KEY_PUBLISH_BUTTON, true)
        set(value) = prefs.edit { putBoolean(KEY_PUBLISH_BUTTON, value) }

    /**
     * Şifreli girişten kalan anahtarlar: çerezle tutulan eski yönetici oturumu, kullanıcı adı ve
     * elle yazılan sunucu adresi. Instagram girişinde hiçbiri kullanılmıyor; eski oturum çerezi
     * telefonda boşuna durmasın.
     */
    fun forgetPasswordLogin() = prefs.edit {
        remove(KEY_LEGACY_COOKIES)
        remove(KEY_LEGACY_ADMIN)
        remove(KEY_LEGACY_BASE_URL)
    }

    companion object {
        const val DEFAULT_BASE_URL = "https://cheto.ai"
        const val DEFAULT_IG_ACCOUNT = ""
        const val DEFAULT_BLUR_FACES = false
        const val DEFAULT_BLUR_PLATES = false
        const val DEFAULT_FAST_PLATES = true
        const val DEFAULT_WATERMARK = false
        const val DEFAULT_CENSOR_AUDIO = false
        const val DEFAULT_CENSOR_INSULTS = false
        const val DEFAULT_CENSOR_BY_HAND = false
        private const val KEY_SERVER_OVERRIDE = "debug_server"
        private const val KEY_LEGACY_BASE_URL = "base_url"
        private const val KEY_LEGACY_ADMIN = "admin_username"
        private const val KEY_LEGACY_COOKIES = "cookies"
        private const val KEY_IG = "ig_username"
        private const val KEY_BLUR_FACES = "blur_faces"
        private const val KEY_BLUR_PLATES = "blur_plates"
        private const val KEY_FAST_PLATES = "fast_plates"
        private const val KEY_WATERMARK = "watermark"
        private const val KEY_WATERMARK_LOOK = "watermark_look"
        private const val KEY_WATERMARK_PLACEMENT = "watermark_placement"
        private const val KEY_SUBTITLES = "subtitles"
        private const val KEY_SUBTITLE_STYLE = "subtitle_style"
        private const val KEY_TOUR_BUILD = "tour_shown_build"
        private const val KEY_CENSOR_AUDIO = "censor_audio"
        private const val KEY_CENSOR_INSULTS = "censor_insults"
        private const val KEY_CENSOR_BY_HAND = "censor_by_hand"
        private const val KEY_PUBLISH_BUTTON = "publish_button"
    }
}
