package com.dmrandevu.gallery.media.watermark

/**
 * Filigranın rengi.
 *
 * NEDEN BİRKAÇ TANE: koyu şerit üstünde beyaz yazı parlak bir gökyüzünde de, karanlık bir
 * gece çekiminde de okunuyor, ama göze batmıyor — bazı hesaplar ise filigranın bir etiket gibi
 * görünmesini, videonun kimden geldiğinin ilk bakışta anlaşılmasını istiyor. Sarı üstünde siyah
 * da o iş için.
 *
 * [id] tercihlerde saklanan değer; Android ile iOS aynı dizgeyi yazıyor. DEĞİŞTİRİLMEZ: bir
 * kimliği yeniden adlandırmak, onu seçmiş herkesi sessizce varsayılana döndürür.
 *
 * Renkler ARGB. [band] null ise şerit yok; yazı okunurluğunu [shadow] ile koruyor.
 * [opacity] bütün etiketin (şerit + yazı birlikte) saydamlığı.
 */
enum class WatermarkLook(
    val id: String,
    val text: Int,
    val band: Int?,
    val shadow: Boolean,
    val opacity: Float
) {
    /** Bugüne kadarki tek görünüm: yarı saydam koyu şerit üstünde beyaz yazı. */
    DARK("koyu", text = 0xFFFFFFFF.toInt(), band = 0x73000000, shadow = false, opacity = 0.62f),

    /** Sarı etiket, siyah yazı: uzaktan bile fark ediliyor. */
    YELLOW("sari", text = 0xFF111111.toInt(), band = 0xFFFFD400.toInt(), shadow = false, opacity = 0.9f),

    /** Beyaz etiket, siyah yazı. */
    LIGHT("beyaz", text = 0xFF111111.toInt(), band = 0xFFFFFFFF.toInt(), shadow = false, opacity = 0.85f),

    /** Şeritsiz beyaz yazı; altındaki gölge onu açık zeminde de okutuyor. */
    SHADOW("golgeli", text = 0xFFFFFFFF.toInt(), band = null, shadow = true, opacity = 0.85f);

    companion object {
        val DEFAULT = DARK

        /** Tanınmayan ya da hiç yazılmamış bir değer (eski kurulum) bugünkü görünüme düşer. */
        fun fromId(id: String?): WatermarkLook = entries.firstOrNull { it.id == id } ?: DEFAULT
    }
}

/**
 * Filigranın karedeki yeri.
 *
 * NEDEN GEZİNEN VARSAYILAN: köşedeki bir filigran tek bir kırpmayla gider. Gezinen, birkaç
 * dakikada bütün kareyi dolaştığı için kırpılacak güvenli bir yer bırakmıyor. Sabit konumlar
 * yine de seçilebiliyor, çünkü bazı hesaplar filigranın yerinde durmasını tercih ediyor.
 */
enum class WatermarkPlacement(val id: String) {
    /** Kare içinde yavaşça dolaşıyor; bkz. [WanderPath]. */
    WANDER("gezinen"),

    /** Üstte ortada sabit, Reels'in başlık çubuğunun hemen altında. */
    TOP("ust"),

    /** Tam ortada, büyük ve soluk. */
    CENTER("orta");

    companion object {
        val DEFAULT = WANDER

        fun fromId(id: String?): WatermarkPlacement = entries.firstOrNull { it.id == id } ?: DEFAULT
    }
}

data class WatermarkStyle(
    val look: WatermarkLook = WatermarkLook.DEFAULT,
    val placement: WatermarkPlacement = WatermarkPlacement.DEFAULT
) {
    companion object {
        val DEFAULT = WatermarkStyle()
    }
}

/** Videoya basılacak filigran: hangi hesabın adı, hangi biçimde. */
data class Watermark(val handle: String, val style: WatermarkStyle = WatermarkStyle.DEFAULT) {
    /** "@" ile başlayan etiket metni; saklanan ad "@" ile de, onsuz da gelebiliyor. */
    val label: String get() = "@${handle.removePrefix("@")}"
}

/**
 * Etiketin karedeki yeri ve boyu: önizleme ile dışa aktarma aynı sayıları buradan alıyor.
 *
 * Konumlar karenin merkezinden ölçülüyor, yarım kare biriminde: -1..1, x sağa, y YUKARI (media3'ün
 * çapa koordinatları da, Core Image da y'yi yukarı sayıyor).
 */
