import AVFoundation
import SwiftUI

/// Videonun başlığı, oynatılan videonun üstünde, videonun kendi zamanında: video döngüye girince
/// başlık da baştan beliriyor, Instagram'da da öyle olacak.
///
/// DIŞA AKTARILANLA AYNI: ``TitleRenderer`` başlığı videonun piksel boyunda, ``TitleLayout``'un
/// dediği yere çiziyor; burada yalnızca o çizim videonun ekrandaki dikdörtgenine küçültülüyor.
///
/// NEDEN OYNATICININ BİLEŞİMİ DEĞİL (altyazıyla aynı gerekçe, bkz. ``SubtitlePlaybackOverlay``):
/// bileşimi değiştirmek görüntü hattını yeniden kurduruyor ve video durup yeniden başlıyordu; başlık
/// ise video oynarken yazılıyor. Android ikizi `TitlePlayback.kt`.
struct TitlePlaybackOverlay: View {

    let player: AVPlayer?
    let title: VideoTitle
    /// Açıksa ve "üstte sabit" ise başlık onun altına iniyor, dışa aktarmadaki gibi.
    let watermark: Watermark?
    /// 9:16 dışa aktarma açıksa dolgusu: başlık yatay videoda videonun üstündeki banda iniyor.
    let vertical: VerticalFill?

    var body: some View {
        if let player {
            // Tarih tuvalin içinde okunuyor: okunmazsa SwiftUI tuvali bir daha çizmiyor (bkz.
            // SubtitlePlaybackOverlay, aynı hata altyazıyı ilk satırda dondurmuştu).
            TimelineView(.animation) { timeline in
                let frame = timeline.date
                Canvas { canvas, size in
                    _ = frame
                    draw(in: &canvas, size: size, player: player)
                }
            }
            .allowsHitTesting(false)
        }
    }

    private func draw(in canvas: inout GraphicsContext, size: CGSize, player: AVPlayer) {
        guard let item = player.currentItem else { return }
        // Ekranda dik durduğu hâliyle videonun boyu (dönüş uygulanmış).
        let video = item.presentationSize
        guard video.width > 0, video.height > 0 else { return }
        let timeUs = Int64(player.currentTime().seconds * 1_000_000)
        guard TitleMotion.visible(timeUs) else { return }
        let (stage, laid) = Self.cache.laid(title, watermark: watermark, vertical: vertical, video: video)

        // Videonun ekrandaki dikdörtgeni: oynatıcı onu sığdırıyor (resizeAspect), kalanı siyah.
        let fit = min(size.width / video.width, size.height / video.height)
        var left = (size.width - video.width * fit) / 2
        var top = (size.height - video.height * fit) / 2
        var scale = fit
        if let plan = stage.plan {
            // Başlık 9:16 çerçevede: çerçeve ekranda videonun etrafına, dışa aktarmadaki ölçekle
            // oturuyor; başlık videonun üstündeki siyah alana düşüyor, indirilende olduğu gibi.
            scale = video.width * fit / Double(plan.videoWidth)
            left -= Double(plan.videoLeft) * scale
            top -= Double(plan.videoTop) * scale
        }
        canvas.withCGContext { context in
            context.translateBy(x: left, y: top)
            context.scaleBy(x: scale, y: scale)
            TitleRenderer.draw(in: context, laid, timeUs: timeUs)
        }
    }

    /// Son yerleştirilen başlık: her karede yeniden ölçmemek için.
    private static let cache = TitleLaidCache()
}

/// Son yerleştirilen başlık ve neye göre yerleştirildiği; oynatıcı üstü ve önizleme kullanıyor.
@MainActor
final class TitleLaidCache {
    private var key: (title: VideoTitle, watermark: Watermark?, vertical: VerticalFill?, width: Double, height: Double)?
    private var value: (stage: TitleStage, laid: TitleRenderer.Laid)?

    /// Başlığın yeri (videonun karesi ya da 9:16 çerçeve) ve o yerde yerleşmiş hâli.
    func laid(
        _ title: VideoTitle,
        watermark: Watermark?,
        vertical: VerticalFill?,
        video: CGSize
    ) -> (stage: TitleStage, laid: TitleRenderer.Laid) {
        let width = Double(video.width.rounded())
        let height = Double(video.height.rounded())
        if let key, let value, key.title == title, key.watermark == watermark, key.vertical == vertical,
           key.width == width, key.height == height {
            return value
        }
        let stage = titleStage(videoWidth: width, videoHeight: height, watermark: watermark, vertical: vertical)
        let made = (stage, TitleRenderer.layout(title, canvas: stage.canvas))
        key = (title, watermark, vertical, width, height)
        value = made
        return made
    }
}
