import Foundation

/// Bir videonun konuşmasının ne zaman yazıya döküleceği: oynatmanın 5. saniyesinde, bir kez. O anda
/// konuşma ElevenLabs'e gidiyor ve gelir gelmez caption da arkada yazılıyor (``Captions``); operatör
/// altyazıyı ya da caption sayfasını açtığında metin hazır, ikisi de anında oluşuyormuş gibi.
///
/// NEDEN 5 SANİYE: operatör videonun paylaşılıp paylaşılmayacağına ilk üç saniyede karar veriyor;
/// iki saniye de harekete geçme payı. O ana kadar ekranda kalan video büyük olasılıkla işlenecek.
/// Video ekrana gelir gelmez istemek, iki saniyede geçilen her video için de konuşmaya ve modele
/// para ödemek olurdu.
///
/// NEDEN İZLENEN SÜRE, KONUM DEĞİL: kısa bir video döngüyle başa sarıyor, operatör ileri de
/// sarabiliyor; "5 saniyedir bu videodayım" ancak geçen süreyle ölçülüyor. Durdurulmuş video
/// sayılmıyor.
///
/// Operatör beklemeden bir şey isterse (altyazıyı o videoda açarsa, caption sayfasını, indirmeyi ya
/// da paylaşmayı başlatırsa) konuşma hemen isteniyor; bu kural yalnızca kendiliğinden olanı
/// zamanlıyor. Android ikizi `SpeechPrefetch.kt`.
enum SpeechPrefetch {

    /// Videonun konuşmasının kendiliğinden istendiği an, izlenen süre olarak.
    static let afterMS: Int64 = 5_000

    /// Caption isteğine eklenen konuşmanın en uzun hâli; sunucu da aynı sınırda kesiyor.
    static let maxTranscriptChars = 3_000

    /// `watchedMS`: bu videoda oynatılarak geçen süre. `asked`: bu video için istek gönderildi mi.
    static func due(watchedMS: Int64, asked: Bool) -> Bool {
        !asked && watchedMS >= afterMS
    }

    /// Caption isteğine eklenecek konuşma: kelimeler sırayla, aralarında boşlukla (Scribe noktalamayı
    /// kelimeye yapıştırıyor). Konuşma yoksa nil — sunucuya boş bir bölüm gitmesin.
    static func transcriptText(_ words: [TimedWord], maxChars: Int = maxTranscriptChars) -> String? {
        let joined = words.map(\.text).joined(separator: " ")
        let collapsed = joined.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let cut = String(collapsed.prefix(maxChars)).trimmingCharacters(in: .whitespaces)
        return cut.isEmpty ? nil : cut
    }
}
