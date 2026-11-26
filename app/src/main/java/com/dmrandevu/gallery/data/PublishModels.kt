package com.dmrandevu.gallery.data

import kotlinx.serialization.Serializable

/**
 * API ile paylaşımın ("Planla") sunucudaki hâli: sahibin seçtiği pencere, sıra ve paylaşımın
 * şu an çalışıp çalışmadığı. Sunucu: DMRandevu `routes/galleryPublishRoutes.js`.
 */

/**
 * Hangi günler ve hangi saatler arasında.
 *
 * Günler ISO: 1 = Pazartesi … 7 = Pazar. Saatler Türkiye saatiyle; [endHour] dahil değil (9–21,
 * 20:59'a kadar). Kuralların asıl sahibi sunucu (`utils/publishWindow.js`); yanlış bir pencereyi
 * Türkçe bir cümleyle reddediyor ve o cümle ekranda olduğu gibi gösteriliyor.
 *
 * İKİ PAYLAŞIM ARASI YOK: sıradakiler pencere açıkken art arda paylaşılıyor. Sunucu eski
 * uygulamalar için `intervalMinutes`'i göndermeye devam ediyor; burada okunmuyor da gönderilmiyor da.
 */
@Serializable
data class PublishWindow(
    val days: List<Int> = listOf(1, 2, 3, 4, 5, 6, 7),
    val startHour: Int = 9,
    val endHour: Int = 21
)

@Serializable
data class PublishItem(
    val id: String,
    /** "queued", "publishing", "published" ya da "failed". */
    val status: String,
    val caption: String = "",
    val createdAt: String? = null,
    /** Sıradakiler için tahmini paylaşım anı; asıl kararı sunucunun zamanlayıcısı veriyor. */
    val scheduledAt: String? = null,
    val publishedAt: String? = null,
    val permalink: String? = null,
    /** Başarısızın sebebi ya da sıradakinin son yeniden deneme sebebi (Türkçe, sunucudan). */
    val error: String? = null
) {
    val isQueued: Boolean get() = status == "queued"
    val isPublishing: Boolean get() = status == "publishing"
    val isPublished: Boolean get() = status == "published"
    val isFailed: Boolean get() = status == "failed"

    /**
     * Açıklaması hâlâ değiştirilebilir mi: yalnızca sırada beklerken. Paylaşım başlayınca açıklama
     * Instagram'a gitmiş oluyor.
     */
    val captionEditable: Boolean get() = isQueued
}

@Serializable
data class PublishQuota(val used: Int = 0, val total: Int? = null)

@Serializable
data class PublishState(
    val enabled: Boolean = false,
    val timeZone: String = "Europe/Istanbul",
    val window: PublishWindow = PublishWindow(),
    val lastPublishedAt: String? = null,
    /**
     * Instagram'a şu an yayın yapılabiliyor mu. Yapılamıyorsa [problem] nedenini söylüyor
     * (çoğunlukla: hesabın anahtarında içerik yayınlama izni yok). Sıraya eklemek yine
     * mümkün; sorun giderilince sıra kendiliğinden ilerliyor.
     */
    val canPublish: Boolean = false,
    val problem: String? = null,
    val quota: PublishQuota? = null,
    /**
     * Paylaşılan, sonra sıradakiler (sırayla), sonra son başarısız olanlar. Sunucu paylaşılmış
     * olanları artık göndermiyor; eski bir sunucu gönderse de [shown] onları eliyor.
     */
    val items: List<PublishItem> = emptyList()
) {
    val waiting: List<PublishItem> get() = items.filter { it.isQueued || it.isPublishing }

    /**
     * Sıra ekranında görünenler. Paylaşılmış olanlar yok: sıra uzadıkça ekranı dolduruyorlardı
     * ve Instagram'da zaten görünüyorlar.
     */
    val shown: List<PublishItem> get() = items.filterNot { it.isPublished }
}

@Serializable
data class PublishUpload(val uploadId: String, val size: Long = 0)

@Serializable
data class PublishEnqueued(
    val id: String,
    /** Sıradaki yeri, 1'den. */
    val position: Int,
    val scheduledAt: String? = null,
    val state: PublishState
)

/** Sunucu bu hesapta API paylaşımını açmıyor (403 not_enabled) ya da bu yolu hiç tanımıyor (404). */
class PublishDisabledException : Exception("API publishing is not enabled for this account")

/** Sunucu isteği reddetti; [serverMessage] Türkçe, doğrudan ekranda gösterilebilir. */
class PublishFailedException(
    val status: Int,
    val serverMessage: String?
) : Exception("Publish request failed: HTTP $status ${serverMessage.orEmpty()}")
