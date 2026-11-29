package com.dmrandevu.gallery.media.title

import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Typeface
import android.text.TextPaint
import kotlin.math.roundToInt

/**
 * Başlığı bir Canvas'a, karenin piksel koordinatlarında, verilen andaki hâliyle çizer.
 *
 * Oynatıcının üstündeki çizim (TitlePlaybackOverlay), dışa aktarma ([TitleOverlay]) ve başlık
 * sayfasındaki önizleme aynı çizimi kullanıyor: ayrı bir çizim, dışa aktarılandan sessizce
 * ayrışabilirdi. Ölçüler [TitleLayout]'ta, zamanlama [TitleMotion]'da; burada yalnızca boya var.
 * iOS ikizi `TitleRenderer.swift`.
 */
object TitleRenderer {

    /**
     * Bir kelime, Patlama'da tek tek büyüdüğü için yeriyle birlikte. [outline] kelimenin harflerinin
     * birleştirilmiş çizgisi, karedeki yerinde.
     *
     * NEDEN BİRLEŞTİRİLMİŞ ÇİZGİ: sistem yazısı değişken bir font ve harflerin parçaları üst üste
     * biniyor (K'nin bacakları, r'nin kolu). Yazıyı doğrudan konturlamak o binen kenarları da çiziyor,
     * harflerin içinde siyah çizgiler kalıyordu (emülatörde dışa aktarılan karede görüldü). Birleşimden
     * sonra yalnızca dış kenar kalıyor.
     */
    class PlacedWord(val text: String, val line: Int, val left: Float, val width: Float, val outline: Path)

    /**
     * Bir kez ölçülmüş başlık: her karede yeniden ölçmek, bir dakikalık videoda binlerce kez aynı
     * hesap demekti. Kalemler (Paint) de burada; [draw] saydamlık için onları geçici değiştiriyor,
     * o yüzden bir [Laid] aynı anda tek bir iş parçacığında çizilmeli.
     */
    class Laid internal constructor(
        val title: VideoTitle,
        val lines: List<String>,
        val geometry: TitleGeometry,
        internal val fill: TextPaint,
        internal val stroke: TextPaint?,
        internal val words: List<PlacedWord>
    ) {
        val style: TitleStyle get() = title.style
        internal val box = Paint(Paint.ANTI_ALIAS_FLAG)

        /** Sırayla beliren birimler: Patlama'da kelimeler, ötekilerde satırlar. */
        val units: Int get() = if (style == TitleStyle.POP) words.size else lines.size

        /** Efektler dahil çizimin değebileceği en geniş alan. */
        val reach: TitleBox = geometry.bounds.let { b ->
            val o = TitleLayout.overflow(style, geometry)
            TitleBox(b.left - o, b.top - o, b.right + o, b.bottom + o)
        }

        fun still(timeUs: Long): Boolean = TitleMotion.still(style, units, timeUs)

        /** Aynı başlık, [dx]/[dy] piksel kaydırılmış (kalemler ortak). */
        internal fun translated(dx: Float, dy: Float) = Laid(
            title, lines, geometry.translated(dx, dy), fill, stroke,
            words.map { PlacedWord(it.text, it.line, it.left + dx, it.width, Path(it.outline).apply { offset(dx, dy) }) }
        )
    }

    /**
     * [title]'ı [canvas]'ta yerleştirir: elle verilmiş bir yeri varsa oraya (kareden taşmadan), yoksa
     * Reels başlığının altına ya da 9:16 çerçevede videonun üstündeki banda ([TitleLayout.autoTop]).
     */
    fun layout(title: VideoTitle, canvas: TitleCanvas): Laid {
        val base = TitleLayout.top(canvas.watermarkBottom)
        val laid = layoutAt(title, canvas.width, canvas.height, base)
        val bounds = laid.geometry.bounds
        title.position?.let { position ->
            val (left, top) = TitleLayout.clampPosition(
                position, bounds.width, bounds.height, canvas.width, canvas.height
            )
            return laid.translated(left - bounds.left, top - bounds.top)
        }
        val top = TitleLayout.autoTop(base, bounds.height.toDouble() / canvas.height, canvas.videoTop)
        return if (top == base) laid else laid.translated(0f, ((top - base) * canvas.height).toFloat())
    }

