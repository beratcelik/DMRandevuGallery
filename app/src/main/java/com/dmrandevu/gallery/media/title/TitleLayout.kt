package com.dmrandevu.gallery.media.title

import com.dmrandevu.gallery.media.frame.VerticalFrame
import kotlin.math.max
import kotlin.math.min

/** Karede bir dikdörtgen, piksel; y aşağı doğru (Canvas'ın ve UIKit'in yönü). */
data class TitleBox(val left: Float, val top: Float, val right: Float, val bottom: Float) {
    val width: Float get() = right - left
    val height: Float get() = bottom - top
    val centreX: Float get() = (left + right) / 2
    val centreY: Float get() = (top + bottom) / 2

    fun union(other: TitleBox) = TitleBox(
        min(left, other.left), min(top, other.top), max(right, other.right), max(bottom, other.bottom)
    )
}

/**
 * Başlığın karedeki her şeyi: kutular, bant, satırların taban çizgisi. Çizen yalnızca boyuyor.
 *
 * [boxes] satır başına bir kutu (Patlama'da kutu boyanmıyor ama satırın yeri yine o). [textLefts]
 * her satırın yazısının sol kenarı, [baselines] taban çizgisi.
 */
class TitleGeometry(
    val size: Float,
    val boxes: List<TitleBox>,
    val textLefts: List<Float>,
    val baselines: List<Float>,
    /** Köşeli'nin kırmızı bandı; ötekilerde null. */
    val bar: TitleBox?
) {
    /** Bütün başlığın kapladığı yer; efektlerin taşması ([TitleLayout.overflow]) hariç. */
    val bounds: TitleBox = (listOfNotNull(bar) + boxes).reduceOrNull { a, b -> a.union(b) } ?: TitleBox(0f, 0f, 0f, 0f)

    /** Aynı başlık, [dx]/[dy] piksel kaydırılmış. */
    fun translated(dx: Float, dy: Float) = TitleGeometry(
        size = size,
        boxes = boxes.map { TitleBox(it.left + dx, it.top + dy, it.right + dx, it.bottom + dy) },
        textLefts = textLefts.map { it + dx },
        baselines = baselines.map { it + dy },
        bar = bar?.let { TitleBox(it.left + dx, it.top + dy, it.right + dx, it.bottom + dy) }
    )
}

/**
 * Başlığın konacağı kare ve yerini etkileyenler.
 *
 * [watermarkBottom]: karede "üstte sabit" bir filigran varsa alt kenarı (oran), başlık onun altına
 * iniyor. [videoTop]: başlık 9:16 çerçeveye basılıyorsa videonun çerçevedeki üst kenarı (oran);
 * başlık üstteki banda sığıyorsa oraya, videonun hemen üstüne iniyor ([TitleLayout.autoTop]).
 */
data class TitleCanvas(
    val width: Int,
    val height: Int,
    val watermarkBottom: Double? = null,
    val videoTop: Double? = null
)

/**
 * Başlığın ölçüleri ve yeri: oynatıcının üstündeki çizim, dışa aktarma ve önizleme aynı sayıları
 * buradan alıyor. Ölçüler yazı boyuna oranla; yazı boyu karenin kısa kenarına.
 *
 * Örnekten ölçülenler (Köşeli): satır kutusu yazı boyunun ~1,34 katı, kutular arasında boşluk yok,
 * bant yazı boyunun ~1,5 katı genişliğinde ve kutuların üstünden/altından ~0,45 taşıyor; kutular
 * bandın sağ kısmını örttüğü için bant "[" gibi görünüyor. iOS ikizi `TitleLayout.swift`.
 */
object TitleLayout {

    /** Taban yazı boyu (piksel). Kısa kenara göre: yatay bir karede başlık bütün genişliğe yayılmasın. */
    fun textPixels(style: TitleStyle, frameWidth: Int, frameHeight: Int): Float =
        min(frameWidth, frameHeight) * if (style == TitleStyle.POP) POP_SIZE else SIZE

