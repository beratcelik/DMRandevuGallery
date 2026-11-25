import CryptoKit
import Foundation
import Security

/// PKCE (RFC 7636): Instagram girişinin doğrulayıcısı ve ondan türeyen challenge.
///
/// Sunucu (`utils/mobileAuth.js`) challenge'ı girişin başında alıyor, tarayıcıdan dönen kodu ancak
/// doğrulayıcıyla birlikte bozduruyor. Kodu yakalayan başka bir uygulamanın doğrulayıcısı yok.
/// Android ikizi: `Pkce.kt`.
enum Pkce {

    /// 32 rastgele bayt, base64url: 43 karakter, sunucunun `^[A-Za-z0-9._~-]{43,128}$` kuralına uyuyor.
    static func newVerifier() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        precondition(status == errSecSuccess, "no secure random bytes")
        return base64URL(Data(bytes))
    }

    /// S256: doğrulayıcının SHA-256'sı, base64url, dolgusuz.
    static func challenge(_ verifier: String) -> String {
        base64URL(Data(SHA256.hash(data: Data(verifier.utf8))))
    }

    private static func base64URL(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
