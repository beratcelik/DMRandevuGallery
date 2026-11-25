import Foundation

/// Cheto Gallery'nin üç planı (sahibi, 2026-11-25). Sunucu: utils/galleryBilling.
///
///     ig        yalnızca Instagram videoları, ayda 100 video        ₺599,99
///     channels  Instagram, WhatsApp ve Messenger videoları           ₺999,99
///     pro       hepsi ve Cheto asistanı: Cheto Profesyonel üyeliği   ₺2.499,99
///
/// Fiyatlar mağazada; burada yalnızca planın neyi açtığı. Saf, testli. Android ikizi: `PlanTier.kt`.
enum PlanTier: String, CaseIterable, Comparable, Identifiable {
    case ig
    case channels
    case pro

    var id: String { rawValue }

    static func < (lhs: PlanTier, rhs: PlanTier) -> Bool {
        allCases.firstIndex(of: lhs)! < allCases.firstIndex(of: rhs)!
    }

    /// Bu planda o kanalın videoları ve bağlantısı açık mı ("instagram", "whatsapp", "facebook").
    func allows(_ channel: String) -> Bool { self != .ig || channel == "instagram" }

    static func of(_ id: String?) -> PlanTier? { id.flatMap(PlanTier.init(rawValue:)) }

    /// Bu telefonda plan değiştirilebilir mi. Abonelik başka bir mağazada alındıysa (Android'de) ya
    /// da web'deki Cheto üyeliğinden geliyorsa, burada ikinci bir abonelik satılmamalı.
    static func canBuyHere(_ sub: Subscription, platform: String) -> Bool {
        guard sub.entitled else { return true }
        switch sub.source {
        case "store": return sub.platform == nil || sub.platform == platform
        case "managed", "web": return false
        default: return true
        }
    }

    /// Burada satılmadığında ödeme ekranının söylediği: aboneliğin nereden geldiği.
    ///
    /// NEDEN AYRI CÜMLELER: web'den gelen abonelik eskiden yalnızca Cheto Profesyonel üyeliği
    /// olabiliyordu. gallery.cheto.ai artık Instagram ve Tüm kanallar planlarını da satıyor ve 7
    /// günlük bir deneme veriyor; bunlara "Cheto Profesyonel planın açık" demek yanlıştı. Cümle web
    /// adresini vermiyor: mağaza kuralları uygulamanın içinden başka bir ödeme yoluna yönlendirmeyi
    /// yasaklıyor.
    enum Elsewhere: Equatable { case chetoMembership, webPlan, webTrial, managed, otherStore }

    static func elsewhere(_ sub: Subscription) -> Elsewhere {
        switch sub.source {
        case "managed": return .managed
        case "web":
            if sub.trial { return .webTrial }
            return sub.tier == PlanTier.pro.rawValue ? .chetoMembership : .webPlan
        default: return .otherStore
        }
    }
}
