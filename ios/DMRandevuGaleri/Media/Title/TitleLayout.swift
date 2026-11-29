import Foundation

/// Karede bir dikdörtgen, piksel; y aşağı doğru (UIKit'in ve Canvas'ın yönü).
struct TitleBox: Equatable {
    var left: Double
    var top: Double
    var right: Double
    var bottom: Double

    var width: Double { right - left }
    var height: Double { bottom - top }
    var centreX: Double { (left + right) / 2 }
    var centreY: Double { (top + bottom) / 2 }
    var rect: CGRect { CGRect(x: left, y: top, width: width, height: height) }

    func union(_ other: TitleBox) -> TitleBox {
        TitleBox(
            left: min(left, other.left), top: min(top, other.top),
            right: max(right, other.right), bottom: max(bottom, other.bottom)
        )
    }
}

/// Başlığın karedeki her şeyi: kutular, bant, satırların taban çizgisi. Çizen yalnızca boyuyor.
///
/// `boxes` satır başına bir kutu (Patlama'da kutu boyanmıyor ama satırın yeri yine o). `textLefts`
/// her satırın yazısının sol kenarı, `baselines` taban çizgisi.
struct TitleGeometry {
    var size: Double
    var boxes: [TitleBox]
    var textLefts: [Double]
    var baselines: [Double]
    /// Köşeli'nin kırmızı bandı; ötekilerde nil.
    var bar: TitleBox?

    /// Bütün başlığın kapladığı yer; efektlerin taşması (``TitleLayout/overflow(_:_:)``) hariç.
    var bounds: TitleBox {
        ([bar].compactMap { $0 } + boxes).reduce(nil) { $0?.union($1) ?? $1 }
            ?? TitleBox(left: 0, top: 0, right: 0, bottom: 0)
    }

    /// Aynı başlık, `dx`/`dy` piksel kaydırılmış.
    func translated(dx: Double, dy: Double) -> TitleGeometry {
        func move(_ b: TitleBox) -> TitleBox {
            TitleBox(left: b.left + dx, top: b.top + dy, right: b.right + dx, bottom: b.bottom + dy)
        }
        return TitleGeometry(
            size: size,
            boxes: boxes.map(move),
            textLefts: textLefts.map { $0 + dx },
            baselines: baselines.map { $0 + dy },
            bar: bar.map(move)
        )
    }
}

/// Başlığın konacağı kare ve yerini etkileyenler.
///
/// `watermarkBottom`: karede "üstte sabit" bir filigran varsa alt kenarı (oran), başlık onun altına
/// iniyor. `videoTop`: başlık 9:16 çerçeveye basılıyorsa videonun çerçevedeki üst kenarı (oran);
/// başlık üstteki banda sığıyorsa oraya, videonun hemen üstüne iniyor (``TitleLayout/autoTop(base:blockHeight:videoTop:)``).
struct TitleCanvas: Equatable, Sendable {
    var width: Double
    var height: Double
    var watermarkBottom: Double? = nil
    var videoTop: Double? = nil
}

/// Başlığın ölçüleri ve yeri: oynatıcının üstündeki çizim, dışa aktarma ve önizleme aynı sayıları
/// buradan alıyor. Ölçüler yazı boyuna oranla; yazı boyu karenin kısa kenarına.
///
/// Örnekten ölçülenler (Köşeli): satır kutusu yazı boyunun ~1,34 katı, kutular arasında boşluk yok,
/// bant yazı boyunun ~1,5 katı genişliğinde ve kutuların üstünden/altından ~0,45 taşıyor; kutular
/// bandın sağ kısmını örttüğü için bant "[" gibi görünüyor. Android ikizi `TitleLayout.kt`.
enum TitleLayout {

    /// Taban yazı boyu (piksel). Kısa kenara göre: yatay bir karede başlık bütün genişliğe yayılmasın.
    static func textPixels(_ style: TitleStyle, frameWidth: Double, frameHeight: Double) -> Double {
        min(frameWidth, frameHeight) * (style == .pop ? popSize : size)
    }

