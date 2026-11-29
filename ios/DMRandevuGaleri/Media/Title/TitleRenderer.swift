import CoreGraphics
import CoreText
import UIKit

/// Başlığı bir CGContext'e, karenin piksel koordinatlarında (y aşağı), verilen andaki hâliyle çizer.
///
/// Oynatıcının üstündeki çizim (``TitlePlaybackOverlay``), dışa aktarma (``TitleOverlay``) ve başlık
/// sayfasındaki önizleme aynı çizimi kullanıyor: ayrı bir çizim, dışa aktarılandan sessizce
/// ayrışabilirdi. Ölçüler ``TitleLayout``'ta, zamanlama ``TitleMotion``'da; burada yalnızca boya var.
///
/// YAZI, HARFLERİN ÇİZGİSİ OLARAK: her satırın (Patlama'da her kelimenin) harfleri bir kez yola
/// çevriliyor ve birleştiriliyor. SF değişken bir font ve harflerin parçaları üst üste biniyor;
/// yazıyı doğrudan konturlamak o binen kenarları da çiziyordu (Android'de dışa aktarılan karede
/// görüldü: harflerin içinde siyah çizgiler). Yol bir kez kuruluyor, her karede yalnızca boyanıyor.
/// Android ikizi `TitleRenderer.kt`.
enum TitleRenderer {

    /// Bir kelime, Patlama'da tek tek büyüdüğü için yeriyle ve karedeki çizgisiyle birlikte.
    struct PlacedWord {
        let text: String
        let line: Int
        let left: Double
        let width: Double
        let outline: CGPath
    }

    /// Bir kez ölçülmüş başlık: her karede yeniden ölçmek, bir dakikalık videoda binlerce kez aynı
    /// hesap demekti. Değişmez; aynı anda birkaç iş parçacığından çizilebilir.
    final class Laid: @unchecked Sendable {
        let title: VideoTitle
        let lines: [String]
        let geometry: TitleGeometry
        /// Kutulu biçimlerde her satırın yazısı, karedeki yerinde.
        let lineOutlines: [CGPath]
        let words: [PlacedWord]
        /// Efektler dahil çizimin değebileceği en geniş alan.
        let reach: TitleBox

        var style: TitleStyle { title.style }

        /// Sırayla beliren birimler: Patlama'da kelimeler, ötekilerde satırlar.
        var units: Int { style == .pop ? words.count : lines.count }

        func still(_ timeUs: Int64) -> Bool { TitleMotion.still(style, units: units, at: timeUs) }

        /// Aynı başlık, `dx`/`dy` piksel kaydırılmış.
        func translated(dx: Double, dy: Double) -> Laid {
            var move = CGAffineTransform(translationX: dx, y: dy)
            return Laid(
                title: title,
                lines: lines,
                geometry: geometry.translated(dx: dx, dy: dy),
                lineOutlines: lineOutlines.map { $0.copy(using: &move) ?? $0 },
                words: words.map {
                    PlacedWord(
                        text: $0.text, line: $0.line, left: $0.left + dx, width: $0.width,
                        outline: $0.outline.copy(using: &move) ?? $0.outline
                    )
                }
            )
        }

        init(title: VideoTitle, lines: [String], geometry: TitleGeometry, lineOutlines: [CGPath], words: [PlacedWord]) {
            self.title = title
            self.lines = lines
            self.geometry = geometry
            self.lineOutlines = lineOutlines
            self.words = words
            let b = geometry.bounds
            let o = TitleLayout.overflow(title.style, geometry)
            reach = TitleBox(left: b.left - o, top: b.top - o, right: b.right + o, bottom: b.bottom + o)
        }
    }