    /**
     * Başlığın üst kenarı, karenin yüksekliğine oranla.
     *
     * NEDEN FİLİGRANA BAKIYOR: "üstte sabit" filigran da Reels başlığının hemen altında duruyor ve
     * her şeyin üstüne basılıyor; başlık oraya konsaydı ilk satırı filigranın altında kalırdı.
     * [watermarkBottom], öyle bir filigran varsa onun alt kenarı (yine orana).
     */
    fun top(watermarkBottom: Double?): Double =
        max(TOP_INSET, (watermarkBottom ?: 0.0) + WATERMARK_GAP)

    /**
     * Başlığın kendi bulduğu üst kenar (oran): [videoTop] verilmişse ve başlık ([blockHeight], oran)
     * çerçevenin üst bandına sığıyorsa videonun hemen üstüne, sığmıyorsa [base]'e.
     *
     * NEDEN VİDEONUN HEMEN ÜSTÜ: yatay bir video 9:16 çerçevede ortada duruyor ve üstünde boş bir bant
     * kalıyor. Başlık videonun üstüne değil o banda konuyor (sahibi 9:16'yı açınca başlığın siyah alana
     * gelmesini istedi); bandın altına, videoya yaslı durması haber sayfalarındaki gibi okunuyor. Reels
     * başlığının altında kalmak ([base]) yine şart.
     */
    fun autoTop(base: Double, blockHeight: Double, videoTop: Double?): Double {
        if (videoTop == null) return base
        val above = videoTop - VIDEO_GAP - blockHeight
        return if (above >= base) above else base
    }

    /**
     * Elle verilmiş yeri ([position]) bloğun kareden taşmayacağı yere çeker; sonuç bloğun sol üst
     * köşesi, piksel. Blok kareden büyükse kenara yaslanıyor.
     */
    fun clampPosition(
        position: TitlePosition,
        blockWidth: Float,
        blockHeight: Float,
        frameWidth: Int,
        frameHeight: Int
    ): Pair<Float, Float> {
        val left = (position.x * frameWidth).toFloat().coerceIn(0f, max(0f, frameWidth - blockWidth))
        val top = (position.y * frameHeight).toFloat().coerceIn(0f, max(0f, frameHeight - blockHeight))
        return left to top
    }

    /**
     * 9:16 dışa aktarmada başlık çerçeveye mi basılıyor: yalnızca videonun üstünde ve altında bant
     * kalıyorsa (yatay, kare, 4:5). Videodan uzun bir karede bantlar yanlarda; başlık orada da videonun
     * kendi karesinde, oynatıcıda göründüğü gibi kalıyor.
     */
    fun usesFrame(plan: VerticalFrame.Plan?): Boolean = plan != null && plan.videoTop > 0

    /**
     * Başlığın 9:16 çerçevedeki karesi. [watermarkBottomOnVideo], videoya basılan "üstte sabit"
     * filigranın videodaki alt kenarı (oran); çerçeveye çevriliyor.
     */
    fun canvasInFrame(plan: VerticalFrame.Plan, watermarkBottomOnVideo: Double?) = TitleCanvas(
        width = plan.width,
        height = plan.height,
        watermarkBottom = watermarkBottomOnVideo?.let { (plan.videoTop + it * plan.videoHeight) / plan.height },
        videoTop = plan.videoTop.toDouble() / plan.height
    )

    /** Bir satırın yazısının en fazla genişliği (piksel), taban boyda. */
    fun maxTextWidth(style: TitleStyle, frameWidth: Int, size: Float): Float = when (style) {
        TitleStyle.BRACKET -> frameWidth * (1 - 2 * MARGIN) - (BAR_STRIP + 2 * PAD_X) * size
        TitleStyle.HIGHLIGHT, TitleStyle.FLASH -> frameWidth * (1 - 2 * MARGIN) - 2 * PAD_X * size
        TitleStyle.POP -> frameWidth * (1 - 2 * POP_MARGIN) - STROKE * size
    }

