import CoreImage
import Foundation

/// 9:16 dışa aktarmada videonun üstünde/altında (ya da yanlarında) kalan boşluğun dolgusu.
///
/// Ham değer tercihlerde saklanan kimlik; Android ile iOS aynı dizgeyi yazıyor. DEĞİŞTİRİLMEZ.
/// Android ikizi `VerticalFrame.kt`.
enum VerticalFill: String, CaseIterable, Sendable {
    case black = "siyah"
    case white = "beyaz"
    /// Videonun kendisi, kareyi dolduracak kadar büyütülmüş, bulanık ve biraz koyulaştırılmış.
    case blur = "bulanik"

    static let `default` = VerticalFill.black

    static func from(id: String?) -> VerticalFill {
        id.flatMap(VerticalFill.init(rawValue:)) ?? .default
    }
}

/// Bir videonun 9:16 kareye nasıl oturacağı: kare ne boyda, video onun neresinde.
///
/// NEDEN: Reels ve Hikaye 9:16; yatay bir dashcam videosu oraya olduğu gibi giderse Instagram onu
/// kendi bildiği gibi kırpıyor ya da küçük gösteriyor. Ayarlar'daki seçenek açıkken video kırpılmadan,
/// ortalanarak 9:16 bir kareye konuyor; boşluk seçilen dolguyla kapanıyor. Zaten 9:16 olan video hiç
/// dokunulmadan geçiyor. Android ikizi `VerticalFrame.kt`; sayılar aynı.
enum VerticalFrame {

    /// Hedef en-boy oranı.
    static let aspect = 9.0 / 16.0

    /// Bu kadar yakın olan zaten 9:16 sayılıyor: 1080×1920 de 720×1280 de, 1080×1918 de.
    static let tolerance = 0.01

    /// Kare bundan geniş olmuyor: Reels 1080×1920'den büyüğünü zaten küçültüyor.
    static let maxWidth = 1080

    /// Çıktı karesi ve videonun onun içindeki yeri (sol üst köşe ve boy, piksel, y aşağı).
    /// Video hiçbir zaman büyütülmüyor; kare büyükse küçültülüyor.
    struct Plan: Equatable, Sendable {
        var width: Int
        var height: Int
        var videoLeft: Int
        var videoTop: Int
        var videoWidth: Int
        var videoHeight: Int
    }

    /// `width`×`height` (dik duruşuyla) zaten 9:16 mı.
    static func isVertical(width: Int, height: Int) -> Bool {
        width > 0 && height > 0 && abs(Double(width) / Double(height) - aspect) <= aspect * tolerance
    }

    /// `width`×`height` bir videonun 9:16 planı, ya da zaten 9:16'ysa (ya da boyu bilinmiyorsa) nil.
    static func plan(width: Int, height: Int) -> Plan? {
        guard width > 0, height > 0, !isVertical(width: width, height: height) else { return nil }
        let ratio = Double(width) / Double(height)
        if ratio > aspect {
            // Kareden geniş (yatay, kare, 4:5): video kare genişliğinde, üstte ve altta boşluk.
            let frameWidth = even(Double(min(width, maxWidth)))
            let frameHeight = even(Double(frameWidth) / aspect)
            let videoHeight = even(Double(frameWidth) / ratio)
            return Plan(
                width: frameWidth, height: frameHeight, videoLeft: 0, videoTop: (frameHeight - videoHeight) / 2,
                videoWidth: frameWidth, videoHeight: videoHeight
            )
        } else {
            // Kareden uzun (telefon ekranı kaydı): video kare boyunda, yanlarda boşluk.
            let frameHeight = even(min(Double(height), Double(maxWidth) / aspect))
            let frameWidth = even(Double(frameHeight) * aspect)
            let videoWidth = even(Double(frameHeight) * ratio)
            return Plan(
                width: frameWidth, height: frameHeight, videoLeft: (frameWidth - videoWidth) / 2, videoTop: 0,
                videoWidth: videoWidth, videoHeight: frameHeight
            )
        }
    }

