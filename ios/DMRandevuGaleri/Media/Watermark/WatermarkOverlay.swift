import CoreImage
import Foundation
import UIKit

/// Burns the account handle into the video, in the colours and at the place `Watermark.style` asks
/// for. The preview and the export both use this class, so what plays is what gets written.
///
/// Wandering is the default, and the reason the others are options rather than the rule: a corner
/// watermark is one crop away from gone, while one that visits the whole frame over a few minutes
/// leaves no safe crop. A wandering one moves along a ``WanderPath``, drawn at random per instance —
/// or per video in the preview, which keeps one instance and hands each video's composition a path
/// of its own.
///
/// Unchecked rather than plainly `Sendable` only because `CIImage` has no such annotation. The
/// stored properties are `let`s holding an immutable image and values, which matters: the video
/// composition calls ``apply(to:at:along:)`` from several threads at once.
final class WatermarkOverlay: @unchecked Sendable {

    private let label: CIImage
    private let placement: WatermarkPlacement
    private let path: WanderPath

    init(watermark: Watermark, path: WanderPath = WanderPath()) {
        label = CIImage(cgImage: Self.renderLabel(watermark))
        placement = watermark.style.placement
        self.path = path
    }

    /// `image` with the label over it at `timeUS`, along `path` when one is given and this
    /// overlay's own otherwise. Only a wandering label uses the path.
    func apply(to image: CIImage, at timeUS: Int64, along path: WanderPath? = nil) -> CIImage {
        let frame = image.extent
        let size = label.extent.size
        guard frame.width > 0, frame.height > 0, size.width > 0, size.height > 0 else {
            return image
        }

        let scale = CGFloat(
            WatermarkLayout.scale(placement, labelPixels: size.width, framePixels: frame.width)
        )
        let width = size.width * scale
        let height = size.height * scale

        let offset = WatermarkLayout.centre(
            placement,
            path: path ?? self.path,
            seconds: Double(timeUS) / 1_000_000,
            labelWidth: Double(width / frame.width),
            labelHeight: Double(height / frame.height)
        )
        let centreX = frame.midX + CGFloat(offset.x) * frame.width / 2
        let centreY = frame.midY + CGFloat(offset.y) * frame.height / 2

        let placed = label
            .transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            .transformed(
                by: CGAffineTransform(
                    translationX: centreX - width / 2,
                    y: centreY - height / 2
                )
            )
        return placed.composited(over: image)
    }

    /// `watermark` "üstte sabit" ise etiketin karedeki alt kenarı (yukarıdan, karenin boyuna oranla),
    /// değilse nil. Başlık bunun altına iniyor; bkz. ``WatermarkLayout/bottomEdge(_:labelWidth:labelHeight:frameWidth:frameHeight:)``.
    static func bottomEdge(_ watermark: Watermark?, frameWidth: Double, frameHeight: Double) -> Double? {
        guard let watermark, watermark.style.placement == .top else { return nil }
        let label = renderLabel(watermark)
        return WatermarkLayout.bottomEdge(
            watermark.style.placement,
            labelWidth: Double(label.width),
            labelHeight: Double(label.height),
            frameWidth: frameWidth,
            frameHeight: frameHeight
        )
    }

    /// The label, drawn once. Rendered large and scaled down per frame rather than redrawn, so a
    /// video's worth of frames costs one text layout.
    ///
    /// Saydamlık bu görüntünün içinde (Android'de kareye basılırken uygulanıyor). Ayarlar'daki
    /// önizleme de bu görüntüyü kullanıyor: ayrı bir çizim, dışa aktarılandan sessizce ayrışabilirdi.
    static func renderLabel(_ watermark: Watermark) -> CGImage {
        let look = watermark.style.look
        let textPixels = CGFloat(WatermarkLayout.textPixels(watermark.style.placement))
        let text = watermark.label

        var attributes: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: textPixels, weight: .semibold),
            .foregroundColor: color(look.text)
        ]
        if look.shadow {
            let shadow = NSShadow()
            shadow.shadowColor = color(shadowColour)
            shadow.shadowOffset = CGSize(width: 0, height: shadowDY * textPixels)
            shadow.shadowBlurRadius = shadowRadius * textPixels
            attributes[.shadow] = shadow
        }

        let measured = (text as NSString).size(withAttributes: attributes)
        let padding = paddingRatio * textPixels
        // Gölge şeridin dışına taşıyor; tuval onu da kapsasın ki kenarda kesilmesin.
        let shadowRoom = look.shadow ? (shadowRadius + shadowDY) * textPixels : 0
        let band = CGSize(width: measured.width + padding * 2, height: measured.height + padding)
        let canvas = CGSize(
            width: (band.width + shadowRoom * 2).rounded(.up),
            height: (band.height + shadowRoom * 2).rounded(.up)
        )

        let format = UIGraphicsImageRendererFormat.preferred()
        format.opaque = false
        format.scale = 1
        let drawn = UIGraphicsImageRenderer(size: canvas, format: format).image { context in
            // Saydamlık şerit ile yazıya AYRI AYRI değil, ikisine birlikte uygulanıyor — Android'in
            // bütün katmana uyguladığı alfa ölçeğinin aynısı. Ayrı ayrı uygulansa koyu şerit yazının
            // altından görünür, sarı etiket yazının olduğu yerde kirli dururdu.
            let cg = context.cgContext
            cg.setAlpha(CGFloat(WatermarkLayout.opacity(watermark.style)))
            cg.beginTransparencyLayer(auxiliaryInfo: nil)
            if let fill = look.band {
                color(fill).setFill()
                UIBezierPath(
                    roundedRect: CGRect(origin: CGPoint(x: shadowRoom, y: shadowRoom), size: band),
                    cornerRadius: band.height * cornerRatio
                ).fill()
            }
            (text as NSString).draw(
                at: CGPoint(x: shadowRoom + padding, y: shadowRoom + padding / 2),
                withAttributes: attributes
            )
            cg.endTransparencyLayer()
        }

        return drawn.cgImage!
    }

    private static func color(_ argb: UInt32) -> UIColor {
        UIColor(
            red: CGFloat((argb >> 16) & 0xFF) / 255,
            green: CGFloat((argb >> 8) & 0xFF) / 255,
            blue: CGFloat(argb & 0xFF) / 255,
            alpha: CGFloat((argb >> 24) & 0xFF) / 255
        )
    }

    /// Şeridin yazı çevresindeki boşluğu, yazı boyuna oranla (96 noktada 22).
    private static let paddingRatio: CGFloat = 22.0 / 96.0
    private static let cornerRatio: CGFloat = 0.18

    // Gölgeli görünümün gölgesi, yazı boyuna oranla. Şerit olmayınca açık zeminde yazıyı okutan
    // tek şey bu.
    private static let shadowRadius: CGFloat = 0.11
    private static let shadowDY: CGFloat = 0.04
    private static let shadowColour: UInt32 = 0xCC00_0000
}
