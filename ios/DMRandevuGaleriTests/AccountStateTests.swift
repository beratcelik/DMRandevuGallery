import XCTest
@testable import DMRandevuGaleri

/// Hangi ekranın açıldığı ve aboneliğin nasıl özetlendiği. Yanlış yönlendirme ya parası ödenmiş bir
/// galeriyi kilitler ya da ödenmemişini açar. Android'deki AccountStateTest ile aynı senaryolar.
final class AccountStateTests: XCTestCase {

    private func me(igId: String? = "1784", _ sub: Subscription = Subscription()) -> Me {
        Me(account: MeAccount(accountId: "a1", igId: igId, igUsername: "salon"), subscription: sub)
    }

    func testAnOpenSubscriptionOpensTheGalleryOtherwiseThePaywall() {
        let open = me(Subscription(entitled: true, status: "active"))
        XCTAssertEqual(AccountGate.route(open), .ready(open, igId: "1784"))

        let closed = me(Subscription(entitled: false, status: "expired"))
        XCTAssertEqual(AccountGate.route(closed), .paywall(closed))
    }

    func testAManagedAccountGetsInWithoutASubscriptionTheServerDecides() {
        let managed = me(Subscription(entitled: true, status: "managed"))
        guard case .ready = AccountGate.route(managed) else { return XCTFail("a managed account was not let in") }
    }

    func testAnAccountWithoutAnInstagramIdStaysOnTheLoginScreen() {
        XCTAssertEqual(
            AccountGate.route(me(igId: nil, Subscription(entitled: true, status: "active"))),
            .signedOut(error: .noInstagram)
        )
        XCTAssertEqual(
            AccountGate.route(me(igId: " ", Subscription(entitled: true, status: "active"))),
            .signedOut(error: .noInstagram)
        )
    }

    private let at = "2026-12-25T10:00:00.000Z"
    private var date: Date { ISO8601DateFormatter().date(from: "2026-12-25T10:00:00Z")! }

    func testTheSummaryFollowsTheStatusAndRenewal() {
        XCTAssertEqual(SubscriptionSummary.of(Subscription(entitled: true, status: "managed")), .managed)
        XCTAssertEqual(SubscriptionSummary.of(Subscription(entitled: true, status: "demo")), .demo)
        XCTAssertEqual(
            SubscriptionSummary.of(Subscription(entitled: true, status: "active", expiresAt: at, autoRenew: true)),
            .renews(at: date)
        )
        XCTAssertEqual(
            SubscriptionSummary.of(Subscription(entitled: true, status: "canceled", expiresAt: at, autoRenew: false)),
            .ends(at: date)
        )
        // Etkin ama otomatik yenilemesi kapatılmış: o da bitecek.
        XCTAssertEqual(
            SubscriptionSummary.of(Subscription(entitled: true, status: "active", expiresAt: at, autoRenew: false)),
            .ends(at: date)
        )
        XCTAssertEqual(
            SubscriptionSummary.of(Subscription(entitled: true, status: "grace", expiresAt: at)),
            .paymentIssue(until: date)
        )
    }

    func testATrialIsSummarisedWithWhetherItRenews() {
        XCTAssertEqual(
            SubscriptionSummary.of(Subscription(entitled: true, status: "active", expiresAt: at, autoRenew: true, trial: true)),
            .trial(endsAt: date, renews: true)
        )
        XCTAssertEqual(
            SubscriptionSummary.of(Subscription(entitled: true, status: "canceled", expiresAt: at, autoRenew: false, trial: true)),
            .trial(endsAt: date, renews: false)
        )
    }

    func testAClosedOrUnknownStatusCountsAsNoSubscription() {
        XCTAssertEqual(SubscriptionSummary.of(Subscription()), .inactive)
        XCTAssertEqual(SubscriptionSummary.of(Subscription(entitled: false, status: "canceled", expiresAt: at)), .inactive)
        // Bozuk tarih özeti düşürmüyor, yalnızca tarihi.
        XCTAssertEqual(
            SubscriptionSummary.of(Subscription(entitled: true, status: "active", expiresAt: "dün", autoRenew: true)),
            .renews(at: nil)
        )
    }

    /// Sunucunun /me cevabı, eksik alanlarla da okunuyor (eski sunucu, yönetilen hesap).
    func testTheServersAnswerDecodesWithMissingFields() throws {
        let json = #"{"account":{"accountId":"a1","igId":"1784","igUsername":"salon","managed":true},"subscription":{"entitled":true,"status":"managed"}}"#
        let decoded = try JSONDecoder().decode(Me.self, from: Data(json.utf8))
        XCTAssertEqual(decoded.account.igUsername, "salon")
        XCTAssertTrue(decoded.account.managed)
        XCTAssertEqual(decoded.channels, Channels())
        XCTAssertEqual(decoded.subscription.status, "managed")
    }
}
