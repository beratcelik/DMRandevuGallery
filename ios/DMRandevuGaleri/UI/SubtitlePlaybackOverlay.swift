import AVFoundation
import SwiftUI

/// Oynatılan videonun altyazısı, videonun üstünde; ve alınamadığında küçük bir "yeniden dene" yazısı.
///
/// NEDEN "HAZIRLANIYOR" YOK: konuşma her videoda 5. saniyede kendiliğinden isteniyor ve altyazı
/// gelince sessizce beliriyor. Her videonun ilk saniyelerinde bir bekleme yazısı göstermek arkadaki
/// bir işi operatörün önüne koyuyordu; sahibi bunu istemedi. Yalnızca gerçekten alınamadığında,
/// yeniden denemek için dokunulacak bir şey çıkıyor.
///
/// DIŞA AKTARILANLA AYNI: altyazı ``SubtitleRenderer`` ile videonun kendi piksel boyunda çiziliyor ve
/// ``SubtitleLayout``'un dediği yere, videonun ekrandaki dikdörtgeni içinde konuyor. Yani oynatırken
/// görülen, indirilende görülecek olan.
///
/// NEDEN OYNATICININ BİLEŞİMİ DEĞİL (filigran gibi): bir öğenin bileşimini değiştirmek AVFoundation'a
/// görüntü hattını yeniden kurduruyor, operatör bunu videonun durup yeniden başlaması olarak görüyor
/// (bkz. ``WatermarkSwitch``). Altyazı video oynarken sunucudan geliyor; üstüne çizmek, gelir gelmez
/// takılmadan görünmesini sağlıyor. Android ikizi `SubtitlePlayback.kt`.
struct SubtitlePlaybackOverlay: View {

    let player: AVPlayer?
    let cues: [SubtitleCue]?
    let style: SubtitleStyle
    let failed: Bool
    let onRetry: () -> Void

    var body: some View {
        ZStack(alignment: .top) {
            if let cues, !cues.isEmpty, let player {
                // NEDEN TARİH OKUNUYOR: içerik `{ _ in … }` iken zamana bağlı görünmüyordu ve SwiftUI
                // tuvali bir daha çizmiyordu — ilk çizilen altyazı video boyunca ekranda kaldı
                // (simülatörde kayıtla görüldü: video döngüde, altyazı hep ilk cümle). Tarihi
                // tuvalin içinde okumak her karede yeniden çizdiriyor.
                TimelineView(.animation) { timeline in
                    let frame = timeline.date
                    Canvas { canvas, size in
                        _ = frame
                        draw(in: &canvas, size: size, cues: cues, player: player)
                    }
                }
                .allowsHitTesting(false)
            }
            if failed {
                Text(Strings.subtitlesFailed)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 12))
                    .padding(.top, Self.statusTop)
                    .onTapGesture { onRetry() }
                    .accessibilityIdentifier("subtitleStatus")
            }
        }
    }

    private func draw(in canvas: inout GraphicsContext, size: CGSize, cues: [SubtitleCue], player: AVPlayer) {
        guard let item = player.currentItem else { return }
        // Ekranda dik durduğu hâliyle videonun boyu (dönüş uygulanmış).
        let video = item.presentationSize
        guard video.width > 0, video.height > 0 else { return }
        let timeUs = Int64(player.currentTime().seconds * 1_000_000)
        guard let index = SubtitleCues.at(cues, timeUs: timeUs) else { return }
        let word = style == .words ? cues[index].activeWord(at: timeUs) : -1

        let image = Self.cache.image(cue: cues[index], index: index, word: word, style: style, video: video)

        // Videonun ekrandaki dikdörtgeni: oynatıcı onu sığdırıyor (resizeAspect), kalanı siyah.
        let scale = min(size.width / video.width, size.height / video.height)
        let rect = CGRect(
            x: (size.width - video.width * scale) / 2,
            y: (size.height - video.height * scale) / 2,
            width: video.width * scale,
            height: video.height * scale
        )
        let drawWidth = CGFloat(image.width) * scale
        let drawHeight = CGFloat(image.height) * scale
        let y = SubtitleLayout.centreY(style, blockHeight: Double(image.height) / Double(video.height))
        let centreY = rect.midY - CGFloat(y) * rect.height / 2
        canvas.draw(
            Image(decorative: image, scale: 1),
            in: CGRect(x: rect.midX - drawWidth / 2, y: centreY - drawHeight / 2, width: drawWidth, height: drawHeight)
        )
    }

    /// Son çizilen altyazı: her karede yeniden çizmek yerine, değişince bir kez.
    private static let cache = RenderCache()

    /// Başlığın ve ihbar çipinin altında.
    private static let statusTop: CGFloat = 116

    @MainActor
    private final class RenderCache {
        private var key: (text: String, word: Int, style: SubtitleStyle, width: Int, height: Int)?
        private var image: CGImage?

        func image(cue: SubtitleCue, index: Int, word: Int, style: SubtitleStyle, video: CGSize) -> CGImage {
            let width = Int(video.width.rounded())
            let height = Int(video.height.rounded())
            if let key, let image, key.text == cue.text, key.word == word, key.style == style,
               key.width == width, key.height == height {
                return image
            }
            let drawn = SubtitleRenderer.render(cue, activeWord: word, style: style, frameWidth: width, frameHeight: height)
            key = (cue.text, word, style, width, height)
            image = drawn
            return drawn
        }
    }
}