object WatermarkLayout {

    /** Etiketin kapladığı kare genişliği payı. Instagram'ın yeniden kodlamasından sonra okunacak kadar. */
    fun widthFraction(placement: WatermarkPlacement): Double =
        if (placement == WatermarkPlacement.CENTER) CENTER_WIDTH else WIDTH

    /** Etiketin çizildiği yazı boyu (piksel). Büyük çizilip küçültülüyor ki 4K karede de net kalsın. */
    fun textPixels(placement: WatermarkPlacement): Float =
        if (placement == WatermarkPlacement.CENTER) CENTER_TEXT_PIXELS else TEXT_PIXELS

    /**
     * [labelPixels] genişliğindeki çizimin [framePixels] genişliğindeki karede ne kadar
     * küçültüleceği. Payına küçültülüyor, hiç büyütülmüyor: büyütmek harfleri bulanıklaştırır —
     * o yüzden kısa bir ad geniş bir karede payından küçük kalıyor.
     */
    fun scale(placement: WatermarkPlacement, labelPixels: Int, framePixels: Int): Double =
        (widthFraction(placement) * framePixels / labelPixels).coerceAtMost(1.0)

    /** Ortadaki büyük etiket, videonun önünü kapatmasın diye soluk. */
    fun opacity(style: WatermarkStyle): Float =
        style.look.opacity * if (style.placement == WatermarkPlacement.CENTER) CENTER_FADE else 1f

    /**
     * Etiketin merkezi, [seconds] anında.
     *
     * [labelWidth] ve [labelHeight] etiketin kareye oranı (genişlik/kare genişliği,
     * yükseklik/kare yüksekliği). Yarım kare biriminde etiketin yarı boyu da tam olarak bu oran;
     * çıkarılınca etiketin tamamı karede kalıyor.
     */
    fun centre(
        placement: WatermarkPlacement,
        path: WanderPath,
        seconds: Double,
        labelWidth: Double,
        labelHeight: Double
    ): Pair<Double, Double> = when (placement) {
        WatermarkPlacement.WANDER -> {
            val reachX = (1 - labelWidth - MARGIN).coerceAtLeast(0.0)
            val reachY = (1 - labelHeight - MARGIN).coerceAtLeast(0.0)
            path.x(seconds) * reachX to path.y(seconds) * reachY
        }
        // Üst kenarı karenin üstünden TOP_INSET kadar aşağıda. Etiket ne kadar uzun olursa olsun
        // karenin altına taşmasın diye alttan sınırlı.
        WatermarkPlacement.TOP ->
            0.0 to (1 - 2 * TOP_INSET - labelHeight).coerceAtLeast(-(1 - labelHeight))
        WatermarkPlacement.CENTER -> 0.0 to 0.0
    }

    /**
     * "Üstte sabit" etiketin alt kenarı, karenin yüksekliğine oranla (yukarıdan); başka yerlerde
     * null. Başlık bunun altına iniyor: filigran her şeyin üstüne basılıyor ve başlığın ilk satırını
     * örterdi (bkz. TitleLayout.top). [labelWidth] ve [labelHeight] etiket çiziminin pikselleri.
     */
    fun bottomEdge(
        placement: WatermarkPlacement,
        labelWidth: Int,
        labelHeight: Int,
        frameWidth: Int,
        frameHeight: Int
    ): Double? {
        if (placement != WatermarkPlacement.TOP || frameHeight <= 0) return null
        return TOP_INSET + labelHeight * scale(placement, labelWidth, frameWidth) / frameHeight
    }

    private const val WIDTH = 0.34
    private const val CENTER_WIDTH = 0.62
    private const val TEXT_PIXELS = 96f
    private const val CENTER_TEXT_PIXELS = 160f
    private const val CENTER_FADE = 0.5f

    /** Etiketi kenardan uzak tutuyor; oynatıcılar ve kırpmalar kenarı yiyor. */
    const val MARGIN = 0.04

    /**
     * Üstte sabit etiketin üst kenarı, karenin yüksekliğinin bu payı kadar aşağıda.
     *
     * NEDEN: Reels'te karenin üst ~%10'unu başlık ve kamera simgesi kaplıyor; altı ise açıklama,
     * ses ve beğeni düğmeleriyle dolu. Bu pay etiketi başlığın hemen altına, boş kalan bantta
     * tutuyor.
     */
    const val TOP_INSET = 0.12
}
