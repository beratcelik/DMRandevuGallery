import CoreImage
import Foundation

/// Altyazıları dışa aktarılan videoya basar.
///
/// Bir altyazı ancak ekrana geldiğinde (``SubtitleRenderer`` ile) çiziliyor ve ekranda kaldığı
/// sürece aynı görüntü kullanılıyor. Hepsini baştan çizmek, "kelime kelime"de her kelime için ayrı bir
/// tam genişlik görüntü demekti.
///
/// Video bileşimi ``apply(to:at:)``'i aynı anda birkaç iş parçacığından çağırıyor; önbellek kilitli.
final class SubtitleOverlay: @unchecked Sendable {

    private let cues: [SubtitleCue]
    private let style: SubtitleStyle

    private let lock = NSLock()
    private var shownKey: Key?
    private var shown: CIImage?

    private struct Key: Equatable {
        var cue: Int
        var word: Int
        var width: Int
        var height: Int
    }

    init(cues: [SubtitleCue], style: SubtitleStyle) {
        self.cues = cues
        self.style = style
    }

    func apply(to image: CIImage, at timeUS: Int64) -> CIImage {
        guard let index = SubtitleCues.at(cues, timeUs: timeUS) else { return image }
        let frame = image.extent
        guard frame.width > 0, frame.height > 0 else { return image }
        let cue = cues[index]
        // Yalnızca "kelime kelime" söylenen kelimeye göre değişiyor; ötekiler bütün altyazı boyunca aynı.
        let word = style == .words ? cue.activeWord(at: timeUS) : -1
        let label = label(for: Key(cue: index, word: word, width: Int(frame.width), height: Int(frame.height)), cue)

        let size = label.extent.size
        let y = SubtitleLayout.centreY(style, blockHeight: Double(size.height / frame.height))
        let centreY = frame.midY + CGFloat(y) * frame.height / 2
        return label
            .transformed(by: CGAffineTransform(
                translationX: frame.midX - size.width / 2,
                y: centreY - size.height / 2
            ))
            .composited(over: image)
    }

    private func label(for key: Key, _ cue: SubtitleCue) -> CIImage {
        lock.lock()
        defer { lock.unlock() }
        if key == shownKey, let shown { return shown }
        let drawn = CIImage(cgImage: SubtitleRenderer.render(
            cue, activeWord: key.word, style: style, frameWidth: key.width, frameHeight: key.height
        ))
        shownKey = key
        shown = drawn
        return drawn
    }
}
