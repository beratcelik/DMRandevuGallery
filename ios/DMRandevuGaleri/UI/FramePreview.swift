import AVFoundation
import SwiftUI

/// Ekrandaki videonun bir karesi, filtresiz; Ayarlar'daki önizlemelerin (filigran, altyazı) zemini.
///
/// `videoWidth` videonun dik duruştaki gerçek genişliği. Etiketin ve yazının boyu ona göre
/// hesaplanıyor, kare ise önizleme için küçültülmüş geliyor.
///
/// Android ikizi `FramePreview.kt`.
struct PreviewFrame {
    let image: CGImage
    let videoWidth: Double

    /// Yatay bir kare tam genişlikte, dikey olan dar gösteriliyor.
    var isLandscape: Bool { image.width > image.height }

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

/// `frame`'i (ya da gelmediyse düz bir zemini) videonun en boy oranında çizer, `draw` ile üstüne
/// ekler. `draw`'a videonun piksel boyu ve o anki zaman veriliyor: üstüne çizilen, dışa aktarmanın o
/// boydaki karede çizeceğinin küçültülmüş hâli olsun diye. `animated` iken her karede yeniden çiziliyor.
struct FramePreview: View {

    let frame: PreviewFrame?
    var animated = false
    let draw: (inout GraphicsContext, CGSize, _ videoWidth: Double, _ videoHeight: Double, Date) -> Void

    private var aspect: Double {
        guard let frame else { return 9.0 / 16.0 }
        return Double(frame.image.width) / Double(frame.image.height)
    }

    var body: some View {
        TimelineView(.animation(paused: !animated)) { context in
            Canvas { canvas, size in
                if let frame {
                    canvas.draw(Image(decorative: frame.image, scale: 1), in: CGRect(origin: .zero, size: size))
                }
                let videoWidth = frame?.videoWidth ?? PreviewFrame.nominalVideoWidth
                draw(&canvas, size, videoWidth, videoWidth / aspect, context.date)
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
    }
}