    /// Başlığın üst kenarı, karenin yüksekliğine oranla.
    ///
    /// NEDEN FİLİGRANA BAKIYOR: "üstte sabit" filigran da Reels başlığının hemen altında duruyor ve
    /// her şeyin üstüne basılıyor; başlık oraya konsaydı ilk satırı filigranın altında kalırdı.
    /// `watermarkBottom`, öyle bir filigran varsa onun alt kenarı (yine orana).
    static func top(watermarkBottom: Double?) -> Double {
        max(topInset, (watermarkBottom ?? 0) + watermarkGap)
    }

    /// Başlığın kendi bulduğu üst kenar (oran): `videoTop` verilmişse ve başlık (`blockHeight`, oran)
    /// çerçevenin üst bandına sığıyorsa videonun hemen üstüne, sığmıyorsa `base`'e.
    ///
    /// NEDEN VİDEONUN HEMEN ÜSTÜ: yatay bir video 9:16 çerçevede ortada duruyor ve üstünde boş bir bant
    /// kalıyor. Başlık videonun üstüne değil o banda konuyor (sahibi 9:16'yı açınca başlığın siyah alana
    /// gelmesini istedi); bandın altına, videoya yaslı durması haber sayfalarındaki gibi okunuyor.
    /// Reels başlığının altında kalmak (`base`) yine şart.
    static func autoTop(base: Double, blockHeight: Double, videoTop: Double?) -> Double {
        guard let videoTop else { return base }
        let above = videoTop - videoGap - blockHeight
        return above >= base ? above : base
    }

    /// Elle verilmiş yeri bloğun kareden taşmayacağı yere çeker; sonuç bloğun sol üst köşesi, piksel.
    /// Blok kareden büyükse kenara yaslanıyor.
    static func clampPosition(
        _ position: TitlePosition,
        blockWidth: Double,
        blockHeight: Double,
        frameWidth: Double,
        frameHeight: Double
    ) -> (left: Double, top: Double) {
        let left = min(max(position.x * frameWidth, 0), max(0, frameWidth - blockWidth))
        let top = min(max(position.y * frameHeight, 0), max(0, frameHeight - blockHeight))
        return (left, top)
    }

    /// 9:16 dışa aktarmada başlık çerçeveye mi basılıyor: yalnızca videonun üstünde ve altında bant
    /// kalıyorsa (yatay, kare, 4:5). Videodan uzun bir karede bantlar yanlarda; başlık orada da videonun
    /// kendi karesinde, oynatıcıda göründüğü gibi kalıyor.
    static func usesFrame(_ plan: VerticalFrame.Plan?) -> Bool {
        (plan?.videoTop ?? 0) > 0
    }

    /// Başlığın 9:16 çerçevedeki karesi. `watermarkBottomOnVideo`, videoya basılan "üstte sabit"
    /// filigranın videodaki alt kenarı (oran); çerçeveye çevriliyor.
    static func canvasInFrame(_ plan: VerticalFrame.Plan, watermarkBottomOnVideo: Double?) -> TitleCanvas {
        TitleCanvas(
            width: Double(plan.width),
            height: Double(plan.height),
            watermarkBottom: watermarkBottomOnVideo.map {
                (Double(plan.videoTop) + $0 * Double(plan.videoHeight)) / Double(plan.height)
            },
            videoTop: Double(plan.videoTop) / Double(plan.height)
        )
    }

    /// Bir satırın yazısının en fazla genişliği (piksel), taban boyda.
    static func maxTextWidth(_ style: TitleStyle, frameWidth: Double, size: Double) -> Double {
        switch style {
        case .bracket: return frameWidth * (1 - 2 * margin) - (barStrip + 2 * padX) * size
        case .highlight, .flash: return frameWidth * (1 - 2 * margin) - 2 * padX * size
        case .pop: return frameWidth * (1 - 2 * popMargin) - stroke * size
        }
    }

