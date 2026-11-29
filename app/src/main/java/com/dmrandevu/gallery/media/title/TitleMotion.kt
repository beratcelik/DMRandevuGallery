package com.dmrandevu.gallery.media.title

import kotlin.math.PI
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/**
 * Başlığın zamanlaması: ne zaman göründüğü, efektlerin her anda nerede olduğu.
 *
 * Zaman videonun kendi zamanı (mikrosaniye). Oynatıcının üstündeki çizim de dışa aktarma da aynı
 * sayıları buradan okuyor; video döngüye girince başlık da baştan beliriyor, Instagram'da da öyle.
 *
 * NEDEN DÖRT SANİYE: sahibinin örneğinde başlık ~3 sn sonra kalkıyordu. Başlık videonun "kancası";
 * izleyici ilk saniyelerde ne izlediğini anlayınca yazı görüntünün önünden çekiliyor. Dört saniye,
 * üç satırlık bir başlığı okumaya yetiyor.
 *
 * Değerler 0..1 arası ilerlemeler (aksi yazılmadıkça); renk, boy, konum çizenin işi.
 * iOS ikizi `TitleMotion.swift`; sayılar aynı.
 */
object TitleMotion {

    /** Başlık bu anda tamamen kalkmış oluyor. */
    const val END_US = 4_000_000L

    /** Son bu kadarında soluyor. */
    const val FADE_US = 300_000L

    fun visible(timeUs: Long): Boolean = timeUs in 0 until END_US

    /** Bütün başlığın saydamlığı: sonda 1'den 0'a. */
    fun fade(timeUs: Long): Float = ((END_US - timeUs).toFloat() / FADE_US).coerceIn(0f, 1f)

    // ── Köşeli ───────────────────────────────────────────────────────────────

    /** Kırmızı bandın boyu: ortasından açılıyor. */
    fun bar(timeUs: Long): Float = easeOutCubic(progress(timeUs, 0, BAR_US))

    /**
     * Kutuların bandın arkasından çıkışı. Örnekteki gibi bütün satırlar birlikte kayıyor ve
     * yavaşlayarak duruyor.
     */
    fun slide(timeUs: Long): Float = easeOutCubic(progress(timeUs, SLIDE_DELAY_US, SLIDE_US))

    // ── Fosforlu ─────────────────────────────────────────────────────────────

    /** [line]. satırın sarı kutusunun açılan payı; satırlar sırayla, biri bitmeden öbürü başlıyor. */
    fun wipe(timeUs: Long, line: Int): Float =
        easeOutCubic(progress(timeUs, line * WIPE_STAGGER_US, WIPE_US))

    // ── Patlama ──────────────────────────────────────────────────────────────

    /**
     * Kelimeler arası gecikme. Uzun bir başlıkta kelimeler sıklaşıyor: hepsi [POP_SPREAD_US] içinde
     * başlamış oluyor, yoksa on beş kelimelik bir başlığın sonu iki saniye beklerdi.
     */
    fun popStagger(words: Int): Long =
        if (words <= 1) POP_STAGGER_US else min(POP_STAGGER_US, POP_SPREAD_US / (words - 1))

    /** [word]. kelimenin ham ilerlemesi; [popScale] ve [popAlpha] buna bakıyor. */
    fun pop(timeUs: Long, word: Int, words: Int): Float =
        progress(timeUs, word * popStagger(words), POP_US)

    /** Kelimenin boyu: sıfırdan çıkıp hedefini aşıyor (~%10) ve geri oturuyor. */
    fun popScale(p: Float): Float = if (p <= 0f) 0f else easeOutBack(p)

    /** Kelime büyümenin ilk çeyreğinde görünür oluyor; sıfır boyda bir nokta kalmasın. */
    fun popAlpha(p: Float): Float = (p * 4f).coerceIn(0f, 1f)

    // ── Flaş ─────────────────────────────────────────────────────────────────

