package com.dmrandevu.gallery.media.subtitle

import com.dmrandevu.gallery.media.censor.CensorWindow
import com.dmrandevu.gallery.media.censor.TimedWord

/**
 * Altyazının görünümü.
 *
 * [id] tercihlerde saklanan değer; Android ile iOS aynı dizgeyi yazıyor. DEĞİŞTİRİLMEZ: bir kimliği
 * yeniden adlandırmak, onu seçmiş herkesi sessizce varsayılana döndürür.
 */
enum class SubtitleStyle(val id: String) {
    /** Altta, siyah konturlu beyaz yazı; iki satıra kadar. Televizyon altyazısı. */
    CLASSIC("klasik"),

    /** Altta, yarı saydam koyu bir kutunun içinde beyaz yazı: her zeminde okunuyor. */
    BOXED("kutulu"),

    /** Ortanın biraz altında, iri, birkaç kelime birden; söylenen kelime sarı. Reels tarzı. */
    WORDS("kelime");

    companion object {
        val DEFAULT = CLASSIC

        /** Tanınmayan ya da hiç yazılmamış bir değer varsayılana düşer. */
        fun fromId(id: String?): SubtitleStyle = entries.firstOrNull { it.id == id } ?: DEFAULT
    }
}

/** Ekranda birlikte duran kelimelerin biri; [text] gerekiyorsa zaten maskelenmiş. */
data class CueWord(val text: String, val startUs: Long, val endUs: Long)

/** Bir arada gösterilen kelimeler: bir satır ya da iki satırlık bir altyazı. */
data class SubtitleCue(val startUs: Long, val endUs: Long, val words: List<CueWord>) {
    val text: String get() = words.joinToString(" ") { it.text }

    /** [timeUs] anında söylenmekte olan kelime: başlamış olanların sonuncusu. */
    fun activeWord(timeUs: Long): Int = words.indexOfLast { it.startUs <= timeUs }.coerceAtLeast(0)
}

/**
 * Tanınan kelimeleri ekranda duracak altyazılara böler.
 *
 * Saf mantık, platformdan bağımsız: hangi kelimenin ne zaman ve hangi kelimelerle birlikte
 * göründüğü burada kararlaştırılıyor, çizim platformun işi. iOS ikizi `SubtitleCues.swift`; sayılar
 * aynı.
 */
object SubtitleCues {

    /**
     * [words] zaman sırasında. [masked] içindeki sıralar yıldızlanıyor (bkz. [mask]).
     *
     * Bir altyazı şunlardan biri olunca bitiyor: sığacağından uzun oluyor, kelimeler arasında
     * belirgin bir sessizlik var, cümle bitti, ya da ekranda fazla uzun kaldı. Okunması için biraz
     * daha tutuluyor, ama bir sonrakinin üstüne binmiyor.
     */
    fun build(
        words: List<TimedWord>,
        style: SubtitleStyle,
        masked: Set<Int> = emptySet()
    ): List<SubtitleCue> {
        val limits = Limits.of(style)
        val spoken = speechOnly(words)

        val groups = ArrayList<List<CueWord>>()
        var current = ArrayList<CueWord>()
        var chars = 0
        for ((index, word) in spoken) {
            // Tanıyıcı konuşmacı değişimini kelimenin başına tireyle işaretliyor ("-Dur dur."); ekranda
            // bir tire bir şey anlatmıyor, yalnızca kirli duruyor.
            val said = word.text.trimStart('-', '–', '—').ifEmpty { word.text }
            val text = if (index in masked) mask(said) else said
            val cueWord = CueWord(text, word.startUs, maxOf(word.endUs, word.startUs))
            if (current.isNotEmpty()) {
                val last = current.last()
                val tooLong = chars + 1 + text.length > limits.maxChars
                val tooMany = current.size >= limits.maxWords
                val pause = word.startUs - last.endUs > limits.gapUs
                val tooSlow = word.endUs - current.first().startUs > limits.maxDurationUs
                val sentenceEnded = last.text.lastOrNull() in SENTENCE_END
                if (tooLong || tooMany || pause || tooSlow || sentenceEnded) {
                    groups.add(current)
                    current = ArrayList()
                    chars = 0
                }
            }
            chars += (if (current.isEmpty()) 0 else 1) + text.length
            current.add(cueWord)
        }
        if (current.isNotEmpty()) groups.add(current)

        return groups.mapIndexed { i, group ->
            val start = maxOf(group.first().startUs, 0L)
            val nextStart = groups.getOrNull(i + 1)?.first()?.startUs ?: Long.MAX_VALUE
            val wanted = maxOf(group.last().endUs + HOLD_US, start + MIN_CUE_US)
            SubtitleCue(start, minOf(wanted, nextStart), group)
        }.filter { it.endUs > it.startUs }
    }