    /// Satırların yerleşimi. `top` karenin yüksekliğine oranla (``top(watermarkBottom:)``), `size`
    /// sığdırılmış yazı boyu, `lineWidths` her satırın o boydaki genişliği.
    static func geometry(
        _ style: TitleStyle,
        frameWidth: Double,
        frameHeight: Double,
        top: Double,
        size: Double,
        lineWidths: [Double]
    ) -> TitleGeometry {
        let boxHeight = boxHeight(style) * size
        let gap = style == .highlight ? highlightGap * size : 0
        let pad = style == .pop ? 0 : padX * size
        let edge = frameWidth * margin
        let startY = top * frameHeight + (style == .bracket ? barOverhang * size : 0)
        let boxLeft = style == .bracket ? edge + barStrip * size : edge

        let boxes = lineWidths.enumerated().map { i, width -> TitleBox in
            let y = startY + Double(i) * (boxHeight + gap)
            let boxWidth = width + 2 * pad
            let left: Double
            switch style {
            case .bracket, .highlight: left = boxLeft
            case .pop, .flash: left = (frameWidth - boxWidth) / 2
            }
            return TitleBox(left: left, top: y, right: left + boxWidth, bottom: y + boxHeight)
        }
        var bar: TitleBox?
        if style == .bracket, let first = boxes.first, let last = boxes.last {
            bar = TitleBox(
                left: edge,
                top: first.top - barOverhang * size,
                right: edge + barWidth * size,
                bottom: last.bottom + barOverhang * size
            )
        }
        return TitleGeometry(
            size: size,
            boxes: boxes,
            textLefts: boxes.map { $0.left + pad },
            // Büyük harfler kutunun dikey ortasında: Türkçe noktalar (İ, Ö, Ü) üstte, kuyruklar
            // (ğ, ş, ç) altta aynı payı buluyor.
            baselines: boxes.map { $0.centreY + cap * size / 2 },
            bar: bar
        )
    }

    /// Efektlerin kutuların dışına taşabileceği pay: Patlama'da kelimeler hedeflerini aşıyor, Flaş'ta
    /// blok büyükten geliyor ve titriyor. Dışa aktarma bu payı da kapsayan bir alan çiziyor.
    static func overflow(_ style: TitleStyle, _ geometry: TitleGeometry) -> Double {
        switch style {
        case .flash:
            let b = geometry.bounds
            return max(b.width, b.height) * (TitleMotion.slamFrom - 1) / 2 + TitleMotion.shakeAmplitude * geometry.size
        case .pop:
            return geometry.size * 0.4
        case .bracket, .highlight:
            return 0
        }
    }

    /// Satır kutusunun yüksekliği, yazı boyuna oranla.
    static func boxHeight(_ style: TitleStyle) -> Double {
        switch style {
        case .bracket, .flash: return 1.34
        case .highlight: return 1.3
        case .pop: return 1.14
        }
    }

    /// Kırmızı, beyaz, sarı: renkler ARGB, iki platformda aynı.
    static let red: UInt32 = 0xFFE1_0600
    static let white: UInt32 = 0xFFFF_FFFF
    static let yellow: UInt32 = 0xFFFF_D400
    static let ink: UInt32 = 0xFF11_1111
    static let black: UInt32 = 0xFF00_0000

    /// Taban yazı boyu, karenin kısa kenarına oranla (örnekte ~%7).
    static let size = 0.068
    static let popSize = 0.085

    /// Kenar payı, karenin genişliğine oranla.
    static let margin = 0.05
    static let popMargin = 0.07

    /// Başlığın üst kenarı, en az. Reels'te karenin üst ~%10'unu başlık çubuğu ve kamera simgesi
    /// kaplıyor (filigranın "üstte sabit" yeri de bu payla, bkz. ``WatermarkLayout/topInset``).
    static let topInset = 0.12
    static let watermarkGap = 0.015

    /// Bantta duran başlıkla videonun üst kenarı arasındaki boşluk, karenin boyuna oranla.
    static let videoGap = 0.012

    // Yazı boyuna oranla.
    static let padX = 0.2
    static let highlightGap = 0.1
    static let cap = 0.71
    static let barWidth = 1.5
    static let barStrip = 0.6
    static let barOverhang = 0.45
    static let stroke = 0.16
}
