import Foundation

/// API ile paylaşımın (sunucudaki sıra ve onun zamanlayıcısı) açık olduğu Instagram hesapları.
/// Android ikizi: `data/PublishAccount.kt`.
///
/// NEDEN ŞİMDİLİK YALNIZCA trafik_cezasi: Instagram'a API ile Reels yayınlamak Meta'nın
/// `instagram_business_content_publish` iznini istiyor. Uygulama bu izni henüz Meta'nın
/// incelemesinden (App Review, "Advanced Access") geçirmedi; incelemesiz izin yalnızca Meta
/// uygulamasında rolü olan hesaplarda çalışıyor, o da sahibin kendi hesabı. Öteki hesaplar izin
/// alındıktan sonra buraya ve sunucunun izin listesine eklenecek.
///
/// NEDEN SUNUCU DA AYRICA BAKIYOR: bu liste yalnızca düğmeyi ve ayar bölümünü gizliyor; videoyu
/// sıraya alan ve yayınlayan sunucu kendi listesine bakmadan hiçbir şey yapmıyor.
///
/// NEDEN ``IhbarAccount`` KULLANILMIYOR: bugün ikisi aynı hesabı gösteriyor ama sebepleri farklı.
/// İhbar hattı tek bir hesaba bağlı ve öyle kalacak; bu liste Meta izni geldikçe büyüyecek.
enum PublishAccount {

    /// Kullanıcı adları, @ olmadan.
    static let handles: [String] = ["trafik_cezasi"]

    /// Aynı hesapların sayısal Instagram kimlikleri.
    static let igIds: Set<String> = ["17841468848724091"]

    /// Gezilen hesapta API paylaşımı açık mı?
    ///
    /// NEDEN ``caseInsensitiveCompare(_:)``: küçültme Türkçe yerelinde "I"yı noktasız "ı"ya
    /// düşürüyor; "TRAFIK_CEZASI" yazan sahip düğmeyi sessizce kaybederdi (bkz. ``IhbarAccount``).
    static func matches(_ account: String?) -> Bool {
        guard var trimmed = account?.trimmingCharacters(in: .whitespacesAndNewlines) else { return false }
        if trimmed.hasPrefix("@") { trimmed.removeFirst() }
        trimmed = trimmed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        if igIds.contains(trimmed) { return true }
        return handles.contains { trimmed.caseInsensitiveCompare($0) == .orderedSame }
    }
}