    /**
     * Altyazının ekrana yazılacak hâli: uzunsa iki dengeli satıra bölünmüş.
     *
     * NEDEN BURADA, ÇİZİCİDE DEĞİL: çizicinin kendi satır kaydırması satırı doldurup kalanı alta
     * atıyor — "Sürücü yayaya çarpmak üzereydi ama / son" gibi tek kelimelik bir ikinci satır
     * kalıyordu. Burada satırlar harf sayısı olarak eşitleniyor, ve iki platform aynı yerden
     * bölüyor. Kelimelerin arasındaki ayırıcı ya boşluk ya satır sonu; ikisi de tek karakter, yani
     * kelimelerin metindeki yeri [SubtitleCue.text] ile aynı kalıyor ("kelime kelime"nin vurgusu
     * buna dayanıyor).
     */
    fun displayText(cue: SubtitleCue, style: SubtitleStyle): String {
        val text = cue.text
        if (text.length <= Limits.of(style).lineChars || cue.words.size < 2) return text
        // Her olası bölme noktasında iki satırın uzunluk farkı; en küçüğü seçiliyor.
        var best = 1
        var bestDiff = Int.MAX_VALUE
        var before = 0
        for (split in 1 until cue.words.size) {
            before += cue.words[split - 1].text.length + if (split > 1) 1 else 0
            val after = text.length - before - 1
            val diff = kotlin.math.abs(before - after)
            if (diff < bestDiff) {
                bestDiff = diff
                best = split
            }
        }
        return cue.words.take(best).joinToString(" ") { it.text } + "\n" +
            cue.words.drop(best).joinToString(" ") { it.text }
    }

    /** [timeUs] anında ekranda olan altyazı, ya da yoksa null. [cues] [build]'in döndürdüğü sırada. */
    fun at(cues: List<SubtitleCue>, timeUs: Long): Int? {
        var low = 0
        var high = cues.size - 1
        while (low <= high) {
            val mid = (low + high) ushr 1
            val cue = cues[mid]
            when {
                timeUs < cue.startUs -> high = mid - 1
                timeUs >= cue.endUs -> low = mid + 1
                else -> return mid
            }
        }
        return null
    }

    /**
     * Biplenen bir kelimenin altyazıdaki hâli: ilk harf kalıyor, gerisi yıldız, noktalama yerinde.
     *
     * NEDEN İLK HARF: sesi biplenmiş bir kelimenin altyazıda açıkça yazılması bipi boşa çıkarır;
     * tamamen silmek ise cümleyi anlamsız bırakır. "s*******" hem söylendiğini hem söylenmediğini
     * gösteriyor — televizyonun yaptığı da bu.
     */
    fun mask(word: String): String {
        val first = word.indexOfFirst { it.isLetterOrDigit() }
        if (first < 0) return word
        return buildString {
            word.forEachIndexed { i, c ->
                append(if (i > first && c.isLetterOrDigit()) '*' else c)
            }
        }
    }

    /**
     * Altyazıda yıldızlanacak kelimeler: zamanı biplenen bir aralığa değenler ve sözlüğün küfür
     * dediği her kelime ([flagged]).
     *
     * İKİSİ BİRDEN: bip aralığı küfür filtresinin kendi tanımasından geliyor, altyazının kelime
     * zamanları ise cümle içinde paylaştırılmış; ikisi birkaç yüz milisaniye kayabiliyor. Sözlük
     * metne bakıyor. Fazladan bir yıldız, ekranda açıkça yazılmış bir küfürden iyidir.
     */
    fun maskedIndices(
        words: List<TimedWord>,
        beeped: List<CensorWindow>,
        flagged: Set<Int>
    ): Set<Int> = buildSet {
        addAll(flagged)
        words.forEachIndexed { i, word ->
            if (beeped.any { it.startUs < word.endUs && word.startUs < it.endUs }) add(i)
        }
    }

    /**
     * Konuşma olmayanlar atılmış kelimeler, özgün sıralarıyla.
     *
     * whisper sessizliği ve müziği köşeli ya da normal parantez içinde yazıyor ("[MÜZİK ÇALIYOR]",
     * "(alkış)"), kelime kelime birleştirildiğinde birkaç parçaya bölünüyor. Bir de Türkçede iyi
     * bilinen bir uydurması var: hiç konuşma olmayan yere "Altyazı M.K." yazıyor — eğitildiği
     * altyazı dosyalarının imzası. İkisi de videoya basılırsa operatörün değil tanıyıcının sesi olur.
     */
    fun speechOnly(words: List<TimedWord>): List<IndexedValue<TimedWord>> {
        val kept = ArrayList<IndexedValue<TimedWord>>()
        var depth = 0
        var i = 0
        while (i < words.size) {
            val text = words[i].text.trim()
            val opens = text.startsWith("[") || text.startsWith("(")
            val closes = text.endsWith("]") || text.endsWith(")")
            when {
                depth > 0 || opens -> {
                    depth = if (closes) 0 else 1
                }
                text.isEmpty() || text.all { !it.isLetterOrDigit() } -> Unit
                isSignature(words, i) -> i++ // "M.K." de atlanıyor
                else -> kept.add(IndexedValue(i, words[i]))
            }
            i++
        }
        return kept
    }

