import CoreImage
import UIKit

/// Başlığı dışa aktarılan videoya basar.
///
/// Görüntü karenin tamamı değil, başlığın efektleriyle birlikte değebileceği alan
/// (``TitleRenderer/Laid/reach``). Efekt sürerken her kare kendi görüntüsünü çiziyor; efekt bitince
/// başlık durağan ve aynı görüntü solmaya kadar yeniden kullanılıyor.
///
/// `stage` başlığın yerleşeceği kare (``titleStage(videoWidth:videoHeight:watermark:vertical:)``):
/// videonun kendi karesi ya da 9:16 çerçeve; ikincisinde başlık çerçeveden sonra basılıyor
/// (``inFrame``). Video bileşimi ``apply(to:at:)``'i aynı anda birkaç iş parçacığından çağırıyor;
/// önbellek kilitli. Android ikizi `TitleOverlay.kt`.
final class TitleOverlay: @unchecked Sendable {

    private let title: VideoTitle
    private let stage: TitleStage

    /// Başlık 9:16 çerçeveye, videonun üstündeki banda basılıyor: bileşim onu çerçeveden SONRA uyguluyor.
    var inFrame: Bool { stage.inFrame }

    private let lock = NSLock()
    private var laid: (size: CGSize, laid: TitleRenderer.Laid)?
    private var still: (size: CGSize, image: CIImage)?

    init(title: VideoTitle, stage: TitleStage) {
        self.title = title
        self.stage = stage
    }

    func apply(to image: CIImage, at timeUS: Int64) -> CIImage {
        guard TitleMotion.visible(timeUS) else { return image }
        let frame = image.extent
        guard frame.width > 0, frame.height > 0 else { return image }
        let laid = layout(for: frame.size)

        // Alan karenin içine kırpılıyor: taşan kısım zaten görünmezdi.
        let reach = laid.reach.rect.intersection(CGRect(origin: .zero, size: frame.size)).integral
        guard !reach.isEmpty else { return image }

        let isStill = laid.still(timeUS)
        var drawn = isStill ? cachedStill(for: frame.size) : nil
        if drawn == nil {
            let rendered = render(laid, at: timeUS, region: reach)
            if isStill { keepStill(rendered, for: frame.size) }
            drawn = rendered
        }
        guard let drawn else { return image }
        // Core Image y'yi yukarı sayıyor; alanın alt kenarı karenin altından ölçülüyor.
        return drawn
            .transformed(by: CGAffineTransform(
                translationX: frame.minX + reach.minX,
                y: frame.minY + frame.height - reach.maxY
            ))
            .composited(over: image)
    }

    private func layout(for size: CGSize) -> TitleRenderer.Laid {
        lock.lock()
        defer { lock.unlock() }
        if let laid, laid.size == size { return laid.laid }
        let width = Double(size.width)
        let height = Double(size.height)
        // Kare beklenen boyda değilse (olmamalı) yine de o karede, filigranın oranıyla.
        let canvas = stage.canvas.width == width && stage.canvas.height == height
            ? stage.canvas
            : TitleCanvas(width: width, height: height, watermarkBottom: stage.canvas.watermarkBottom)
        let made = TitleRenderer.layout(title, canvas: canvas)
        laid = (size, made)
        still = nil
        return made
    }

    private func cachedStill(for size: CGSize) -> CIImage? {
        lock.lock()
        defer { lock.unlock() }
        return still?.size == size ? still?.image : nil
    }

    private func keepStill(_ image: CIImage, for size: CGSize) {
        lock.lock()
        defer { lock.unlock() }
        still = (size, image)
    }

    private func render(_ laid: TitleRenderer.Laid, at timeUS: Int64, region: CGRect) -> CIImage {
        let format = UIGraphicsImageRendererFormat.preferred()
        format.opaque = false
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: region.size, format: format).image { context in
            context.cgContext.translateBy(x: -region.minX, y: -region.minY)
            TitleRenderer.draw(in: context.cgContext, laid, timeUs: timeUS)
        }
        return CIImage(cgImage: image.cgImage!)
    }
}

/// Başlığın nereye basılacağı: videonun kendi karesi ya da 9:16 çerçeve (`plan` nil değilse).
/// Dışa aktarma, oynatıcının üstündeki çizim ve başlık sayfasının önizlemesi aynı kararı buradan alıyor.
struct TitleStage: Equatable, Sendable {
    let canvas: TitleCanvas
    let plan: VerticalFrame.Plan?

    /// Başlık 9:16 çerçeveye, videonun üstündeki banda basılıyor.
    var inFrame: Bool { plan != nil }
}

/// `videoWidth`×`videoHeight` (dik duruşuyla) bir videonun başlığı nerede: 9:16 dışa aktarma açıksa
/// (`vertical`) ve videonun üstünde/altında bant kalıyorsa çerçevede, değilse videonun kendi karesinde.
/// `watermark` "üstte sabit" ise başlık onun altına iniyor. Android ikizi `titleStage` (TitleOverlay.kt).
func titleStage(videoWidth: Double, videoHeight: Double, watermark: Watermark?, vertical: VerticalFill?) -> TitleStage {
    let watermarkBottom = WatermarkOverlay.bottomEdge(watermark, frameWidth: videoWidth, frameHeight: videoHeight)
    let plan = vertical.flatMap { _ in
        VerticalFrame.plan(width: Int(videoWidth.rounded()), height: Int(videoHeight.rounded()))
    }
    if let plan, TitleLayout.usesFrame(plan) {
        return TitleStage(canvas: TitleLayout.canvasInFrame(plan, watermarkBottomOnVideo: watermarkBottom), plan: plan)
    }
    return TitleStage(
        canvas: TitleCanvas(width: videoWidth, height: videoHeight, watermarkBottom: watermarkBottom),
        plan: nil
    )
}
