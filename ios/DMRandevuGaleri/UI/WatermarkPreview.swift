import AVFoundation
import SwiftUI

/// Ekrandaki videonun bir karesi, filtresiz; Ayarlar'daki filigran önizlemesinin zemini.
///
/// `videoWidth` videonun dik duruştaki gerçek genişliği. Etiketin boyu ona göre hesaplanıyor
/// (``WatermarkLayout/scale(_:labelPixels:framePixels:)`` büyütmüyor), kare ise önizleme için
/// küçültülmüş geliyor.
///
/// Android ikizi `WatermarkPreview.kt`.
struct PreviewFrame {
    let image: CGImage
    let videoWidth: Double

    /// `asset`'in `time` anındaki karesi, ya da alınamazsa nil (önizleme o zaman düz bir zeminle
    /// yetiniyor).
    static func grab(from asset: AVAsset, at time: CMTime) async -> PreviewFrame? {
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: previewPixels, height: previewPixels)
        // Bir iki saniye öncesi de aynı işi görüyor; tam kareyi aramak akan bir videoda yavaş.
        generator.requestedTimeToleranceBefore = CMTime(seconds: 2, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = .zero
        guard let image = try? await generator.image(at: time).image else { return nil }

        var width = nominalVideoWidth
        if let track = try? await asset.loadTracks(withMediaType: .video).first,
           let loaded = try? await track.load(.naturalSize, .preferredTransform) {
            let upright = loaded.0.applying(loaded.1)
            if abs(upright.width) > 0 { width = abs(upright.width) }
        }
        return PreviewFrame(image: image, videoWidth: width)
    }

    /// Kare alınamazsa bir Reels karesinin genişliği varsayılıyor.
    static let nominalVideoWidth = 1080.0

    /// Önizleme karesinin uzun kenarı: ekrandaki kutu için fazlasıyla yeter, belleği şişirmez.
    private static let previewPixels = 720.0
}

/// Seçilen filigran, videonun bir karesi üstünde: rengi, boyu ve yeri dışa aktarılandaki gibi.
///
/// Etiket ``WatermarkOverlay/renderLabel(_:)``'ın çizdiği görüntünün kendisi, yeri
/// ``WatermarkLayout``'tan; yani burada yeniden yorumlanan bir şey yok. Gezinen filigran burada da
/// gerçek hızında geziniyor.
struct WatermarkPreview: View {

    let watermark: Watermark
    let frame: PreviewFrame?

    @State private var path = WanderPath()
    @State private var start = Date()

    private var aspect: Double {
        guard let frame else { return 9.0 / 16.0 }
        return Double(frame.image.width) / Double(frame.image.height)
    }

    var body: some View {
        let label = WatermarkOverlay.renderLabel(watermark)
        let placement = watermark.style.placement
        TimelineView(.animation(paused: placement != .wander)) { context in
            Canvas { canvas, size in
                if let frame {
                    canvas.draw(Image(decorative: frame.image, scale: 1), in: CGRect(origin: .zero, size: size))
                }
                let videoWidth = frame?.videoWidth ?? PreviewFrame.nominalVideoWidth
                let videoHeight = videoWidth / aspect
                let labelWidth = Double(label.width)
                let labelHeight = Double(label.height)
                let scale = WatermarkLayout.scale(placement, labelPixels: labelWidth, framePixels: videoWidth)
                let widthShare = labelWidth * scale / videoWidth
                let heightShare = labelHeight * scale / videoHeight
                let offset = WatermarkLayout.centre(
                    placement,
                    path: path,
                    seconds: context.date.timeIntervalSince(start),
                    labelWidth: widthShare,
                    labelHeight: heightShare
                )
                let drawWidth = widthShare * size.width
                let drawHeight = heightShare * size.height
                // Merkezden yarım kare birimi, y yukarı; ekranda y aşağı.
                let centreX = size.width / 2 * (1 + offset.x)
                let centreY = size.height / 2 * (1 - offset.y)
                canvas.draw(
                    Image(decorative: label, scale: 1),
                    in: CGRect(
                        x: centreX - drawWidth / 2,
                        y: centreY - drawHeight / 2,
                        width: drawWidth,
                        height: drawHeight
                    )
                )
            }
        }
        .aspectRatio(aspect, contentMode: .fit)
        .background(
            LinearGradient(
                colors: [Color(red: 0.18, green: 0.23, blue: 0.27), Color(red: 0.79, green: 0.83, blue: 0.85)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .accessibilityIdentifier("watermarkPreview")
    }
}
