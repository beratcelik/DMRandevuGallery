import XCTest
@testable import DMRandevuGaleri

/// Planların neyi açtığı ve bu telefonda satın alma yapılıp yapılamayacağı. Yanlışsa ya ucuz plan
/// WhatsApp'ı açar ya da Android'de abone olan kişiye iPhone'da ikinci bir abonelik satılır.
/// Android'deki PlanTierTest ile aynı senaryolar.
final class PlanTierTests: XCTestCase {

    func testTheInstagramPlanOpensInstagramOnlyTheOthersEverything() {
        XCTAssertTrue(PlanTier.ig.allows("instagram"))
        XCTAssertFalse(PlanTier.ig.allows("whatsapp"))
        XCTAssertFalse(PlanTier.ig.allows("facebook"))
        for tier in [PlanTier.channels, .pro] {
            XCTAssertTrue(tier.allows("whatsapp"))
            XCTAssertTrue(tier.allows("facebook"))
        }
        XCTAssertTrue(PlanTier.ig < .channels && PlanTier.channels < .pro)
    }

    func testTheServersPlanNameIsReadAnUnknownOneIsNil() {
        XCTAssertEqual(PlanTier.of("ig"), .ig)
        XCTAssertEqual(PlanTier.of("channels"), .channels)
        XCTAssertEqual(PlanTier.of("pro"), .pro)
        XCTAssertNil(PlanTier.of(nil))
        XCTAssertNil(PlanTier.of("gold"))
    }

    func testASubscriptionFromAnotherStoreOrTheWebIsNotChangedHere() {
        XCTAssertTrue(PlanTier.canBuyHere(Subscription(), platform: "apple"))
        XCTAssertTrue(PlanTier.canBuyHere(Subscription(entitled: true, platform: "apple", tier: "ig", source: "store"), platform: "apple"))
        XCTAssertFalse(PlanTier.canBuyHere(Subscription(entitled: true, platform: "google", tier: "ig", source: "store"), platform: "apple"))
        XCTAssertFalse(PlanTier.canBuyHere(Subscription(entitled: true, platform: "web", tier: "pro", source: "web"), platform: "apple"))
        XCTAssertFalse(PlanTier.canBuyHere(Subscription(entitled: true, tier: "pro", source: "managed"), platform: "apple"))
        // Demo: inceleme ödeme sayfasını (sanal ortamda) açabilmeli.
        XCTAssertTrue(PlanTier.canBuyHere(Subscription(entitled: true, tier: "channels", source: "demo"), platform: "apple"))
    }

    /// gallery.cheto.ai Instagram ve Tüm kanallar planlarını da satıyor ve deneme veriyor: web'den gelen
    /// her abonelik Cheto Profesyonel üyeliği değil.
    func testThePaywallSaysWhereTheSubscriptionCameFrom() {
        func web(_ tier: String, trial: Bool = false) -> Subscription {
            Subscription(entitled: true, platform: "web", trial: trial, tier: tier, source: "web")
        }
        XCTAssertEqual(PlanTier.elsewhere(web("pro")), .chetoMembership)
        XCTAssertEqual(PlanTier.elsewhere(web("ig")), .webPlan)
        XCTAssertEqual(PlanTier.elsewhere(web("channels")), .webPlan)
        XCTAssertEqual(PlanTier.elsewhere(web("channels", trial: true)), .webTrial)
        XCTAssertEqual(PlanTier.elsewhere(Subscription(entitled: true, tier: "pro", source: "managed")), .managed)
        XCTAssertEqual(PlanTier.elsewhere(Subscription(entitled: true, platform: "google", tier: "ig", source: "store")), .otherStore)
    }
}
