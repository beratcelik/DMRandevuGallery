import Foundation
import Security

/// Instagram ile girişin taşıdığı iki şey: sunucunun verdiği anahtar ve giriş sürerken bekleyen PKCE
/// doğrulayıcısı. Android ikizi: `SessionStore.kt`.
///
/// ANAHTAR ANAHTARLIKTA (Keychain), yalnızca bu cihazda: yedekten başka bir telefona geri
/// yüklenmemeli (`…ThisDeviceOnly`).
///
/// ANAHTAR AYRICA BİR ÇEREZ: sunucu galeri yollarında anahtarı `Authorization: Bearer` başlığından
/// ya da `cheto_gallery` çerezinden okuyor. URLSession'a başlık eklemenin temiz bir yolu yok (Apple
/// `Authorization`'ı oturum ayarında değiştirmeyi önermiyor) ve AVFoundation kendi HTTP'sini yapıyor,
/// yalnızca çerez kabul ediyor (`AVURLAssetHTTPCookiesKey`). Paylaşılan çerez kavanozuna konan çerez
/// ikisine de yetiyor ve alan adına bağlı olduğu için yalnızca sunucuya gidiyor, CDN'lere değil.
final class SessionStore {

    static let cookieName = "cheto_gallery"

    private let defaults: UserDefaults
    private let cookieStorage: HTTPCookieStorage
    private let lock = NSLock()

    init(defaults: UserDefaults = .standard, cookieStorage: HTTPCookieStorage = .shared) {
        self.defaults = defaults
        self.cookieStorage = cookieStorage
    }

    var token: String? {
        lock.lock(); defer { lock.unlock() }
        return Keychain.read(account: Self.tokenAccount)
    }

    /// Anahtarı saklar ve [host] için çerezini kurar.
    func store(token: String, host: String?) {
        lock.lock(); defer { lock.unlock() }
        Keychain.write(token, account: Self.tokenAccount)
        installCookie(token: token, host: host)
    }

    /// Açılışta: saklı anahtarın çerezi (kavanoz temizlenmiş olabilir) yeniden kuruluyor.
    func restoreCookie(host: String?) {
        lock.lock(); defer { lock.unlock() }
        guard let token = Keychain.read(account: Self.tokenAccount) else { return }
        installCookie(token: token, host: host)
    }

    /// Anahtarı siler; `expected` verilmişse yalnızca hâlâ o anahtarsa. İki istek aynı anda 401 alırsa
    /// ikincisi, arada yeniden girilip alınmış YENİ anahtarı silmemeli.
    @discardableResult
    func clearToken(expected: String? = nil) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard let current = Keychain.read(account: Self.tokenAccount) else { return false }
        if let expected, expected != current { return false }
        Keychain.delete(account: Self.tokenAccount)
        for cookie in cookieStorage.cookies ?? [] where cookie.name == Self.cookieName {
            cookieStorage.deleteCookie(cookie)
        }
        return true
    }

    /// AVFoundation'a verilecek çerezler (oynatıcı kendi HTTP'sini yapıyor).
    func cookies(for url: URL) -> [HTTPCookie] {
        cookieStorage.cookies(for: url)?.filter { $0.name == Self.cookieName } ?? []
    }

    /// Bekleyen girişin doğrulayıcısı; yoksa ya da yarım saati geçtiyse nil.
    ///
    /// NEDEN DİSKTE: tarayıcı oturumu açıkken uygulama sistemce kapatılabilir; dönen kod ancak bu
    /// doğrulayıcıyla bozdurulabilir. Yarım saat sonra geçersiz: yarım kalmış bir girişin doğrulayıcısı
    /// günler sonra gelen bir bağlantıyı bozduramamalı.
    var pendingVerifier: String? {
        get {
            let at = defaults.double(forKey: Self.verifierAtKey)
            guard Date().timeIntervalSince1970 - at <= Self.verifierTTL else { return nil }
            return defaults.string(forKey: Self.verifierKey)
        }
        set {
            if let newValue {
                defaults.set(newValue, forKey: Self.verifierKey)
                defaults.set(Date().timeIntervalSince1970, forKey: Self.verifierAtKey)
            } else {
                defaults.removeObject(forKey: Self.verifierKey)
                defaults.removeObject(forKey: Self.verifierAtKey)
            }
        }
    }

    private func installCookie(token: String, host: String?) {
        guard let host, !host.isEmpty else { return }
        var properties: [HTTPCookiePropertyKey: Any] = [
            .name: Self.cookieName,
            .value: token,
            .domain: host,
            .path: "/",
            // Sunucu anahtarı 180 gün tutuyor (mobileAuth.TOKEN_TTL_SECONDS); sonrasında 401 onu siliyor.
            .expires: Date().addingTimeInterval(180 * 24 * 3600)
        ]
        if host != "127.0.0.1" && host != "localhost" && !host.hasPrefix("192.168.") && !host.hasPrefix("10.") {
            properties[.secure] = "TRUE"
        }
        if let cookie = HTTPCookie(properties: properties) {
            cookieStorage.setCookie(cookie)
        }
    }

    private static let tokenAccount = "gallery_token"
    private static let verifierKey = "pending_verifier"
    private static let verifierAtKey = "pending_verifier_at"
    private static let verifierTTL: TimeInterval = 30 * 60
}

/// Anahtarlıkta tek bir genel parola kaydı: yalnızca bu cihazda, ilk kilit açılışından sonra okunabilir
/// (arka planda biten bir indirme de sunucuya gidebilsin).
private enum Keychain {

    private static let service = "ai.cheto.gallery"

    static func read(account: String) -> String? {
        var query = base(account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func write(_ value: String, account: String) {
        let data = Data(value.utf8)
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let status = SecItemUpdate(base(account) as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var query = base(account)
            query.merge(attributes) { _, new in new }
            SecItemAdd(query as CFDictionary, nil)
        }
    }

    static func delete(account: String) {
        SecItemDelete(base(account) as CFDictionary)
    }

    private static func base(_ account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }
}