    private fun isSignature(words: List<TimedWord>, i: Int): Boolean {
        val here = words[i].text.trim().trimEnd(':', '.').lowercase()
        val next = words.getOrNull(i + 1)?.text?.trim()?.lowercase()
        return (here == "altyazı" || here == "altyazi") && next?.startsWith("m.k") == true
    }

    private val SENTENCE_END = setOf('.', '?', '!', '…')

    /** Okunsun diye son kelimeden sonra tutulan süre. */
    const val HOLD_US = 400_000L

    /** Bir altyazının ekranda kalacağı en kısa süre (bir sonrakine yer kalırsa). */
    const val MIN_CUE_US = 800_000L

    private class Limits(
        val maxChars: Int,
        val maxWords: Int,
        val gapUs: Long,
        val maxDurationUs: Long,
        /** Bundan uzun bir altyazı iki satıra bölünüyor. */
        val lineChars: Int
    ) {
        companion object {
            fun of(style: SubtitleStyle) = when (style) {
                // İki kısa satır: dikey videoda bu yazı boyunda bir satıra ~24 harf rahat sığıyor.
                SubtitleStyle.CLASSIC, SubtitleStyle.BOXED -> Limits(
                    maxChars = 42, maxWords = Int.MAX_VALUE, gapUs = 700_000,
                    maxDurationUs = 4_000_000, lineChars = 24
                )
                // Reels tarzı: birkaç kelime, tek satır, hızlı değişiyor. 18 harf iri ve kalın
                // yazıyla genişliğin ancak sığdığı yer.
                SubtitleStyle.WORDS -> Limits(
                    maxChars = 18, maxWords = 3, gapUs = 500_000,
                    maxDurationUs = 2_500_000, lineChars = 18
                )
            }
        }
    }
}

/**
 * Altyazının karedeki yeri ve boyu: önizleme ile dışa aktarma aynı sayıları buradan alıyor.
 *
 * Konum karenin merkezinden ölçülüyor, yarım kare biriminde, y YUKARI (bkz. WatermarkLayout).
 */
object SubtitleLayout {

    /** Yazı boyu (piksel): karenin kısa kenarına oranla, ki yatay videoda da aynı büyüklükte dursun. */
    fun textPixels(style: SubtitleStyle, frameWidth: Int, frameHeight: Int): Float =
        minOf(frameWidth, frameHeight) * if (style == SubtitleStyle.WORDS) WORDS_TEXT else TEXT

    /** Satırların sarılacağı genişlik: kenarlarda oynatıcıların ve kırpmaların yediği pay kalıyor. */
    fun maxTextWidth(frameWidth: Int): Float = frameWidth * TEXT_WIDTH

    /**
     * Altyazı bloğunun merkezi (y, yarım kare birimi). [blockHeight] blok yüksekliğinin kare
     * yüksekliğine oranı.
     *
     * NEDEN ALTTA AMA EN ALTTA DEĞİL: Reels karenin alt kısmını hesap adı, açıklama ve ses satırıyla
     * kaplıyor; altyazı oraya düşerse okunmuyor. Klasik ve kutulu, alt kenarı karenin altından
     * [BOTTOM_INSET] kadar yukarıda duruyor; iri "kelime kelime" biraz daha yukarıda, ortanın altında.
     */
    fun centreY(style: SubtitleStyle, blockHeight: Double): Double {
        val y = when (style) {
            SubtitleStyle.WORDS -> WORDS_CENTRE
            else -> -(1 - 2 * BOTTOM_INSET) + blockHeight
        }
        return y.coerceIn(-(1 - blockHeight), 1 - blockHeight)
    }

    private const val TEXT = 0.058f
    private const val WORDS_TEXT = 0.08f
    private const val TEXT_WIDTH = 0.86f

    /** Klasik ve kutulu altyazının alt kenarı, kare yüksekliğinin bu payı kadar yukarıda. */
    const val BOTTOM_INSET = 0.25

    /** "Kelime kelime"nin merkezi: karenin üstünden yaklaşık %62 aşağıda. */
    const val WORDS_CENTRE = -0.24
}
