package com.dmrandevu.gallery.media.title

/**
 * Başlık metninin kuralları: neyin kabul edildiği ve satırlara nasıl bölündüğü.
 *
 * Ölçüm platformun işi (Android'de Paint, iOS'ta UIFont); bölme ise burada, ölçümü dışarıdan
 * alarak. İki platform aynı kelimeden alt satıra geçsin diye bölme tek yerde ve iki tarafta da
 * aynı testlerle sınanıyor. iOS ikizi `TitleText.swift`.
 */
object TitleText {

    /** Bir başlıkta en fazla bu kadar karakter; alan bundan fazlasını almıyor. */
    const val MAX_CHARS = 100

    /** Operatörün kendi kırdığı satırlar dahil, en fazla bu kadar satır; fazlası sığana dek küçülüyor. */
    const val MAX_LINES = 4

    /**
     * Operatörün yazdığını basılacak metne çevirir: satır başı/sonu boşlukları ve birden çok boşluk
     * gidiyor, boş satırlar düşüyor. Operatörün bilerek kırdığı satırlar KALIYOR: örnekteki gibi
     * "Sonunda Kaynakçılar / Öğrenci çocukları da / İsyan ettirdi!" kırılışı başlığın parçası.
     *
     * Büyük/küçük harfe DOKUNMUYOR: Türkçe "i"yi büyütmek yerel ayara bağlı ve yazanın seçimi.
     */
    fun normalize(raw: String): String =
        raw.lines()
            .map { line -> line.trim().split(WHITESPACE).filter { it.isNotEmpty() }.joinToString(" ") }
            .filter { it.isNotEmpty() }
            .joinToString("\n")
            .take(MAX_CHARS)
            .trimEnd()

    /** [fit]'in sonucu: satırlar ve yazı boyunun taban boyuna oranı. */
    data class Fit(val lines: List<String>, val scale: Float)

    /**
     * [text]'i [maxWidth] genişliğe sığacak satırlara böler; satır sayısı [MAX_LINES]'ı aşarsa ya da
     * tek bir kelime bile sığmazsa yazıyı adım adım küçültüp yeniden dener.
     *
     * [measure] bir dizgenin TABAN yazı boyundaki genişliği. Yazı küçüldükçe genişlik onunla orantılı
     * küçülüyor, o yüzden her boy için yeniden ölçmek yerine sınır büyütülüyor.
     *
     * En küçük boyda da sığmıyorsa o boyun bölmesi dönüyor: taşan bir kelime karenin kenarında
     * kesilir, ama başlık hiç basılmamaktan iyidir.
     */
    fun fit(text: String, maxWidth: Float, measure: (String) -> Float): Fit {
        var last = Fit(emptyList(), 1f)
        for (scale in SCALES) {
            val limit = maxWidth / scale
            val lines = wrap(text, limit, measure)
            last = Fit(lines, scale)
            if (lines.size <= MAX_LINES && lines.all { measure(it) <= limit }) return last
        }
        return last
    }

    /**
     * Açgözlü bölme: her satıra sığdığı kadar kelime. Operatörün kırdığı her satır ayrı başlıyor.
     * Tek başına sığmayan bir kelime kendi satırında kalıyor (bölünmüyor).
     */
    fun wrap(text: String, limit: Float, measure: (String) -> Float): List<String> =
        text.lines().filter { it.isNotBlank() }.flatMap { paragraph ->
            val out = mutableListOf<String>()
            var current = ""
            for (word in paragraph.split(' ').filter { it.isNotEmpty() }) {
                val candidate = if (current.isEmpty()) word else "$current $word"
                if (current.isEmpty() || measure(candidate) <= limit) {
                    current = candidate
                } else {
                    out += current
                    current = word
                }
            }
            if (current.isNotEmpty()) out += current
            out
        }

    /** Patlama biçiminde sırayla beliren birimler: satırlardaki kelimeler, okuma sırasıyla. */
    fun words(lines: List<String>): List<String> = lines.flatMap { line -> line.split(' ').filter { it.isNotEmpty() } }

    private val WHITESPACE = Regex("\\s+")

    /** Denenecek yazı boyları, taban boyuna oranla; %60'ın altı Reels'te okunmuyor. */
    private val SCALES = floatArrayOf(1f, 0.92f, 0.84f, 0.76f, 0.68f, 0.6f)
}
