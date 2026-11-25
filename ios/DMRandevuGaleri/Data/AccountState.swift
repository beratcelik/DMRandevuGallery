import Foundation

/// Uygulamanın hangi ekranı gösterdiği: giriş, ödeme ya da galeri. Tek kaynak ``AccountSession``;
/// uygulamanın gövdesi yalnızca bunu çiziyor.
///
/// Saf, testli. Android ikizi: `AccountState.kt`.
enum AccountState: Equatable {

    /// Saklı bir anahtar var, sunucuya soruluyor.
    case checking

    /// Giriş ekranı. `busy` bir giriş sürerken; `error` son denemenin sonucu.
    case signedOut(busy: Bool = false, error: SignInError? = nil)

    /// Anahtar var ama sunucuya ulaşılamadı.
    ///
    /// NEDEN ÇIKIŞ DEĞİL: ağsız bir açılışta anahtarı atmak, kişiyi bir sonraki açılışta yeniden
    /// Instagram'a gönderirdi. Anahtar ancak sunucu 401 dediğinde siliniyor.
    case unreachable

    /// Girişli ama abonelik yok ya da bitti: ödeme ekranı.
    case paywall(Me)

    /// Galeri açık. `igId` galeri yollarının istediği hesap kimliği.
    case ready(Me, igId: String)

    var me: Me? {
        switch self {
        case .paywall(let me), .ready(let me, _): me
        default: nil
        }
    }
}

enum SignInError: Equatable {
    case network
    /// Sunucu Instagram girişini şu an açmıyor (503 signin_closed).
    case closed
    /// Tarayıcıdan dönen kodun doğrulayıcısı yok ya da kod bozdurulamadı: giriş baştan.
    case expired
    /// Demo girişinde kullanıcı adı ya da şifre yanlış.
    case badLogin
    /// Hesabın Instagram kimliği yok; galeri hangi hesabı açacağını bilemez.
    case noInstagram
    /// Sunucunun kendi Türkçe cümlesi (ör. tarayıcıdan `return?err=` ile gelen).
    case server(String)
}

enum AccountGate {

    /// Sunucunun söylediği hesaptan ekran. Abonelik kararını SUNUCU veriyor (`entitled`): Android'de
    /// alınmış bir abonelik burada da geçerli, yönetilen hesap ve demo her zaman açık.
    static func route(_ me: Me) -> AccountState {
        guard let igId = me.account.igId?.trimmingCharacters(in: .whitespaces), !igId.isEmpty else {
            return .signedOut(error: .noInstagram)
        }
        return me.subscription.entitled ? .ready(me, igId: igId) : .paywall(me)
    }
}

/// Ayarlar'da aboneliğin tek satırlık özeti. Hangi cümlenin yazılacağı burada, cümlenin kendisi
/// `Strings`'te.
enum SubscriptionSummary: Equatable {
    /// Bizim kurduğumuz hesap: abonelik istemiyor.
    case managed
    case demo
    /// Ücretsiz deneme; `renews` ise `endsAt`'te ücretli aboneliğe geçiyor.
    case trial(endsAt: Date?, renews: Bool)
    case renews(at: Date?)
    /// İptal edildi (yenilenmeyecek); `at`'e kadar açık.
    case ends(at: Date?)
    /// Mağaza ödemeyi alamadı, ek süre işliyor.
    case paymentIssue(until: Date?)
    case inactive

    static func of(_ sub: Subscription) -> SubscriptionSummary {
        let expires = sub.expiresAt.flatMap(parseDate)
        if sub.status == "managed" { return .managed }
        if sub.status == "demo" { return .demo }
        if !sub.entitled { return .inactive }
        if sub.status == "grace" { return .paymentIssue(until: expires) }
        // "canceled" ya da otomatik yenilemesi kapatılmış etkin abonelik: ikisi de bitecek.
        if sub.status == "canceled" || sub.autoRenew == false {
            return sub.trial ? .trial(endsAt: expires, renews: false) : .ends(at: expires)
        }
        return sub.trial ? .trial(endsAt: expires, renews: true) : .renews(at: expires)
    }

    /// Sunucu `toISOString()` yolluyor: milisaniyeli ISO 8601.
    private static func parseDate(_ raw: String) -> Date? {
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return withFraction.date(from: raw) ?? ISO8601DateFormatter().date(from: raw)
    }
}
