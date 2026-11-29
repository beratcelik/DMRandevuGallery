package com.dmrandevu.gallery.media.title

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import androidx.media3.common.OverlaySettings
import androidx.media3.common.util.Size
import androidx.media3.common.util.UnstableApi
import androidx.media3.effect.BitmapOverlay
import androidx.media3.effect.StaticOverlaySettings
import com.dmrandevu.gallery.media.frame.VerticalFill
import com.dmrandevu.gallery.media.frame.VerticalFrame
import com.dmrandevu.gallery.media.watermark.Watermark
import com.dmrandevu.gallery.media.watermark.WatermarkOverlay
import kotlin.math.ceil
import kotlin.math.floor

/**
 * Başlığı dışa aktarılan videoya basar.
 *
 * Bitmap karenin tamamı değil, başlığın efektleriyle birlikte değebileceği alan
 * ([TitleRenderer.Laid.reach]): tam kare her karede 8 MB demekti. Efekt sürerken her karede aynı
 * bitmap yeniden çiziliyor — BitmapOverlay dokuyu bitmap'in nesnesi ya da `generationId`'si
 * değişince yeniden yüklüyor (media3 1.8.1). Efekt bitince başlık durağan: bitmap bir kez çizilip
 * solmaya kadar dokunulmuyor, doku da yeniden yüklenmiyor.
 *
 * [canvasFor], basılacağı karenin boyuna göre başlığın yerleşeceği kare ([titleStage]).
 */
@UnstableApi
class TitleOverlay(
    private val title: VideoTitle,
    private val canvasFor: (frameWidth: Int, frameHeight: Int) -> TitleCanvas = { w, h -> TitleCanvas(w, h) }
) : BitmapOverlay() {

    private var laid: TitleRenderer.Laid? = null
    private var canvasBitmap: Bitmap = EMPTY
    private var left = 0
    private var top = 0
    private var settings: OverlaySettings = StaticOverlaySettings.Builder().build()

    // BitmapOverlay aynı kare için getBitmap'i birden çok kez çağırıyor (boyut, doku); aynı anı
    // ikinci kez çizmemek için.
    private var drawnAtUs = Long.MIN_VALUE
    private var stillDrawn = false

    override fun configure(videoSize: Size) {
        super.configure(videoSize)
        val width = videoSize.width
        val height = videoSize.height
        val laid = TitleRenderer.layout(title, canvasFor(width, height))
        this.laid = laid
        // Alan karenin içine kırpılıyor: taşan kısım zaten görünmezdi.
        val reach = laid.reach
        left = floor(reach.left).toInt().coerceIn(0, width - 1)
        top = floor(reach.top).toInt().coerceIn(0, height - 1)
        val right = ceil(reach.right).toInt().coerceIn(left + 1, width)
        val bottom = ceil(reach.bottom).toInt().coerceIn(top + 1, height)
        canvasBitmap = Bitmap.createBitmap(right - left, bottom - top, Bitmap.Config.ARGB_8888)
        // Çapa, alanın merkezinin karedeki yeri; -1..1, y yukarı (bkz. WatermarkLayout).
        val centreX = (left + right) / 2.0 / width * 2 - 1
        val centreY = 1 - (top + bottom) / 2.0 / height * 2
        settings = StaticOverlaySettings.Builder()
            .setBackgroundFrameAnchor(centreX.toFloat(), centreY.toFloat())
            .build()
        drawnAtUs = Long.MIN_VALUE
        stillDrawn = false
    }

    override fun getBitmap(presentationTimeUs: Long): Bitmap {
        val laid = laid ?: return EMPTY
        if (!TitleMotion.visible(presentationTimeUs)) {
            stillDrawn = false
            return EMPTY
        }
        if (presentationTimeUs == drawnAtUs) return canvasBitmap
        val still = laid.still(presentationTimeUs)
        if (still && stillDrawn) return canvasBitmap
        canvasBitmap.eraseColor(Color.TRANSPARENT)
        val canvas = Canvas(canvasBitmap)
        canvas.translate(-left.toFloat(), -top.toFloat())
        TitleRenderer.draw(canvas, laid, presentationTimeUs)
        drawnAtUs = presentationTimeUs
        stillDrawn = still
        return canvasBitmap
    }

    override fun getOverlaySettings(presentationTimeUs: Long): OverlaySettings = settings

    private companion object {
        /** Başlık yokken: tek saydam piksel. */
        val EMPTY: Bitmap = Bitmap.createBitmap(1, 1, Bitmap.Config.ARGB_8888)
    }
}

/**
 * Başlığın nereye basılacağı: videonun kendi karesi ya da 9:16 çerçeve ([plan] null değilse).
 * Dışa aktarma, oynatıcının üstündeki çizim ve başlık sayfasının önizlemesi aynı kararı buradan alıyor.
 */
class TitleStage(val canvas: TitleCanvas, val plan: VerticalFrame.Plan?) {
    /** Başlık 9:16 çerçeveye, videonun üstündeki banda basılıyor. */
    val inFrame: Boolean get() = plan != null
}

/**
 * [videoWidth]×[videoHeight] (dik duruşuyla) bir videonun başlığı nerede: 9:16 dışa aktarma açıksa
 * ([vertical]) ve videonun üstünde/altında bant kalıyorsa çerçevede, değilse videonun kendi karesinde.
 * [watermark] "üstte sabit" ise başlık onun altına iniyor.
 */
fun titleStage(videoWidth: Int, videoHeight: Int, watermark: Watermark?, vertical: VerticalFill?): TitleStage {
    val watermarkBottom = WatermarkOverlay.bottomEdge(watermark, videoWidth, videoHeight)
    val plan = vertical?.let { VerticalFrame.plan(videoWidth, videoHeight) }?.takeIf { TitleLayout.usesFrame(it) }
    return if (plan != null) {
        TitleStage(TitleLayout.canvasInFrame(plan, watermarkBottom), plan)
    } else {
        TitleStage(TitleCanvas(videoWidth, videoHeight, watermarkBottom), null)
    }
}
