import Foundation

/// Filigranın rengi.
///
/// NEDEN BİRKAÇ TANE: koyu şerit üstünde beyaz yazı parlak bir gökyüzünde de, karanlık bir gece
/// çekiminde de okunuyor, ama göze batmıyor — bazı hesaplar ise filigranın bir etiket gibi
/// görünmesini, videonun kimden geldiğinin ilk bakışta anlaşılmasını istiyor. Sarı üstünde siyah
/// da o iş için.
///
/// `rawValue` tercihlerde saklanan değer; Android ile iOS aynı dizgeyi yazıyor. DEĞİŞTİRİLMEZ: bir
/// kimliği yeniden adlandırmak, onu seçmiş herkesi sessizce varsayılana döndürür.
///
/// Android ikizi `WatermarkStyle.kt`; renkler ve saydamlıklar aynı.
enum WatermarkLook: String, CaseIterable, Sendable {
    /// Bugüne kadarki tek görünüm: yarı saydam koyu şerit üstünde beyaz yazı.
    case dark = "koyu"
    /// Sarı etiket, siyah yazı: uzaktan bile fark ediliyor.
    case yellow = "sari"
    /// Beyaz etiket, siyah yazı.
    case light = "beyaz"
    /// Şeritsiz beyaz yazı; altındaki gölge onu açık zeminde de okutuyor.
    case shadow = "golgeli"

    static let `default` = WatermarkLook.dark

    /// Tanınmayan ya da hiç yazılmamış bir değer (eski kurulum) bugünkü görünüme düşer.
    static func from(id: String?) -> WatermarkLook {
        id.flatMap(WatermarkLook.init(rawValue:)) ?? .default
    }

    /// Yazının rengi, ARGB.
    var text: UInt32 {
        switch self {
        case .dark, .shadow: 0xFFFF_FFFF
        case .yellow, .light: 0xFF11_1111
        }
    }

    /// Şeridin rengi, ARGB; nil ise şerit yok.
    var band: UInt32? {
        switch self {
        case .dark: 0x7300_0000
        case .yellow: 0xFFFF_D400
        case .light: 0xFFFF_FFFF
        case .shadow: nil
        }
    }

    var shadow: Bool { self == .shadow }

    /// Bütün etiketin (şerit + yazı birlikte) saydamlığı.
    var opacity: Double {
        switch self {
        case .dark: 0.62
        case .yellow: 0.9
        case .light, .shadow: 0.85
        }
    }
}

/// Filigranın karedeki yeri.
///
/// NEDEN GEZİNEN VARSAYILAN: köşedeki bir filigran tek bir kırpmayla gider. Gezinen, birkaç dakikada
/// bütün kareyi dolaştığı için kırpılacak güvenli bir yer bırakmıyor. Sabit konumlar yine de
/// seçilebiliyor, çünkü bazı hesaplar filigranın yerinde durmasını tercih ediyor.
enum WatermarkPlacement: String, CaseIterable, Sendable {
    /// Kare içinde yavaşça dolaşıyor; bkz. ``WanderPath``.
    case wander = "gezinen"
    /// Üstte ortada sabit, Reels'in başlık çubuğunun hemen altında.
    case top = "ust"
    /// Tam ortada, büyük ve soluk.
    case center = "orta"

    static let `default` = WatermarkPlacement.wander

    static func from(id: String?) -> WatermarkPlacement {
        id.flatMap(WatermarkPlacement.init(rawValue:)) ?? .default
    }
}

struct WatermarkStyle: Equatable, Sendable {
    var look: WatermarkLook = .default
    var placement: WatermarkPlacement = .default

    static let `default` = WatermarkStyle()
}

/// Videoya basılacak filigran: hangi hesabın adı, hangi biçimde.
struct Watermark: Equatable, Sendable {
    var handle: String
    var style: WatermarkStyle = .default

    /// "@" ile başlayan etiket metni; saklanan ad "@" ile de, onsuz da gelebiliyor.
    var label: String {
        "@" + (handle.hasPrefix("@") ? String(handle.dropFirst()) : handle)
    }
}

