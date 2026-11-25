import Foundation

/// Yıllık planın aylığa göre indirimi; ödeme ekranındaki "%10 indirim" rozeti. Saf, testli.
/// Android ikizi: `SubscriptionOffers.savingsPercent`.
enum SubscriptionPlans {

    /// Tam sayı yüzde. İndirim yoksa ya da fiyatlar bilinmiyorsa nil: ekranda olmayan bir indirim
    /// yazılmamalı.
    static func savingsPercent(monthly: Decimal, yearly: Decimal) -> Int? {
        guard monthly > 0, yearly > 0 else { return nil }
        let full = NSDecimalNumber(decimal: monthly * 12).doubleValue
        let percent = Int(((1 - NSDecimalNumber(decimal: yearly).doubleValue / full) * 100).rounded())
        return percent >= 1 ? percent : nil
    }
}
