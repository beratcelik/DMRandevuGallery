import SwiftUI

/// Seçilen altyazı biçimi, videonun bir karesi üstünde, örnek bir cümleyle.
///
/// Örnek cümle dışa aktarmanın yolundan geçiyor: ``SubtitleCues`` onu altyazılara bölüyor (kelime
/// kelimede yalnızca ilk birkaç kelime görünüyor, ikincisi "söyleniyor"), ``SubtitleRenderer``
/// çiziyor, ``SubtitleLayout`` yerleştiriyor. Android ikizi `SubtitlePreview.kt`.
struct SubtitlePreview: View {

    let style: SubtitleStyle
    let sample: String
    let frame: PreviewFrame?

    var body: some View {
        let words = sample.split(separator: " ").enumerated().map { i, word in
            TimedWord(
                text: String(word),
                startUs: Int64(i) * Self.wordUs,
                endUs: Int64(i) * Self.wordUs + Self.wordUs * 3 / 4
            )
        }
        let cue = SubtitleCues.build(words, style: style).first
        FramePreview(frame: frame) { canvas, size, videoWidth, videoHeight, _ in
            guard let cue else { return }
            let activeWord = style == .words ? min(1, cue.words.count - 1) : -1
            let image = SubtitleRenderer.render(
                cue,
                activeWord: activeWord,
                style: style,
                frameWidth: Int(videoWidth),
                frameHeight: Int(videoHeight)
            )
            let scale = size.width / videoWidth
            let drawWidth = Double(image.width) * scale
            let drawHeight = Double(image.height) * scale
            let y = SubtitleLayout.centreY(style, blockHeight: Double(image.height) / videoHeight)
            let centreY = size.height / 2 * (1 - y)
            canvas.draw(
                Image(decorative: image, scale: 1),
                in: CGRect(
                    x: (size.width - drawWidth) / 2,
                    y: centreY - drawHeight / 2,
                    width: drawWidth,
                    height: drawHeight
                )
            )
        }
        .accessibilityIdentifier("subtitlePreview")
    }

    /// Örnek cümlede kelimeler arası süre.
    private static let wordUs: Int64 = 400_000
}