/// Etiketin karedeki yeri ve boyu: önizleme ile dışa aktarma aynı sayıları buradan alıyor.
///
/// Konumlar karenin merkezinden ölçülüyor, yarım kare biriminde: -1...1, x sağa, y YUKARI (Core
/// Image da, media3'ün çapa koordinatları da y'yi yukarı sayıyor).
enum WatermarkLayout {

    /// Etiketin kapladığı kare genişliği payı. Instagram'ın yeniden kodlamasından sonra okunacak kadar.
    static func widthFraction(_ placement: WatermarkPlacement) -> Double {
        placement == .center ? centerWidth : width
    }

    /// Etiketin çizildiği yazı boyu (nokta = piksel; ölçek 1). Büyük çizilip küçültülüyor ki 4K
    /// karede de net kalsın.
    static func textPixels(_ placement: WatermarkPlacement) -> Double {
        placement == .center ? centerTextPixels : textPixels
    }

    /// `labelPixels` genişliğindeki çizimin `framePixels` genişliğindeki karede ne kadar
    /// küçültüleceği. Payına küçültülüyor, hiç büyütülmüyor: büyütmek harfleri bulanıklaştırır — o
    /// yüzden kısa bir ad geniş bir karede payından küçük kalıyor.
    static func scale(_ placement: WatermarkPlacement, labelPixels: Double, framePixels: Double) -> Double {
        min(widthFraction(placement) * framePixels / labelPixels, 1)
    }

    /// Ortadaki büyük etiket, videonun önünü kapatmasın diye soluk.
    static func opacity(_ style: WatermarkStyle) -> Double {
        style.look.opacity * (style.placement == .center ? centerFade : 1)
    }

    /// Etiketin merkezi, `seconds` anında.
    ///
    /// `labelWidth` ve `labelHeight` etiketin kareye oranı (genişlik/kare genişliği,
    /// yükseklik/kare yüksekliği). Yarım kare biriminde etiketin yarı boyu da tam olarak bu oran;
    /// çıkarılınca etiketin tamamı karede kalıyor.
    static func centre(
        _ placement: WatermarkPlacement,
        path: WanderPath,
        seconds: Double,
        labelWidth: Double,
        labelHeight: Double
    ) -> (x: Double, y: Double) {
        switch placement {
        case .wander:
            let reachX = max(1 - labelWidth - margin, 0)
            let reachY = max(1 - labelHeight - margin, 0)
            return (path.x(at: seconds) * reachX, path.y(at: seconds) * reachY)
        case .top:
            // Üst kenarı karenin üstünden topInset kadar aşağıda. Etiket ne kadar uzun olursa
            // olsun karenin altına taşmasın diye alttan sınırlı.
            return (0, max(1 - 2 * topInset - labelHeight, -(1 - labelHeight)))
        case .center:
            return (0, 0)
        }
    }

    /// "Üstte sabit" etiketin alt kenarı, karenin yüksekliğine oranla (yukarıdan); başka yerlerde nil.
    /// Başlık bunun altına iniyor: filigran her şeyin üstüne basılıyor ve başlığın ilk satırını
    /// örterdi (bkz. ``TitleLayout/top(watermarkBottom:)``). `labelWidth` ve `labelHeight` etiket
    /// çiziminin pikselleri.
    static func bottomEdge(
        _ placement: WatermarkPlacement,
        labelWidth: Double,
        labelHeight: Double,
        frameWidth: Double,
        frameHeight: Double
    ) -> Double? {
        guard placement == .top, frameHeight > 0 else { return nil }
        return topInset + labelHeight * scale(placement, labelPixels: labelWidth, framePixels: frameWidth) / frameHeight
    }

    private static let width = 0.34
    private static let centerWidth = 0.62
    private static let textPixels = 96.0
    private static let centerTextPixels = 160.0
    private static let centerFade = 0.5

    /// Etiketi kenardan uzak tutuyor; oynatıcılar ve kırpmalar kenarı yiyor.
    static let margin = 0.04

    /// Üstte sabit etiketin üst kenarı, karenin yüksekliğinin bu payı kadar aşağıda.
    ///
    /// NEDEN: Reels'te karenin üst ~%10'unu başlık ve kamera simgesi kaplıyor; altı ise açıklama,
    /// ses ve beğeni düğmeleriyle dolu. Bu pay etiketi başlığın hemen altına, boş kalan bantta
    /// tutuyor.
    static let topInset = 0.12
}