    /// `title`'ı `canvas`'ta yerleştirir: elle verilmiş bir yeri varsa oraya (kareden taşmadan), yoksa
    /// Reels başlığının altına ya da 9:16 çerçevede videonun üstündeki banda
    /// (``TitleLayout/autoTop(base:blockHeight:videoTop:)``).
    static func layout(_ title: VideoTitle, canvas: TitleCanvas) -> Laid {
        let base = TitleLayout.top(watermarkBottom: canvas.watermarkBottom)
        let laid = layout(title, frameWidth: canvas.width, frameHeight: canvas.height, top: base)
        let bounds = laid.geometry.bounds
        if let position = title.position {
            let placed = TitleLayout.clampPosition(
                position, blockWidth: bounds.width, blockHeight: bounds.height,
                frameWidth: canvas.width, frameHeight: canvas.height
            )
            return laid.translated(dx: placed.left - bounds.left, dy: placed.top - bounds.top)
        }
        let top = TitleLayout.autoTop(base: base, blockHeight: bounds.height / canvas.height, videoTop: canvas.videoTop)
        return top == base ? laid : laid.translated(dx: 0, dy: (top - base) * canvas.height)
    }

    /// `title`'ı üst kenarı `top`'ta (karenin boyuna oranla) olacak şekilde yerleştirir.
    private static func layout(_ title: VideoTitle, frameWidth: Double, frameHeight: Double, top: Double) -> Laid {
        let style = title.style
        let base = TitleLayout.textPixels(style, frameWidth: frameWidth, frameHeight: frameHeight)
        let baseFont = font(base)
        // Patlama'da kalın kontur kelime aralığını yiyor ("çocuklarıda"); her boşluğa kontur kadar pay.
        let extraGap = style == .pop ? TitleLayout.stroke : 0
        func measure(_ text: String, _ font: CTFont, _ size: Double) -> Double {
            width(of: text, font: font) + Double(text.filter { $0 == " " }.count) * extraGap * size
        }
        let fit = TitleText.fit(
            title.text,
            maxWidth: TitleLayout.maxTextWidth(style, frameWidth: frameWidth, size: base)
        ) { measure($0, baseFont, base) }
        let size = base * fit.scale
        let sized = font(size)
        let geometry = TitleLayout.geometry(
            style,
            frameWidth: frameWidth,
            frameHeight: frameHeight,
            top: top,
            size: size,
            lineWidths: fit.lines.map { measure($0, sized, size) }
        )
        var lineOutlines: [CGPath] = []
        var words: [PlacedWord] = []
        if style == .pop {
            let space = width(of: " ", font: sized) + extraGap * size
            for (i, line) in fit.lines.enumerated() {
                var x = geometry.textLefts[i]
                for word in line.split(separator: " ").map(String.init) {
                    let w = width(of: word, font: sized)
                    words.append(PlacedWord(
                        text: word, line: i, left: x, width: w,
                        outline: outline(word, font: sized, x: x, baseline: geometry.baselines[i])
                    ))
                    x += w + space
                }
            }
        } else {
            lineOutlines = fit.lines.enumerated().map { i, line in
                outline(line, font: sized, x: geometry.textLefts[i], baseline: geometry.baselines[i])
            }
        }
        return Laid(title: title, lines: fit.lines, geometry: geometry, lineOutlines: lineOutlines, words: words)
    }

    /// `laid`'i `timeUs` anındaki hâliyle çizer; başlığın görünmediği anlarda hiçbir şey çizmez.
    static func draw(in context: CGContext, _ laid: Laid, timeUs: Int64) {
        guard TitleMotion.visible(timeUs), !laid.lines.isEmpty else { return }
        var alpha = TitleMotion.fade(timeUs)
        if laid.style == .flash { alpha *= TitleMotion.slamAlpha(timeUs) }
        guard alpha > 0 else { return }
        context.saveGState()
        defer { context.restoreGState() }
        // Saydamlık bütün başlığa birden: kutuyu ve yazıyı ayrı ayrı soldurmak, kutunun yazının
        // arkasından görünmesi demekti.
        let layered = alpha < 1
        if layered {
            context.setAlpha(alpha)
            context.beginTransparencyLayer(in: laid.reach.rect, auxiliaryInfo: nil)
        }
        switch laid.style {
        case .bracket: drawBracket(context, laid, timeUs)
        case .highlight: drawHighlight(context, laid, timeUs)
        case .pop: drawPop(context, laid, timeUs)
        case .flash: drawFlash(context, laid, timeUs)
        }
        if layered { context.endTransparencyLayer() }
    }

