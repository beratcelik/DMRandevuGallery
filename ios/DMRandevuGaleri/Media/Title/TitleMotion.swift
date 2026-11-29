import Foundation

/// Başlığın zamanlaması: ne zaman göründüğü, efektlerin her anda nerede olduğu.
///
/// Zaman videonun kendi zamanı (mikrosaniye). Oynatıcının üstündeki çizim de dışa aktarma da aynı
/// sayıları buradan okuyor; video döngüye girince başlık da baştan beliriyor, Instagram'da da öyle.
///
/// NEDEN DÖRT SANİYE: sahibinin örneğinde başlık ~3 sn sonra kalkıyordu. Başlık videonun "kancası";
/// izleyici ilk saniyelerde ne izlediğini anlayınca yazı görüntünün önünden çekiliyor. Dört saniye,
/// üç satırlık bir başlığı okumaya yetiyor.
///
/// Değerler 0...1 arası ilerlemeler (aksi yazılmadıkça); renk, boy, konum çizenin işi.
/// Android ikizi `TitleMotion.kt`; sayılar aynı.
enum TitleMotion {

    /// Başlık bu anda tamamen kalkmış oluyor.
    static let endUs: Int64 = 4_000_000

    /// Son bu kadarında soluyor.
    static let fadeUs: Int64 = 300_000

    static func visible(_ timeUs: Int64) -> Bool { timeUs >= 0 && timeUs < endUs }

    /// Bütün başlığın saydamlığı: sonda 1'den 0'a.
    static func fade(_ timeUs: Int64) -> Double { clamp(Double(endUs - timeUs) / Double(fadeUs)) }

    // MARK: Köşeli

    /// Kırmızı bandın boyu: ortasından açılıyor.
    static func bar(_ timeUs: Int64) -> Double { easeOutCubic(progress(timeUs, 0, barUs)) }

    /// Kutuların bandın arkasından çıkışı. Örnekteki gibi bütün satırlar birlikte kayıyor ve
    /// yavaşlayarak duruyor.
    static func slide(_ timeUs: Int64) -> Double { easeOutCubic(progress(timeUs, slideDelayUs, slideUs)) }

    // MARK: Fosforlu

    /// `line`. satırın sarı kutusunun açılan payı; satırlar sırayla, biri bitmeden öbürü başlıyor.
    static func wipe(_ timeUs: Int64, line: Int) -> Double {
        easeOutCubic(progress(timeUs, Int64(line) * wipeStaggerUs, wipeUs))
    }

    // MARK: Patlama

    /// Kelimeler arası gecikme. Uzun bir başlıkta kelimeler sıklaşıyor: hepsi ``popSpreadUs`` içinde
    /// başlamış oluyor, yoksa on beş kelimelik bir başlığın sonu iki saniye beklerdi.
    static func popStagger(_ words: Int) -> Int64 {
        words <= 1 ? popStaggerUs : min(popStaggerUs, popSpreadUs / Int64(words - 1))
    }

    /// `word`. kelimenin ham ilerlemesi; ``popScale(_:)`` ve ``popAlpha(_:)`` buna bakıyor.
    static func pop(_ timeUs: Int64, word: Int, of words: Int) -> Double {
        progress(timeUs, Int64(word) * popStagger(words), popUs)
    }

    /// Kelimenin boyu: sıfırdan çıkıp hedefini aşıyor (~%10) ve geri oturuyor.
    static func popScale(_ p: Double) -> Double { p <= 0 ? 0 : easeOutBack(p) }

    /// Kelime büyümenin ilk çeyreğinde görünür oluyor; sıfır boyda bir nokta kalmasın.
    static func popAlpha(_ p: Double) -> Double { clamp(p * 4) }

    // MARK: Flaş

    /// Bloğun boyu: ``slamFrom`` katından 1'e, hızla.
    static func slam(_ timeUs: Int64) -> Double {
        1 + (slamFrom - 1) * (1 - easeOutCubic(progress(timeUs, 0, slamUs)))
    }

    /// Blok çarparken belirginleşiyor.
    static func slamAlpha(_ timeUs: Int64) -> Double { progress(timeUs, 0, slamFadeUs) }

    /// Çarpma anındaki beyaz parlama: oturduğu anda tam, sonra sönüyor.
    static func flash(_ timeUs: Int64) -> Double {
        timeUs < slamUs ? 0 : 1 - progress(timeUs, slamUs, flashUs)
    }

    /// Çarpmanın ardından sönen yatay titreme, YAZI BOYU biriminde (çizen piksele çeviriyor).
    static func shake(_ timeUs: Int64) -> Double {
        let t = timeUs - slamUs
        guard t >= 0, t < shakeUs else { return 0 }
        let decay = 1 - Double(t) / Double(shakeUs)
        return shakeAmplitude * decay * sin(2 * .pi * Double(t) / Double(shakePeriodUs))
    }

    // MARK: Ortak

    /// Efektin bittiği an: bundan sonra solmaya kadar başlık kıpırdamıyor. Dışa aktarma bu aralıkta
    /// aynı görüntüyü yeniden kullanıyor. `units`, Fosforlu'da satır, Patlama'da kelime sayısı.
    static func settledUs(_ style: TitleStyle, units: Int) -> Int64 {
        let n = Int64(max(units, 1))
        switch style {
        case .bracket: return max(barUs, slideDelayUs + slideUs)
        case .highlight: return (n - 1) * wipeStaggerUs + wipeUs
        case .pop: return (n - 1) * popStagger(Int(n)) + popUs
        case .flash: return slamUs + max(flashUs, shakeUs)
        }
    }

    /// Başlık bu anda durağan mı: efekti bitmiş, solmaya başlamamış.
    static func still(_ style: TitleStyle, units: Int, at timeUs: Int64) -> Bool {
        timeUs >= settledUs(style, units: units) && timeUs < endUs - fadeUs
    }

    static func easeOutCubic(_ p: Double) -> Double {
        let q = 1 - clamp(p)
        return 1 - q * q * q
    }

    /// Hedefini bir miktar aşıp geri dönen yavaşlama (CSS'teki "easeOutBack").
    static func easeOutBack(_ p: Double) -> Double {
        let q = clamp(p) - 1
        return 1 + backC3 * q * q * q + backC1 * q * q
    }

    /// `timeUs`'nin `startUs`'den başlayan `durationUs`'lik aralıktaki payı.
    private static func progress(_ timeUs: Int64, _ startUs: Int64, _ durationUs: Int64) -> Double {
        clamp(Double(timeUs - startUs) / Double(durationUs))
    }

    private static func clamp(_ v: Double) -> Double { min(max(v, 0), 1) }

    static let barUs: Int64 = 220_000
    static let slideDelayUs: Int64 = 120_000
    static let slideUs: Int64 = 650_000

    static let wipeStaggerUs: Int64 = 140_000
    static let wipeUs: Int64 = 420_000

    static let popStaggerUs: Int64 = 110_000
    static let popSpreadUs: Int64 = 1_000_000
    static let popUs: Int64 = 360_000

    static let slamFrom = 1.5
    static let slamUs: Int64 = 240_000
    static let slamFadeUs: Int64 = 120_000
    static let flashUs: Int64 = 260_000
    static let shakeUs: Int64 = 420_000
    static let shakePeriodUs: Int64 = 90_000
    static let shakeAmplitude = 0.08

    private static let backC1 = 1.70158
    private static let backC3 = backC1 + 1
}
