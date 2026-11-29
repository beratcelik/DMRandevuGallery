import Foundation

/// Başlık metninin kuralları: neyin kabul edildiği ve satırlara nasıl bölündüğü.
///
/// Ölçüm platformun işi (iOS'ta UIFont, Android'de Paint); bölme ise burada, ölçümü dışarıdan
/// alarak. İki platform aynı kelimeden alt satıra geçsin diye bölme tek yerde ve iki tarafta da
/// aynı testlerle sınanıyor. Android ikizi `TitleText.kt`.
enum TitleText {

    /// Bir başlıkta en fazla bu kadar karakter; alan bundan fazlasını almıyor.
    static let maxChars = 100

    /// Operatörün kendi kırdığı satırlar dahil, en fazla bu kadar satır; fazlası sığana dek küçülüyor.
    static let maxLines = 4

    /// Operatörün yazdığını basılacak metne çevirir: satır başı/sonu boşlukları ve birden çok boşluk
    /// gidiyor, boş satırlar düşüyor. Operatörün bilerek kırdığı satırlar KALIYOR: örnekteki gibi
    /// "Sonunda Kaynakçılar / Öğrenci çocukları da / İsyan ettirdi!" kırılışı başlığın parçası.
    ///
    /// Büyük/küçük harfe DOKUNMUYOR: Türkçe "i"yi büyütmek yerel ayara bağlı ve yazanın seçimi.
    static func normalize(_ raw: String) -> String {
        let joined = lines(raw)
            .map { line in line.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        var capped = String(joined.prefix(maxChars))
        while let last = capped.last, last.isWhitespace { capped.removeLast() }
        return capped
    }

    /// ``fit(_:maxWidth:measure:)``'in sonucu: satırlar ve yazı boyunun taban boyuna oranı.
    struct Fit: Equatable {
        var lines: [String]
        var scale: Double
    }

    /// `text`'i `maxWidth` genişliğe sığacak satırlara böler; satır sayısı ``maxLines``'ı aşarsa ya da
    /// tek bir kelime bile sığmazsa yazıyı adım adım küçültüp yeniden dener.
    ///
    /// `measure` bir dizgenin TABAN yazı boyundaki genişliği. Yazı küçüldükçe genişlik onunla orantılı
    /// küçülüyor, o yüzden her boy için yeniden ölçmek yerine sınır büyütülüyor.
    ///
    /// En küçük boyda da sığmıyorsa o boyun bölmesi dönüyor: taşan bir kelime karenin kenarında
    /// kesilir, ama başlık hiç basılmamaktan iyidir.
    static func fit(_ text: String, maxWidth: Double, measure: (String) -> Double) -> Fit {
        var last = Fit(lines: [], scale: 1)
        for scale in scales {
            let limit = maxWidth / scale
            let lines = wrap(text, limit: limit, measure: measure)
            last = Fit(lines: lines, scale: scale)
            if lines.count <= maxLines && lines.allSatisfy({ measure($0) <= limit }) { return last }
        }
        return last
    }

    /// Açgözlü bölme: her satıra sığdığı kadar kelime. Operatörün kırdığı her satır ayrı başlıyor.
    /// Tek başına sığmayan bir kelime kendi satırında kalıyor (bölünmüyor).
    static func wrap(_ text: String, limit: Double, measure: (String) -> Double) -> [String] {
        lines(text).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.flatMap { paragraph -> [String] in
            var out: [String] = []
            var current = ""
            for word in paragraph.split(separator: " ").map(String.init) {
                let candidate = current.isEmpty ? word : current + " " + word
                if current.isEmpty || measure(candidate) <= limit {
                    current = candidate
                } else {
                    out.append(current)
                    current = word
                }
            }
            if !current.isEmpty { out.append(current) }
            return out
        }
    }

    /// Patlama biçiminde sırayla beliren birimler: satırlardaki kelimeler, okuma sırasıyla.
    static func words(_ lines: [String]) -> [String] {
        lines.flatMap { $0.split(separator: " ").map(String.init) }
    }

    /// Kotlin'in `lines()`'ı gibi: "\n", "\r\n" ve "\r" satır sonu.
    private static func lines(_ text: String) -> [String] {
        text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map(String.init)
    }

    /// Denenecek yazı boyları, taban boyuna oranla; %60'ın altı Reels'te okunmuyor.
    private static let scales: [Double] = [1, 0.92, 0.84, 0.76, 0.68, 0.6]
}
