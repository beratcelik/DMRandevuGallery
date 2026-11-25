import Foundation

/// Instagram ile giriş yapmış hesabın sunucudaki hâli (`GET /api/gallery/v1/me`, sunucu:
/// routes/galleryAppRoutes.js). Android ikizi: `AccountModels.kt`.
struct Me: Decodable, Equatable {
    var account: MeAccount
    var channels = Channels()
    var subscription = Subscription()

    init(account: MeAccount, channels: Channels = Channels(), subscription: Subscription = Subscription()) {
        self.account = account
        self.channels = channels
        self.subscription = subscription
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        account = try c.decode(MeAccount.self, forKey: .account)
        channels = try c.decodeIfPresent(Channels.self, forKey: .channels) ?? Channels()
        subscription = try c.decodeIfPresent(Subscription.self, forKey: .subscription) ?? Subscription()
    }

    private enum CodingKeys: String, CodingKey { case account, channels, subscription }
}

struct MeAccount: Decodable, Equatable {
    var accountId: String
    var igId: String?
    var igUsername: String?
    /// Bizim kurduğumuz hesap (trafik_cezasi gibi): abonelik istemiyor.
    var managed = false
    /// Mağaza incelemesinin demo hesabı.
    var demo = false

    init(accountId: String, igId: String? = nil, igUsername: String? = nil, managed: Bool = false, demo: Bool = false) {
        self.accountId = accountId
        self.igId = igId
        self.igUsername = igUsername
        self.managed = managed
        self.demo = demo
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        accountId = try c.decode(String.self, forKey: .accountId)
        igId = try c.decodeIfPresent(String.self, forKey: .igId)
        igUsername = try c.decodeIfPresent(String.self, forKey: .igUsername)
        managed = try c.decodeIfPresent(Bool.self, forKey: .managed) ?? false
        demo = try c.decodeIfPresent(Bool.self, forKey: .demo) ?? false
    }

    private enum CodingKeys: String, CodingKey { case accountId, igId, igUsername, managed, demo }
}

/// Her kanal: "connected", "expired" ya da "none".
struct Channels: Decodable, Equatable {
    var ig = "none"
    var wa = "none"
    var fb = "none"

    init(ig: String = "none", wa: String = "none", fb: String = "none") {
        self.ig = ig
        self.wa = wa
        self.fb = fb
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        ig = try c.decodeIfPresent(String.self, forKey: .ig) ?? "none"
        wa = try c.decodeIfPresent(String.self, forKey: .wa) ?? "none"
        fb = try c.decodeIfPresent(String.self, forKey: .fb) ?? "none"
    }

    private enum CodingKeys: String, CodingKey { case ig, wa, fb }
}

/// Aylık abonelik. Instagram hesabına bağlı ve sunucuda doğrulanıyor: Android'de alınan abonelik
/// burada da geçerli.
struct Subscription: Decodable, Equatable {
    var entitled = false
    /// "active", "grace", "canceled", "expired", "managed", "demo", "none" …
    var status = "none"
    var platform: String?
    var productId: String?
    var expiresAt: String?
    var autoRenew: Bool?
    var trial = false
    /// Satın almaya iliştirilen hesap etiketi (StoreKit'te appAccountToken). Sunucu, bir satın almanın
    /// başka bir Instagram hesabı için gösterilmesini buna bakarak reddediyor.
    var accountTag: String?

    init(
        entitled: Bool = false,
        status: String = "none",
        platform: String? = nil,
        productId: String? = nil,
        expiresAt: String? = nil,
        autoRenew: Bool? = nil,
        trial: Bool = false,
        accountTag: String? = nil
    ) {
        self.entitled = entitled
        self.status = status
        self.platform = platform
        self.productId = productId
        self.expiresAt = expiresAt
        self.autoRenew = autoRenew
        self.trial = trial
        self.accountTag = accountTag
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        entitled = try c.decodeIfPresent(Bool.self, forKey: .entitled) ?? false
        status = try c.decodeIfPresent(String.self, forKey: .status) ?? "none"
        platform = try c.decodeIfPresent(String.self, forKey: .platform)
        productId = try c.decodeIfPresent(String.self, forKey: .productId)
        expiresAt = try c.decodeIfPresent(String.self, forKey: .expiresAt)
        autoRenew = try c.decodeIfPresent(Bool.self, forKey: .autoRenew)
        trial = try c.decodeIfPresent(Bool.self, forKey: .trial) ?? false
        accountTag = try c.decodeIfPresent(String.self, forKey: .accountTag)
    }

    private enum CodingKeys: String, CodingKey {
        case entitled, status, platform, productId, expiresAt, autoRenew, trial, accountTag
    }
}

struct SignInStart: Decodable { let url: String }
struct SignedIn: Decodable { let token: String; let me: Me }
struct WebSession: Decodable { let url: String }
struct SubscriptionResponse: Decodable { let subscription: Subscription }

/// Galeri yolları 402 dedi: abonelik yok ya da bitti; uygulama ödeme ekranına dönüyor.
struct SubscriptionRequiredError: Error {}

/// Sunucu Instagram girişini şu an açmıyor (503 signin_closed).
struct SignInClosedError: Error {}

/// Demo girişinde kullanıcı adı ya da şifre yanlış.
struct BadLoginError: Error {}

/// Sunucu bir isteği reddetti; `serverMessage` Türkçe, ekranda gösterilebilir.
struct AccountRequestError: Error {
    let status: Int
    let serverMessage: String?
}
