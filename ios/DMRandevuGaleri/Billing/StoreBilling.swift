import Foundation
import StoreKit

/// App Store aboneliği (StoreKit 2): teklifi getirir, satın almanın sonucunu okur, alınmış ve
/// bitirilmemiş işlemleri listeler. Android ikizi: `PlayBilling.kt`.
///
/// NEDEN İŞLEMİ SUNUCU DOĞRULADIKTAN SONRA BİTİRİYOR (`finish`): abonelik Instagram hesabına bağlı
/// ve kararı sunucu veriyor (`POST /api/gallery/v1/billing/apple`). Sunucuya ulaşılamadan bitirilen
/// bir işlem App Store'da ödenmiş ama hiçbir hesaba bağlanmamış kalırdı. Bitirilmemiş işlem her
/// açılışta `Transaction.unfinished`'da yeniden geliyor ve ödeme ekranı onu sessizce yeniden gösteriyor.
///
/// Satın almaya hesabın etiketi iliştiriliyor (`appAccountToken`): sunucu, bir aboneliğin başka bir
/// Instagram hesabı için gösterilmesini buna bakarak reddediyor.
@MainActor
final class StoreBilling {

    /// App Store Connect'teki abonelik; sunucudaki GALLERY_PRODUCT_IDS listesinde de olmalı.
    static let productID = "ai.cheto.gallery.monthly"

    /// Ödeme ekranında gösterilen teklif. `trial` yalnızca kişi tanıtım teklifine UYGUNSA dolu
    /// (ücretsiz deneme Apple kimliği başına bir kez); uygun değilse "ücretsiz" yazılmamalı.
    struct Offer {
        let product: Product
        let price: String
        let period: Product.SubscriptionPeriod?
        let trial: Product.SubscriptionPeriod?
        let trialPeriods: Int
    }

    enum Outcome {
        case purchased(Transaction)
        /// Onay bekliyor (Aile Paylaşımı'nda "satın almak için sor" gibi).
        case pending
        case cancelled
        case failed
    }

    /// Ödeme ekranındaki teklif; App Store'a ulaşılamazsa ya da ürün yoksa nil.
    func loadOffer() async -> Offer? {
        guard let product = try? await Product.products(for: [Self.productID]).first,
              let subscription = product.subscription else { return nil }
        var trial: Product.SubscriptionPeriod?
        var trialPeriods = 0
        if let intro = subscription.introductoryOffer, intro.paymentMode == .freeTrial,
           await subscription.isEligibleForIntroOffer {
            trial = intro.period
            trialPeriods = max(intro.periodCount, 1)
        }
        return Offer(
            product: product,
            price: product.displayPrice,
            period: subscription.subscriptionPeriod,
            trial: trial,
            trialPeriods: trialPeriods
        )
    }

    /// Satın alma seçenekleri: hesabın etiketi (sunucunun verdiği UUID).
    static func options(accountTag: String?) -> Set<Product.PurchaseOption> {
        guard let tag = accountTag.flatMap(UUID.init(uuidString:)) else { return [] }
        return [.appAccountToken(tag)]
    }

    /// SwiftUI'nin satın alma eyleminin sonucunu okur.
    static func outcome(of result: Product.PurchaseResult) -> Outcome {
        switch result {
        case .success(.verified(let transaction)): .purchased(transaction)
        case .success(.unverified): .failed
        case .pending: .pending
        case .userCancelled: .cancelled
        @unknown default: .failed
        }
    }

    /// Bitirilmemiş (sunucuya hiç ulaşmamış olabilecek) işlemler.
    func unfinishedTransactions() async -> [Transaction] {
        var found: [Transaction] = []
        for await result in Transaction.unfinished {
            if case .verified(let transaction) = result, transaction.productID == Self.productID {
                found.append(transaction)
            }
        }
        return found
    }

    /// "Satın alımları geri yükle": App Store'la eşitler, sonra bu Apple kimliğinin geçerli
    /// aboneliklerini döndürür. App Store'a ulaşılamazsa nil.
    func restoredTransactions() async -> [Transaction]? {
        do {
            try await AppStore.sync()
        } catch {
            return nil
        }
        var found: [Transaction] = []
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result, transaction.productID == Self.productID {
                found.append(transaction)
            }
        }
        return found
    }

    /// Uygulama dışında gelen işlemler (yenileme, başka cihazda alınan, onaylanan bekleyen ödeme).
    func listen(_ handle: @escaping @MainActor (Transaction) async -> Void) -> Task<Void, Never> {
        Task {
            for await result in Transaction.updates {
                if case .verified(let transaction) = result, transaction.productID == Self.productID {
                    await handle(transaction)
                }
            }
        }
    }
}