    /** [title]'ı üst kenarı [top]'ta (karenin boyuna oranla) olacak şekilde yerleştirir. */
    private fun layoutAt(title: VideoTitle, frameWidth: Int, frameHeight: Int, top: Double): Laid {
        val style = title.style
        val base = TitleLayout.textPixels(style, frameWidth, frameHeight)
        val fill = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            textSize = base
            typeface = TYPEFACE
            color = textColour(style)
        }
        // Patlama'da kalın kontur kelime aralığını yiyor ("çocuklarıda"); her boşluğa kontur kadar pay.
        val extraGap = if (style == TitleStyle.POP) TitleLayout.STROKE else 0f
        fun measure(text: String, size: Float) = fill.measureText(text) + text.count { it == ' ' } * extraGap * size
        val fit = TitleText.fit(title.text, TitleLayout.maxTextWidth(style, frameWidth, base)) { measure(it, base) }
        val size = base * fit.scale
        fill.textSize = size
        val geometry = TitleLayout.geometry(
            style, frameWidth, frameHeight, top, size, fit.lines.map { measure(it, size) }
        )
        val stroke = if (style == TitleStyle.POP) {
            TextPaint(fill).apply {
                this.style = Paint.Style.STROKE
                strokeWidth = size * TitleLayout.STROKE
                strokeJoin = Paint.Join.ROUND
                color = TitleLayout.BLACK
            }
        } else {
            null
        }
        val words = if (style == TitleStyle.POP) {
            val space = fill.measureText(" ") + extraGap * size
            fit.lines.flatMapIndexed { line, text ->
                var x = geometry.textLefts[line]
                text.split(' ').filter { it.isNotEmpty() }.map { word ->
                    val width = fill.measureText(word)
                    val outline = Path().apply {
                        fill.getTextPath(word, 0, word.length, x, geometry.baselines[line], this)
                        op(Path(), Path.Op.UNION)
                    }
                    PlacedWord(word, line, x, width, outline).also { x += width + space }
                }
            }
        } else {
            emptyList()
        }
        return Laid(title, fit.lines, geometry, fill, stroke, words)
    }

    /** [laid]'i [timeUs] anındaki hâliyle çizer; başlığın görünmediği anlarda hiçbir şey çizmez. */
    fun draw(canvas: Canvas, laid: Laid, timeUs: Long) {
        if (!TitleMotion.visible(timeUs) || laid.lines.isEmpty()) return
        var alpha = TitleMotion.fade(timeUs)
        if (laid.style == TitleStyle.FLASH) alpha *= TitleMotion.slamAlpha(timeUs)
        if (alpha <= 0f) return
        val r = laid.reach
        // Saydamlık bütün başlığa birden: kutuyu ve yazıyı ayrı ayrı soldurmak, kutunun yazının
        // arkasından görünmesi demekti.
        val saved = if (alpha < 1f) {
            canvas.saveLayerAlpha(r.left, r.top, r.right, r.bottom, (alpha * 255).roundToInt())
        } else {
            canvas.save()
        }
        when (laid.style) {
            TitleStyle.BRACKET -> drawBracket(canvas, laid, timeUs)
            TitleStyle.HIGHLIGHT -> drawHighlight(canvas, laid, timeUs)
            TitleStyle.POP -> drawPop(canvas, laid, timeUs)
            TitleStyle.FLASH -> drawFlash(canvas, laid, timeUs)
        }
        canvas.restoreToCount(saved)
    }

    /**
     * Bant ortasından açılıyor; kutular bandın içinden, sol kenarı bandın görünen şeridinde kesilerek
     * sağa kayıyor — örnekteki gibi yazı bandın "arkasından" çıkıyor.
     */
    private fun drawBracket(canvas: Canvas, laid: Laid, timeUs: Long) {
        val g = laid.geometry
        val bar = g.bar ?: return
        val height = bar.height * TitleMotion.bar(timeUs)
        laid.box.color = TitleLayout.RED
        canvas.drawRect(bar.left, bar.centreY - height / 2, bar.right, bar.centreY + height / 2, laid.box)

        val slide = TitleMotion.slide(timeUs)
        if (slide <= 0f) return
        val widest = g.boxes.maxOf { it.width }
        canvas.save()
        canvas.clipRect(g.boxes.first().left, laid.reach.top, laid.reach.right, laid.reach.bottom)
        canvas.translate(-widest * (1 - slide), 0f)
        drawBoxes(canvas, laid, TitleLayout.WHITE)
        canvas.restore()
    }

    /** Her satırın sarısı soldan sağa açılıyor ve yazıyı da birlikte açıyor; satırlar sırayla. */
    private fun drawHighlight(canvas: Canvas, laid: Laid, timeUs: Long) {
        val g = laid.geometry
        val radius = g.size * HIGHLIGHT_RADIUS
        laid.box.color = TitleLayout.YELLOW
        g.boxes.forEachIndexed { i, b ->
            val p = TitleMotion.wipe(timeUs, i)
            if (p <= 0f) return@forEachIndexed
            canvas.save()
            canvas.clipRect(b.left, b.top, b.left + b.width * p, b.bottom)
            canvas.drawRoundRect(b.left, b.top, b.right, b.bottom, radius, radius, laid.box)
            canvas.drawText(laid.lines[i], g.textLefts[i], g.baselines[i], laid.fill)
            canvas.restore()
        }
    }

    /** Kelimeler sırayla, kendi ortalarından büyüyüp hedeflerini aşarak yerine oturuyor. */
    private fun drawPop(canvas: Canvas, laid: Laid, timeUs: Long) {
        val g = laid.geometry
        val stroke = laid.stroke ?: return
        laid.words.forEachIndexed { j, word ->
            val p = TitleMotion.pop(timeUs, j, laid.words.size)
            if (p <= 0f) return@forEachIndexed
            val scale = TitleMotion.popScale(p)
            val alpha = (TitleMotion.popAlpha(p) * 255).roundToInt()
            val baseline = g.baselines[word.line]
            canvas.save()
            canvas.scale(scale, scale, word.left + word.width / 2, baseline - TitleLayout.CAP * g.size / 2)
            stroke.alpha = alpha
            laid.fill.alpha = alpha
            canvas.drawPath(word.outline, stroke)
            canvas.drawPath(word.outline, laid.fill)
            canvas.restore()
        }
        stroke.alpha = 255
        laid.fill.alpha = 255
    }

    /** Blok büyükten çarparak geliyor, oturduğu an beyaz parlıyor ve sönerek titriyor. */
    private fun drawFlash(canvas: Canvas, laid: Laid, timeUs: Long) {
        val g = laid.geometry
        val scale = TitleMotion.slam(timeUs)
        val bounds = g.bounds
        canvas.save()
        canvas.translate(TitleMotion.shake(timeUs) * g.size, 0f)
        canvas.scale(scale, scale, bounds.centreX, bounds.centreY)
        drawBoxes(canvas, laid, TitleLayout.RED)
        val flash = TitleMotion.flash(timeUs)
        if (flash > 0f) {
            laid.box.color = TitleLayout.WHITE
            laid.box.alpha = (flash * FLASH_PEAK * 255).roundToInt()
            g.boxes.forEach { canvas.drawRect(it.left, it.top, it.right, it.bottom, laid.box) }
            laid.box.alpha = 255
        }
        canvas.restore()
    }

    private fun drawBoxes(canvas: Canvas, laid: Laid, colour: Int) {
        val g = laid.geometry
        laid.box.color = colour
        g.boxes.forEachIndexed { i, b ->
            canvas.drawRect(b.left, b.top, b.right, b.bottom, laid.box)
            canvas.drawText(laid.lines[i], g.textLefts[i], g.baselines[i], laid.fill)
        }
    }

    private fun textColour(style: TitleStyle): Int = when (style) {
        TitleStyle.BRACKET, TitleStyle.HIGHLIGHT -> TitleLayout.INK
        TitleStyle.POP, TitleStyle.FLASH -> TitleLayout.WHITE
    }

    /** En kalın sistem yazısı (Roboto Black); iOS'ta SF'nin "black" ağırlığı. */
    private val TYPEFACE: Typeface = Typeface.create(Typeface.DEFAULT, 900, false)

    /** Flaş'ın parlamasının en beyaz anı; tam beyaz yazıyı bir an tümden siliyordu. */
    private const val FLASH_PEAK = 0.85f

    /** Fosforlu kutuların köşesi, yazı boyuna oranla: kalemle çizilmiş gibi hafif yuvarlak. */
    private const val HIGHLIGHT_RADIUS = 0.1f
}
