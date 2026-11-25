import CoreGraphics
import UIKit

/// Bir altyazıyı, kareye basılacağı piksel boyunda bir görüntüye çizer.
///
/// Dışa aktarma (``SubtitleOverlay``) ve Ayarlar'daki önizleme aynı çizimi kullanıyor: ayrı bir
/// çizim, dışa aktarılandan sessizce ayrışabilirdi. Görüntü karenin tam genişliğinde değil,
/// ``SubtitleLayout/maxTextWidth(frameWidth:)`` kadar; satırlar ortalı. Android ikizi
/// `SubtitleRenderer.kt`; ölçüler aynı.
enum SubtitleRenderer {

    static func render(
        _ cue: SubtitleCue,
        activeWord: Int,
        style: SubtitleStyle,
        frameWidth: Int,
        frameHeight: Int
    ) -> CGImage {
        let textPx = SubtitleLayout.textPixels(
            style, frameWidth: Double(frameWidth), frameHeight: Double(frameHeight)
        )
        let width = max(SubtitleLayout.maxTextWidth(frameWidth: Double(frameWidth)), 1)
        let text = SubtitleCues.displayText(cue, style: style)

        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineHeightMultiple = lineSpacing
        let font = UIFont.systemFont(ofSize: textPx, weight: style == .words ? .heavy : .semibold)

        let fill = NSMutableAttributedString(string: text, attributes: [
            .font: font,
            .foregroundColor: UIColor.white,
            .paragraphStyle: paragraph
        ])
        if style == .words, let range = wordRange(cue, activeWord: activeWord, in: text) {
            fill.addAttribute(.foregroundColor, value: highlight, range: range)
        }

        // Kontur, yazının arkasında ayrı bir katman: aynı metin, yalnızca çizgisi. Pozitif genişlik
        // yalnızca çizgiyi çiziyor; değer yazı boyunun yüzdesi (Android'de piksel, oranı aynı).
        let stroke: NSAttributedString? = style == .boxed ? nil : NSAttributedString(string: text, attributes: [
            .font: font,
            .strokeColor: UIColor.black,
            .strokeWidth: strokeRatio * 100,
            .paragraphStyle: paragraph
        ])

        let measured = fill.boundingRect(
            with: CGSize(width: width, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        )
        let padX = textPx * (style == .boxed ? boxPadX : strokeRatio)
        let padY = textPx * (style == .boxed ? boxPadY : strokeRatio)
        let canvas = CGSize(
            width: (width + padX * 2).rounded(.up),
            height: (measured.height + padY * 2).rounded(.up)
        )

        let format = UIGraphicsImageRendererFormat.preferred()
        format.opaque = false
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: canvas, format: format).image { _ in
            if style == .boxed {
                // Bütün bloğun arkasında tek kutu, satırların en genişi kadar.
                let widest = text.split(separator: "\n").map { line in
                    NSAttributedString(string: String(line), attributes: [.font: font])
                        .boundingRect(
                            with: CGSize(width: width, height: .greatestFiniteMagnitude),
                            options: [.usesLineFragmentOrigin, .usesFontLeading],
                            context: nil
                        ).width
                }.max() ?? 0
                let boxWidth = min(widest, width) + padX * 2
                box.setFill()
                UIBezierPath(
                    roundedRect: CGRect(x: (canvas.width - boxWidth) / 2, y: 0, width: boxWidth, height: canvas.height),
                    cornerRadius: textPx * boxRadius
                ).fill()
            }
            let rect = CGRect(x: padX, y: padY, width: width, height: measured.height)
            stroke?.draw(with: rect, options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
            fill.draw(with: rect, options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        }
        return image.cgImage!
    }

    /// `activeWord`'ün altyazı metnindeki aralığı (UTF-16, NSAttributedString'in saydığı gibi).
    private static func wordRange(_ cue: SubtitleCue, activeWord: Int, in text: String) -> NSRange? {
        guard cue.words.indices.contains(activeWord) else { return nil }
        let start = cue.words[..<activeWord].reduce(0) { $0 + $1.text.utf16.count + 1 }
        return NSRange(location: start, length: cue.words[activeWord].text.utf16.count)
    }

    /// "Kelime kelime"de söylenen kelimenin rengi; filigranın sarısıyla aynı.
    private static let highlight = UIColor(red: 1, green: 0xD4 / 255.0, blue: 0, alpha: 1)
    private static let box = UIColor(white: 0, alpha: 0xA6 / 255.0)

    // Yazı boyuna oranla.
    private static let strokeRatio = 0.14
    private static let boxPadX = 0.4
    private static let boxPadY = 0.22
    private static let boxRadius = 0.3
    private static let lineSpacing = 1.05
}
