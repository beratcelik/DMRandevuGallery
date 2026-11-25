import SwiftUI

/// Seçilen filigran, videonun bir karesi üstünde: rengi, boyu ve yeri dışa aktarılandaki gibi.
///
/// Etiket ``WatermarkOverlay/renderLabel(_:)``'ın çizdiği görüntünün kendisi, yeri
/// ``WatermarkLayout``'tan; yani burada yeniden yorumlanan bir şey yok. Gezinen filigran burada da
/// gerçek hızında geziniyor. Android ikizi `WatermarkPreview.kt`.
struct WatermarkPreview: View {

    let watermark: Watermark
    let frame: PreviewFrame?

    @State private var path = WanderPath()
    @State private var start = Date()

    var body: some View {
        let label = WatermarkOverlay.renderLabel(watermark)
        let placement = watermark.style.placement
        FramePreview(frame: frame, animated: placement == .wander) { canvas, size, videoWidth, videoHeight, now in
            let labelWidth = Double(label.width)
            let labelHeight = Double(label.height)
            let scale = WatermarkLayout.scale(placement, labelPixels: labelWidth, framePixels: videoWidth)
            let widthShare = labelWidth * scale / videoWidth
            let heightShare = labelHeight * scale / videoHeight
            let offset = WatermarkLayout.centre(
                placement,
                path: path,
                seconds: now.timeIntervalSince(start),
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
        .accessibilityIdentifier("watermarkPreview")
    }
}
