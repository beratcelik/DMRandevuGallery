package com.dmrandevu.gallery.media.frame

import kotlin.math.abs
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * 9:16 dışa aktarmada videonun üstünde/altında (ya da yanlarında) kalan boşluğun dolgusu.
 *
 * [id] tercihlerde saklanan değer; Android ile iOS aynı dizgeyi yazıyor. DEĞİŞTİRİLMEZ.
 */
enum class VerticalFill(val id: String) {
    BLACK("siyah"),
    WHITE("beyaz"),

    /** Videonun kendisi, kareyi dolduracak kadar büyütülmüş, bulanık ve biraz koyulaştırılmış. */
    BLUR("bulanik");

    companion object {
        val DEFAULT = BLACK

        fun fromId(id: String?): VerticalFill = entries.firstOrNull { it.id == id } ?: DEFAULT
    }
}

/**
 * Bir videonun 9:16 kareye nasıl oturacağı: kare ne boyda, video onun neresinde.
 *
 * NEDEN: Reels ve Hikaye 9:16; yatay bir dashcam videosu oraya olduğu gibi giderse Instagram onu
 * kendi bildiği gibi kırpıyor ya da küçük gösteriyor. Ayarlar'daki seçenek açıkken video kırpılmadan,
 * ortalanarak 9:16 bir kareye konuyor; boşluk seçilen dolguyla kapanıyor. Zaten 9:16 olan video hiç
 * dokunulmadan geçiyor. iOS ikizi `VerticalFrame.swift`; sayılar aynı.
 */
object VerticalFrame {

    /** Hedef en-boy oranı. */
    const val ASPECT = 9.0 / 16.0

    /** Bu kadar yakın olan zaten 9:16 sayılıyor: 1080×1920 de 720×1280 de, 1080×1918 de. */
    const val TOLERANCE = 0.01

    /** Kare bundan geniş olmuyor: Reels 1080×1920'den büyüğünü zaten küçültüyor. */
    const val MAX_WIDTH = 1080

    /**
     * Çıktı karesi ([width]×[height]) ve videonun onun içindeki yeri (sol üst köşe ve boy, piksel).
     * Video hiçbir zaman büyütülmüyor; kare büyükse küçültülüyor.
     */
    data class Plan(
        val width: Int,
        val height: Int,
        val videoLeft: Int,
        val videoTop: Int,
        val videoWidth: Int,
        val videoHeight: Int
    )

    /** [width]×[height] (dik duruşuyla) zaten 9:16 mı. */
    fun isVertical(width: Int, height: Int): Boolean =
        width > 0 && height > 0 && abs(width.toDouble() / height - ASPECT) <= ASPECT * TOLERANCE

    /** [width]×[height] bir videonun 9:16 planı, ya da zaten 9:16'ysa (ya da boyu bilinmiyorsa) null. */
    fun plan(width: Int, height: Int): Plan? {
        if (width <= 0 || height <= 0 || isVertical(width, height)) return null
        val aspect = width.toDouble() / height
        return if (aspect > ASPECT) {
            // Kareden geniş (yatay, kare, 4:5): video kare genişliğinde, üstte ve altta boşluk.
            val frameWidth = even(min(width, MAX_WIDTH).toDouble())
            val frameHeight = even(frameWidth / ASPECT)
            val videoHeight = even(frameWidth / aspect)
            Plan(frameWidth, frameHeight, 0, (frameHeight - videoHeight) / 2, frameWidth, videoHeight)
        } else {
            // Kareden uzun (telefon ekranı kaydı): video kare boyunda, yanlarda boşluk.
            val frameHeight = even(min(height.toDouble(), MAX_WIDTH / ASPECT))
            val frameWidth = even(frameHeight * ASPECT)
            val videoWidth = even(frameHeight * aspect)
            Plan(frameWidth, frameHeight, (frameWidth - videoWidth) / 2, 0, videoWidth, frameHeight)
        }
    }

    /** Kodlayıcılar çift boy istiyor. */
    private fun even(value: Double): Int = ((value / 2).roundToInt() * 2).coerceAtLeast(2)

    /**
     * Bulanık dolgunun ölçüleri, karenin genişliğine oranla: [BLUR_STEP] örnekler arası adım, dokuza
     * dokuz örnek ve iki adımlık sigma, yani ~%2 genişliğinde yumuşak bir bulanıklık. [BLUR_DIM]
     * dolgunun parlaklığı: video önde okunsun diye arkası biraz koyu.
     */
    const val BLUR_STEP = 0.009f
    const val BLUR_SIGMA = 2 * BLUR_STEP
    const val BLUR_DIM = 0.7f
}
