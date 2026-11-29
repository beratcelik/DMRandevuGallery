import Foundation

/// Videonun başına konan başlığın biçimi: görünüşü ve belirirken yaptığı efekt birlikte.
///
/// NEDEN BİRKAÇ TANE: sahibinin örneği (Reels'te bir haber sayfası) kırmızı köşeli bir parantezin
/// arkasından kayan beyaz kutulardı (``bracket``). Aynı iş, yani ilk saniyede gözü videonun konusuna
/// çekmek, başka sayfalarda başka kalıplarla yapılıyor; operatör videoya göre seçiyor.
///
/// Ham değer tercihlerde saklanan kimlik; Android ile iOS aynı dizgeyi yazıyor. DEĞİŞTİRİLMEZ: bir
/// kimliği yeniden adlandırmak, onu seçmiş herkesi sessizce varsayılana döndürür. Android ikizi
/// `TitleStyle.kt`.
enum TitleStyle: String, CaseIterable, Sendable {
    /// Solda kırmızı bir bant, her satır kendi beyaz kutusunda; yazı bandın arkasından kayarak çıkıyor.
    case bracket = "koseli"
    /// Sarı kutular, siyah yazı; her satır soldan sağa fosforlu kalemle çizilir gibi açılıyor.
    case highlight = "fosforlu"
    /// Kutusuz, siyah konturlu iri beyaz yazı; kelimeler sırayla büyüyüp yerine oturuyor.
    case pop = "patlama"
    /// Ortalı kırmızı kutular, beyaz yazı; blok büyükten çarparak geliyor, bir an parlayıp titriyor.
    case flash = "flas"

    static let `default` = TitleStyle.bracket

    /// Tanınmayan ya da hiç yazılmamış bir değer, sahibinin örneğine düşer.
    static func from(id: String?) -> TitleStyle {
        id.flatMap(TitleStyle.init(rawValue:)) ?? .default
    }
}

/// Başlığın elle verilmiş yeri: bloğun sol üst köşesi, karenin eni ve boyuna oranla (0...1).
/// Başlık sayfasındaki önizlemede sürüklenerek veriliyor.
struct TitlePosition: Equatable, Hashable, Sendable {
    var x: Double
    var y: Double
}

/// Bir videoya basılacak başlık: operatörün yazdığı (``TitleText/normalize(_:)`` edilmiş) metin, biçimi
/// ve elle verilmişse yeri; nil ise yerini kendisi buluyor (``TitleLayout/autoTop(base:blockHeight:videoTop:)``).
struct VideoTitle: Equatable, Hashable, Sendable {
    var text: String
    var style: TitleStyle
    var position: TitlePosition? = nil
}
