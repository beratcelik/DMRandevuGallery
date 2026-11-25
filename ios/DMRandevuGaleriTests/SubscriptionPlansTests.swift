import XCTest
@testable import DMRandevuGaleri

/// Ödeme ekranındaki yıllık indirim. Olmayan bir indirimi yazmak kişiyi yanıltır ve mağaza kuralına
/// aykırı. Android'deki SubscriptionOffersTest ile aynı senaryolar.
final class SubscriptionPlansTests: XCTestCase {

    func testTheYearlySavingIsAgainstTwelveMonths() {
        // 2.000 TL × 12 = 24.000; yıllık 21.600 → %10.
        XCTAssertEqual(SubscriptionPlans.savingsPercent(monthly: 2000, yearly: 21600), 10)
        XCTAssertEqual(SubscriptionPlans.savingsPercent(monthly: Decimal(string: "1999.99")!, yearly: Decimal(string: "19999.99")!), 17)
    }

    func testNoSavingIsShownWhenThereIsNone() {
        XCTAssertNil(SubscriptionPlans.savingsPercent(monthly: 2000, yearly: 24000))
        XCTAssertNil(SubscriptionPlans.savingsPercent(monthly: 2000, yearly: 25000))
        XCTAssertNil(SubscriptionPlans.savingsPercent(monthly: 0, yearly: 21600))
    }
}