    /** Bloğun boyu: [SLAM_FROM] katından 1'e, hızla. */
    fun slam(timeUs: Long): Float =
        1f + (SLAM_FROM - 1f) * (1f - easeOutCubic(progress(timeUs, 0, SLAM_US)))

    /** Blok çarparken belirginleşiyor. */
    fun slamAlpha(timeUs: Long): Float = progress(timeUs, 0, SLAM_FADE_US)

    /** Çarpma anındaki beyaz parlama: oturduğu anda tam, sonra sönüyor. */
    fun flash(timeUs: Long): Float =
        if (timeUs < SLAM_US) 0f else 1f - progress(timeUs, SLAM_US, FLASH_US)

    /** Çarpmanın ardından sönen yatay titreme, YAZI BOYU biriminde (çizen piksele çeviriyor). */
    fun shake(timeUs: Long): Float {
        val t = timeUs - SLAM_US
        if (t < 0 || t >= SHAKE_US) return 0f
        val decay = 1f - t.toFloat() / SHAKE_US
        return SHAKE_AMPLITUDE * decay * sin(2 * PI * t / SHAKE_PERIOD_US).toFloat()
    }

    // ── Ortak ────────────────────────────────────────────────────────────────

    /**
     * Efektin bittiği an: bundan sonra solmaya kadar başlık kıpırdamıyor. Dışa aktarma bu aralıkta
     * aynı görüntüyü yeniden kullanıyor. [units], Fosforlu'da satır, Patlama'da kelime sayısı.
     */
    fun settledUs(style: TitleStyle, units: Int): Long {
        val n = max(units, 1)
        return when (style) {
            TitleStyle.BRACKET -> max(BAR_US, SLIDE_DELAY_US + SLIDE_US)
            TitleStyle.HIGHLIGHT -> (n - 1) * WIPE_STAGGER_US + WIPE_US
            TitleStyle.POP -> (n - 1) * popStagger(n) + POP_US
            TitleStyle.FLASH -> SLAM_US + max(FLASH_US, SHAKE_US)
        }
    }

    /** Başlık bu anda durağan mı: efekti bitmiş, solmaya başlamamış. */
    fun still(style: TitleStyle, units: Int, timeUs: Long): Boolean =
        timeUs >= settledUs(style, units) && timeUs < END_US - FADE_US

    fun easeOutCubic(p: Float): Float {
        val q = 1f - p.coerceIn(0f, 1f)
        return 1f - q * q * q
    }

    /** Hedefini bir miktar aşıp geri dönen yavaşlama (CSS'teki "easeOutBack"). */
    fun easeOutBack(p: Float): Float {
        val q = p.coerceIn(0f, 1f) - 1f
        return 1f + BACK_C3 * q * q * q + BACK_C1 * q * q
    }

    /** [timeUs]'nin [startUs]'den başlayan [durationUs]'lik aralıktaki payı. */
    private fun progress(timeUs: Long, startUs: Long, durationUs: Long): Float =
        ((timeUs - startUs).toFloat() / durationUs).coerceIn(0f, 1f)

    const val BAR_US = 220_000L
    const val SLIDE_DELAY_US = 120_000L
    const val SLIDE_US = 650_000L

    const val WIPE_STAGGER_US = 140_000L
    const val WIPE_US = 420_000L

    const val POP_STAGGER_US = 110_000L
    const val POP_SPREAD_US = 1_000_000L
    const val POP_US = 360_000L

    const val SLAM_FROM = 1.5f
    const val SLAM_US = 240_000L
    const val SLAM_FADE_US = 120_000L
    const val FLASH_US = 260_000L
    const val SHAKE_US = 420_000L
    const val SHAKE_PERIOD_US = 90_000L
    const val SHAKE_AMPLITUDE = 0.08f

    private const val BACK_C1 = 1.70158f
    private const val BACK_C3 = BACK_C1 + 1f
}