    /// Bant ortasından açılıyor; kutular bandın içinden, sol kenarı bandın görünen şeridinde kesilerek
    /// sağa kayıyor — örnekteki gibi yazı bandın "arkasından" çıkıyor.
    private static func drawBracket(_ context: CGContext, _ laid: Laid, _ timeUs: Int64) {
        let g = laid.geometry
        guard let bar = g.bar, let first = g.boxes.first else { return }
        let height = bar.height * TitleMotion.bar(timeUs)
        context.setFillColor(color(TitleLayout.red))
        context.fill(CGRect(x: bar.left, y: bar.centreY - height / 2, width: bar.width, height: height))

        let slide = TitleMotion.slide(timeUs)
        guard slide > 0 else { return }
        let widest = g.boxes.map(\.width).max() ?? 0
        context.saveGState()
        context.clip(to: CGRect(
            x: first.left, y: laid.reach.top,
            width: laid.reach.right - first.left, height: laid.reach.height
        ))
        context.translateBy(x: -widest * (1 - slide), y: 0)
        drawBoxes(context, laid, box: TitleLayout.white)
        context.restoreGState()
    }

    /// Her satırın sarısı soldan sağa açılıyor ve yazıyı da birlikte açıyor; satırlar sırayla.
    private static func drawHighlight(_ context: CGContext, _ laid: Laid, _ timeUs: Int64) {
        let g = laid.geometry
        let radius = g.size * highlightRadius
        for (i, box) in g.boxes.enumerated() {
            let p = TitleMotion.wipe(timeUs, line: i)
            guard p > 0 else { continue }
            context.saveGState()
            context.clip(to: CGRect(x: box.left, y: box.top, width: box.width * p, height: box.height))
            context.addPath(CGPath(roundedRect: box.rect, cornerWidth: radius, cornerHeight: radius, transform: nil))
            context.setFillColor(color(TitleLayout.yellow))
            context.fillPath()
            context.addPath(laid.lineOutlines[i])
            context.setFillColor(color(TitleLayout.ink))
            context.fillPath()
            context.restoreGState()
        }
    }

    /// Kelimeler sırayla, kendi ortalarından büyüyüp hedeflerini aşarak yerine oturuyor.
    private static func drawPop(_ context: CGContext, _ laid: Laid, _ timeUs: Int64) {
        let g = laid.geometry
        for (j, word) in laid.words.enumerated() {
            let p = TitleMotion.pop(timeUs, word: j, of: laid.words.count)
            guard p > 0 else { continue }
            let scale = TitleMotion.popScale(p)
            let alpha = TitleMotion.popAlpha(p)
            let cx = word.left + word.width / 2
            let cy = g.baselines[word.line] - TitleLayout.cap * g.size / 2
            context.saveGState()
            context.translateBy(x: cx, y: cy)
            context.scaleBy(x: scale, y: scale)
            context.translateBy(x: -cx, y: -cy)
            context.addPath(word.outline)
            context.setStrokeColor(color(TitleLayout.black, alpha: alpha))
            context.setLineWidth(g.size * TitleLayout.stroke)
            context.setLineJoin(.round)
            context.strokePath()
            context.addPath(word.outline)
            context.setFillColor(color(TitleLayout.white, alpha: alpha))
            context.fillPath()
            context.restoreGState()
        }
    }