    /// Kodlayıcılar çift boy istiyor. Kotlin'in `roundToInt`'i gibi yarımları yukarı yuvarlıyor.
    private static func even(_ value: Double) -> Int {
        max(Int((value / 2).rounded(.toNearestOrAwayFromZero)) * 2, 2)
    }

    /// Bulanık dolgunun ölçüleri, karenin genişliğine oranla (Android'de dokuza dokuz örnek, iki
    /// adımlık sigma; burada aynı sigmayla Core Image'ın Gauss bulanıklığı). ``blurDim`` dolgunun
    /// parlaklığı: video önde okunsun diye arkası biraz koyu.
    static let blurStep = 0.009
    static let blurSigma = 2 * blurStep
    static let blurDim = 0.7
}

/// Videoyu ortalayıp 9:16 bir kareye koyar; boşluğu dolgu kapatır. Dışa aktarmada EN SONDA
/// çalışıyor: mozaik, altyazı, başlık ve filigran önce videonun kendi karesine basılıyor, oynatıcıda
/// görüldüğü gibi; çerçeve yalnızca dolgu ekliyor. Android ikizi `VerticalFrameEffect.kt`.
struct VerticalFrameRenderer: Sendable {
    let plan: VerticalFrame.Plan
    let fill: VerticalFill

    var renderSize: CGSize { CGSize(width: plan.width, height: plan.height) }

    func apply(to image: CIImage) -> CIImage {
        let source = image.extent
        guard source.width > 0, source.height > 0 else { return image }
        let target = CGRect(origin: .zero, size: renderSize)
        let fit = Double(plan.videoWidth) / Double(source.width)
        // Core Image y'yi yukarı sayıyor; plan ortalı olduğundan alt kenar üstteki boşluk kadar yukarıda.
        let videoBottom = Double(plan.height - plan.videoTop - plan.videoHeight)
        let picture = image
            .transformed(by: CGAffineTransform(translationX: -source.minX, y: -source.minY))
            .transformed(by: CGAffineTransform(scaleX: fit, y: fit))
            .transformed(by: CGAffineTransform(translationX: Double(plan.videoLeft), y: videoBottom))
        return picture.composited(over: background(image, source: source, target: target))
    }

    private func background(_ image: CIImage, source: CGRect, target: CGRect) -> CIImage {
        switch fill {
        case .black:
            return CIImage(color: CIColor(red: 0, green: 0, blue: 0)).cropped(to: target)
        case .white:
            return CIImage(color: CIColor(red: 1, green: 1, blue: 1)).cropped(to: target)
        case .blur:
            // Kareyi kaplayacak kadar büyütülmüş ve ortalanmış ("cover") kaynak.
            let cover = max(target.width / source.width, target.height / source.height)
            let covered = image
                .transformed(by: CGAffineTransform(translationX: -source.minX, y: -source.minY))
                .transformed(by: CGAffineTransform(scaleX: cover, y: cover))
            let offsetX = (source.width * cover - target.width) / 2
            let offsetY = (source.height * cover - target.height) / 2
            return covered
                .transformed(by: CGAffineTransform(translationX: -offsetX, y: -offsetY))
                .clampedToExtent()
                .applyingGaussianBlur(sigma: VerticalFrame.blurSigma * target.width)
                .applyingFilter("CIColorMatrix", parameters: [
                    "inputRVector": CIVector(x: VerticalFrame.blurDim, y: 0, z: 0, w: 0),
                    "inputGVector": CIVector(x: 0, y: VerticalFrame.blurDim, z: 0, w: 0),
                    "inputBVector": CIVector(x: 0, y: 0, z: VerticalFrame.blurDim, w: 0)
                ])
                .cropped(to: target)
        }
    }
}
