package com.dmrandevu.gallery.media.speech

import android.util.Log
import com.dmrandevu.gallery.data.GalleryRepository
import com.dmrandevu.gallery.data.UnauthorizedException
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Deferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async

/**
 * Videoların caption'ı, videodaki konuşmayla birlikte yazılmış ve videoya göre saklanmış.
 *
 * NEDEN KONUŞMA DA GİDİYOR: takipçinin mesajı çoğu zaman "şu araca bakın" kadar; olayı anlatan,
 * videoda konuşan kişi. Konuşma altyazı ve küfür bipi için zaten yazıya dökülüyor ([Transcripts]),
 * caption isteğine de o metin ekleniyor — ikinci bir yazıya dökme yok.
 *
 * NEDEN ARKADA, ÖNCEDEN: oynatmanın 5. saniyesinde ([SpeechPrefetch]) konuşma istendikten hemen
 * sonra açıklamasız caption da üretiliyor. Model 10-30 sn sürüyor; operatör caption sayfasını
 * açtığında metin çoğu zaman hazır. Bitmemişse sayfa aynı işi bekliyor, ikinci bir istek
 * gitmiyor. Başarısız olan saklanmıyor; sayfa açıldığında yeniden deneniyor.
 *
 * Operatörün yazdığı açıklamayla üretilen saklanmıyor: her "yeniden üret" yeni bir yazım istiyor.
 * iOS ikizi `Captions.swift`.
 */
class Captions(
    private val repository: GalleryRepository,
    private val transcripts: Transcripts
) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    // Erişim sırasına göre; en eski bitmiş olanlar düşüyor.
    private val jobs = object : LinkedHashMap<String, Deferred<String>>(16, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, Deferred<String>>) =
            size > MAX_ENTRIES && eldest.value.isCompleted
    }

    /** Oynatmanın 5. saniyesi: konuşmayı yazıya döktür, ardından caption'ı arkada yaz. Beklemiyor. */
    fun prefetch(salonId: String, clientId: String, mediaUrl: String) {
        job(salonId, clientId, mediaUrl)
    }

    /** Bir videonun açıklamasız caption'ı; arkada başlamış ya da bitmiş bir iş varsa o. */
    suspend fun caption(salonId: String, clientId: String, mediaUrl: String): String =
        job(salonId, clientId, mediaUrl).await()

    /** Operatörün açıklamasıyla, her seferinde yeniden; videodaki konuşma da ekleniyor. */
    suspend fun withExplanation(
        salonId: String,
        clientId: String,
        mediaUrl: String,
        explanation: String
    ): String = repository.generateCaption(
        salonId = salonId,
        clientId = clientId,
        rawMediaUrl = mediaUrl,
        manualExplanation = explanation,
        transcript = spoken(mediaUrl, salonId)
    )

    private fun job(salonId: String, clientId: String, mediaUrl: String): Deferred<String> {
        val key = "$clientId|$mediaUrl"
        return synchronized(jobs) {
            // Hata da iptal sayılıyor (Deferred'in isCancelled'ı): başarısız olan yeniden deneniyor.
            jobs[key]?.takeUnless { it.isCancelled }
                ?: scope.async {
                    repository.generateCaption(
                        salonId = salonId,
                        clientId = clientId,
                        rawMediaUrl = mediaUrl,
                        transcript = spoken(mediaUrl, salonId)
                    )
                }.also { jobs[key] = it }
        }
    }

    /**
     * Videodaki konuşma, caption'a eklenecek biçimde; alınamazsa null. Konuşma olmadan da caption
     * yazılabiliyor (takipçinin mesajından), o yüzden yazıya dökmenin başarısızlığı caption'ı
     * durdurmuyor — oturum kaybı dışında.
     */
    private suspend fun spoken(mediaUrl: String, salonId: String): String? = try {
        SpeechPrefetch.transcriptText(transcripts.words(mediaUrl, salonId))
    } catch (e: CancellationException) {
        throw e
    } catch (e: UnauthorizedException) {
        throw e
    } catch (e: Exception) {
        Log.w(TAG, "caption without speech: transcription failed", e)
        null
    }

    private companion object {
        const val TAG = "GalleryCaption"
        const val MAX_ENTRIES = 64
    }
}