    /// Blok büyükten çarparak geliyor, oturduğu an beyaz parlıyor ve sönerek titriyor.
    private static func drawFlash(_ context: CGContext, _ laid: Laid, _ timeUs: Int64) {
        let g = laid.geometry
        let scale = TitleMotion.slam(timeUs)
        let b = g.bounds
        context.saveGState()
        context.translateBy(x: TitleMotion.shake(timeUs) * g.size, y: 0)
        context.translateBy(x: b.centreX, y: b.centreY)
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -b.centreX, y: -b.centreY)
        drawBoxes(context, laid, box: TitleLayout.red)
        let flash = TitleMotion.flash(timeUs)
        if flash > 0 {
            context.setFillColor(color(TitleLayout.white, alpha: flash * flashPeak))
            g.boxes.forEach { context.fill($0.rect) }
        }
        context.restoreGState()
    }

    private static func drawBoxes(_ context: CGContext, _ laid: Laid, box: UInt32) {
        let text = textColour(laid.style)
        for (i, b) in laid.geometry.boxes.enumerated() {
            context.setFillColor(color(box))
            context.fill(b.rect)
            context.addPath(laid.lineOutlines[i])
            context.setFillColor(color(text))
            context.fillPath()
        }
    }

    private static func textColour(_ style: TitleStyle) -> UInt32 {
        switch style {
        case .bracket, .highlight: return TitleLayout.ink
        case .pop, .flash: return TitleLayout.white
        }
    }

    /// En kalın sistem yazısı (SF "black"); Android'de Roboto Black (900).
    private static func font(_ size: Double) -> CTFont {
        UIFont.systemFont(ofSize: size, weight: .black) as CTFont
    }

    private static func line(_ text: String, font: CTFont) -> CTLine {
        CTLineCreateWithAttributedString(
            NSAttributedString(string: text, attributes: [.font: font])
        )
    }

    private static func width(of text: String, font: CTFont) -> Double {
        Double(CTLineGetTypographicBounds(line(text, font: font), nil, nil, nil))
    }

    /// `text`'in harflerinin birleştirilmiş çizgisi, sol kenarı `x`'te, taban çizgisi `baseline`'da.
    private static func outline(_ text: String, font: CTFont, x: Double, baseline: Double) -> CGPath {
        let path = CGMutablePath()
        let runs = CTLineGetGlyphRuns(line(text, font: font)) as? [CTRun] ?? []
        for run in runs {
            let attributes = CTRunGetAttributes(run) as NSDictionary
            // Eksik bir harf için sistem başka bir yazıya düşebiliyor; çizgi o yazıdan.
            let runFont: CTFont = attributes[kCTFontAttributeName as String].map { $0 as! CTFont } ?? font
            let count = CTRunGetGlyphCount(run)
            var glyphs = [CGGlyph](repeating: 0, count: count)
            var positions = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(location: 0, length: count), &glyphs)
            CTRunGetPositions(run, CFRange(location: 0, length: count), &positions)
            for i in 0..<count {
                // Harf çizgileri y yukarı; kare y aşağı. Çevirip taban çizgisine koyuyor.
                var place = CGAffineTransform(
                    a: 1, b: 0, c: 0, d: -1,
                    tx: x + positions[i].x, ty: baseline - positions[i].y
                )
                if let glyph = CTFontCreatePathForGlyph(runFont, glyphs[i], &place) {
                    path.addPath(glyph)
                }
            }
        }
        return path.normalized(using: .winding)
    }

    private static func color(_ argb: UInt32, alpha: Double = 1) -> CGColor {
        CGColor(
            srgbRed: Double((argb >> 16) & 0xFF) / 255,
            green: Double((argb >> 8) & 0xFF) / 255,
            blue: Double(argb & 0xFF) / 255,
            alpha: Double((argb >> 24) & 0xFF) / 255 * alpha
        )
    }

    /// Flaş'ın parlamasının en beyaz anı; tam beyaz yazıyı bir an tümden siliyordu.
    private static let flashPeak = 0.85

    /// Fosforlu kutuların köşesi, yazı boyuna oranla: kalemle çizilmiş gibi hafif yuvarlak.
    private static let highlightRadius = 0.1
}