    /**
     * Satırların yerleşimi. [top] karenin yüksekliğine oranla ([top]), [size] sığdırılmış yazı boyu,
     * [lineWidths] her satırın o boydaki genişliği.
     */
    fun geometry(
        style: TitleStyle,
        frameWidth: Int,
        frameHeight: Int,
        top: Double,
        size: Float,
        lineWidths: List<Float>
    ): TitleGeometry {
        val boxHeight = BOX_HEIGHT.getValue(style) * size
        val gap = if (style == TitleStyle.HIGHLIGHT) HIGHLIGHT_GAP * size else 0f
        val pad = if (style == TitleStyle.POP) 0f else PAD_X * size
        val margin = frameWidth * MARGIN
        val startY = (top * frameHeight).toFloat() + if (style == TitleStyle.BRACKET) BAR_OVERHANG * size else 0f
        val boxLeft = if (style == TitleStyle.BRACKET) margin + BAR_STRIP * size else margin

        val boxes = lineWidths.mapIndexed { i, width ->
            val y = startY + i * (boxHeight + gap)
            val boxWidth = width + 2 * pad
            val left = when (style) {
                TitleStyle.BRACKET, TitleStyle.HIGHLIGHT -> boxLeft
                TitleStyle.POP, TitleStyle.FLASH -> (frameWidth - boxWidth) / 2
            }
            TitleBox(left, y, left + boxWidth, y + boxHeight)
        }
        val bar = if (style == TitleStyle.BRACKET && boxes.isNotEmpty()) {
            TitleBox(
                margin,
                boxes.first().top - BAR_OVERHANG * size,
                margin + BAR_WIDTH * size,
                boxes.last().bottom + BAR_OVERHANG * size
            )
        } else {
            null
        }
        return TitleGeometry(
            size = size,
            boxes = boxes,
            textLefts = boxes.map { it.left + pad },
            // Büyük harfler kutunun dikey ortasında: Türkçe noktalar (İ, Ö, Ü) üstte, kuyruklar
            // (ğ, ş, ç) altta aynı payı buluyor.
            baselines = boxes.map { it.centreY + CAP * size / 2 },
            bar = bar
        )
    }

    /**
     * Efektlerin kutuların dışına taşabileceği pay, yazı boyuna oranla: Patlama'da kelimeler
     * hedeflerini aşıyor, Flaş'ta blok büyükten geliyor ve titriyor. Dışa aktarma bu payı da
     * kapsayan bir alan çiziyor.
     */
    fun overflow(style: TitleStyle, geometry: TitleGeometry): Float = when (style) {
        TitleStyle.FLASH -> max(geometry.bounds.width, geometry.bounds.height) * (TitleMotion.SLAM_FROM - 1f) / 2 +
            TitleMotion.SHAKE_AMPLITUDE * geometry.size
        TitleStyle.POP -> geometry.size * 0.4f
        else -> 0f
    }

    /** Kırmızı, beyaz, sarı: renkler ARGB, iki platformda aynı. */
    const val RED = 0xFFE10600.toInt()
    const val WHITE = 0xFFFFFFFF.toInt()
    const val YELLOW = 0xFFFFD400.toInt()
    const val INK = 0xFF111111.toInt()
    const val BLACK = 0xFF000000.toInt()

    /** Taban yazı boyu, karenin kısa kenarına oranla (örnekte ~%7). */
    const val SIZE = 0.068f
    const val POP_SIZE = 0.085f

    /** Kenar payı, karenin genişliğine oranla. */
    const val MARGIN = 0.05f
    const val POP_MARGIN = 0.07f

    /**
     * Başlığın üst kenarı, en az. Reels'te karenin üst ~%10'unu başlık çubuğu ve kamera simgesi
     * kaplıyor (filigranın "üstte sabit" yeri de bu payla, bkz. WatermarkLayout.TOP_INSET).
     */
    const val TOP_INSET = 0.12
    const val WATERMARK_GAP = 0.015

    /** Bantta duran başlıkla videonun üst kenarı arasındaki boşluk, karenin boyuna oranla. */
    const val VIDEO_GAP = 0.012

    // Yazı boyuna oranla.
    val BOX_HEIGHT = mapOf(
        TitleStyle.BRACKET to 1.34f,
        TitleStyle.HIGHLIGHT to 1.3f,
        TitleStyle.POP to 1.14f,
        TitleStyle.FLASH to 1.34f
    )
    const val PAD_X = 0.2f
    const val HIGHLIGHT_GAP = 0.1f
    const val CAP = 0.71f
    const val BAR_WIDTH = 1.5f
    const val BAR_STRIP = 0.6f
    const val BAR_OVERHANG = 0.45f
    const val STROKE = 0.16f
}
