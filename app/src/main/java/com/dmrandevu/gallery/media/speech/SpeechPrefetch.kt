package com.dmrandevu.gallery.media.speech

import com.dmrandevu.gallery.media.censor.TimedWord

/**
 * Bir videonun konuşmasının ne zaman yazıya döküleceği: oynatmanın 5. saniyesinde, bir kez. O anda
 * konuşma ElevenLabs'e gidiyor ve gelir gelmez caption da arkada yazılıyor ([Captions]); operatör
 * altyazıyı ya da caption sayfasını açtığında metin hazır, ikisi de anında oluşuyormuş gibi.
 *
 * NEDEN 5 SANİYE: operatör videonun paylaşılıp paylaşılmayacağına ilk üç saniyede karar veriyor;
 * iki saniye de harekete geçme payı. O ana kadar ekranda kalan video büyük olasılıkla işlenecek.
 * Video ekrana gelir gelmez istemek, iki saniyede geçilen her video için de konuşmaya ve modele
 * para ödemek olurdu.
 *
 * NEDEN İZLENEN SÜRE, KONUM DEĞİL: kısa bir video döngüyle başa sarıyor, operatör ileri de
 * sarabiliyor; "5 saniyedir bu videodayım" ancak geçen süreyle ölçülüyor. Durdurulmuş video
 * sayılmıyor.
 *
 * Operatör beklemeden bir şey isterse (altyazıyı o videoda açarsa, caption sayfasını, indirmeyi
 * ya da paylaşmayı başlatırsa) konuşma hemen isteniyor; bu kural yalnızca kendiliğinden olanı
 * zamanlıyor. iOS ikizi `SpeechPrefetch.swift`.
 */
object SpeechPrefetch {

    /** Videonun konuşmasının kendiliğinden istendiği an, izlenen süre olarak. */
    const val AFTER_MS = 5_000L

    /** Caption isteğine eklenen konuşmanın en uzun hâli; sunucu da aynı sınırda kesiyor. */
    const val MAX_TRANSCRIPT_CHARS = 3_000

    /** [watchedMs]: bu videoda oynatılarak geçen süre. [asked]: bu video için istek gönderildi mi. */
    fun due(watchedMs: Long, asked: Boolean): Boolean = !asked && watchedMs >= AFTER_MS

    /**
     * Caption isteğine eklenecek konuşma: kelimeler sırayla, aralarında boşlukla (Scribe noktalamayı
     * kelimeye yapıştırıyor). Konuşma yoksa null — sunucuya boş bir bölüm gitmesin.
     */
    fun transcriptText(words: List<TimedWord>, maxChars: Int = MAX_TRANSCRIPT_CHARS): String? =
        words.joinToString(" ") { it.text.trim() }
            .replace(WHITESPACE, " ")
            .trim()
            .take(maxChars)
            .trim()
            .ifEmpty { null }

    private val WHITESPACE = Regex("\\s+")
}
