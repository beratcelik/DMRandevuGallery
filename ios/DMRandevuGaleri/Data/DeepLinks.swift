import Foundation

/// Uygulamaya tarayıcıdan dönen bağlantılar (sunucu: utils/appReturnPage, mobileAuth.appLink).
///
///     ai.cheto.gallery://auth?code=…          Instagram girişi bitti; kod PKCE doğrulayıcısıyla bozdurulacak
///     ai.cheto.gallery://return?msg=…|err=…    WhatsApp/Messenger bağlama bitti
///
/// Saf, testli. Android ikizi: `DeepLinks.kt`.
enum DeepLinks {

    static let scheme = "ai.cheto.gallery"

    enum Link: Equatable {
        case auth(code: String)
        case `return`(message: String?, error: String?)
    }

    /// Bağlantı tanınmıyorsa nil: başka bir şema, bilinmeyen bir yol ya da kodsuz bir giriş dönüşü.
    static func parse(_ raw: String?) -> Link? {
        guard let raw, !raw.trimmingCharacters(in: .whitespaces).isEmpty,
              let components = URLComponents(string: raw),
              components.scheme?.caseInsensitiveCompare(scheme) == .orderedSame else { return nil }
        var params: [String: String] = [:]
        for item in components.queryItems ?? [] where params[item.name] == nil {
            params[item.name] = item.value
        }
        func nonEmpty(_ key: String) -> String? {
            guard let value = params[key], !value.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
            return value
        }
        switch components.host {
        case "auth": return nonEmpty("code").map { .auth(code: $0) }
        case "return": return .return(message: nonEmpty("msg"), error: nonEmpty("err"))
        default: return nil
        }
    }

    static func parse(_ url: URL) -> Link? { parse(url.absoluteString) }
}
