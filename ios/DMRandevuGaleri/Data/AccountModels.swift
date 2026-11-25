import Foundation

/// Instagram ile giriş yapmış hesabın sunucudaki hâli (`GET /api/gallery/v1/me`, sunucu:
/// routes/galleryAppRoutes.js). Android ikizi: `AccountModels.kt`.
struct Me: Decodable, Equatable {
    var account: MeAccount
    var channels = Channels()
    var subscription = Subscription()
    var assistant = Assistant()

    init(
        account: MeAccount,
        channels: Channels = Channels(),
        subscription: Subscription = Subscription(),
        assistant: Assistant = Assistant()
    ) {
        self.account = account
        self.channels = channels
        self.subscription = subscription
        self.assistant = assistant
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        account = try c.decode(MeAccount.self, forKey: .account)
        channels = try c.decodeIfPresent(Channels.self, forKey: .channels) ?? Channels()
        subscription = try c.decodeIfPresent(Subscription.self, forKey: .subscription) ?? Subscription()
        assistant = try c.decodeIfPresent(Assistant.self, forKey: .assistant) ?? Assistant()
    }

    private enum CodingKeys: String, CodingKey { case account, channels, subscription, assistant }
}

/// Cheto asistanı: plan içeriyor mu, açık mı (sunucu: galleryAppRoutes.assistantOf).
struct Assistant: Decodable, Equatable {
    var included = false
    var enabled = false

    init(included: Bool = false, enabled: Bool = false) {
        self.included = included
        self.enabled = enabled
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        included = try c.decodeIfPresent(Bool.self, forKey: .included) ?? false
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? false
    }

    private enum CodingKeys: String, CodingKey { case included, enabled }
}

/// Instagram planının aylık video hakkı (sunucu: utils/galleryQuota).
struct Quota: Decodable, Equatable {
    var limit = 100
    var used = 0
    var reached = false

    init(limit: Int = 100, used: Int = 0, reached: Bool = false) {
        self.limit = limit
        self.used = used
        self.reached = reached
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        limit = try c.decodeIfPresent(Int.self, forKey: .limit) ?? 100
        used = try c.decodeIfPresent(Int.self, forKey: .used) ?? 0
        reached = try c.decodeIfPresent(Bool.self, forKey: .reached) ?? false
    }

    private enum CodingKeys: String, CodingKey { case limit, used, reached }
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
    /// "ig", "channels", "pro" ya da abonelik yoksa nil; bkz. ``PlanTier``.
    var tier: String?
    /// Aboneliğin geldiği yer: "store", "web" (Cheto üyeliği), "managed", "demo".
    var source: String?
    /// Yalnızca Instagram planında.
    var quota: Quota?

    init(
        entitled: Bool = false,
        status: String = "none",
        platform: String? = nil,
        productId: String? = nil,
        expiresAt: String? = nil,
        autoRenew: Bool? = nil,
        trial: Bool = false,
        accountTag: String? = nil,
        tier: String? = nil,
        source: String? = nil,
        quota: Quota? = nil
    ) {
        self.tier = tier
        self.source = source
        self.quota = quota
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
        tier = try c.decodeIfPresent(String.self, forKey: .tier)
        source = try c.decodeIfPresent(String.self, forKey: .source)
        quota = try c.decodeIfPresent(Quota.self, forKey: .quota)
    }

    private enum CodingKeys: String, CodingKey {
        case entitled, status, platform, productId, expiresAt, autoRenew, trial, accountTag, tier, source, quota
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
