import StoreKit
import SwiftUI

/// Ödeme ekranı: girişli ama aboneliği olmayan (ya da biten) hesap. Android ikizi: `PaywallScreen.kt`.
///
/// MAĞAZA KURALLARI: fiyat, dönem, deneme süresi ve otomatik yenileme satın alma düğmesinin yanında
/// yazılı olmalı; "geri yükle", kullanım koşulları ve gizlilik politikası buradan açılabilmeli.
/// Deneme yazısı ancak kişi tanıtım teklifine uygunsa çıkıyor (``StoreBilling/loadOffer()``).
///
/// Abonelik Instagram hesabına bağlı ve sunucuda doğrulanıyor: Android'de alınmışsa bu ekran hiç
/// görünmüyor. Çıkış buradan da yapılabiliyor; yanlış hesapla girildiyse ödeme yapmadan dönülebilmeli.
struct PaywallView: View {

    let account: AccountSession
    let me: Me

    @Environment(\.purchase) private var purchase
    @State private var offers: [StoreBilling.Offer] = []
    @State private var selectedID: String?
    @State private var loading = true
    @State private var toast: String?

    /// Sunucunun "biten" saydığı durumlar: daha önce abone olmuş, şimdi değil.
    private static let lapsed: Set<String> = ["expired", "canceled", "revoked", "on_hold", "paused"]

    var body: some View {
        ZStack {
            ScrollView {
                VStack(spacing: 0) {
                    Text(Strings.paywallTitle)
                        .font(.title.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white)
                        .padding(.top, 48)
                    if let handle = me.account.igUsername {
                        Text(Strings.paywallSignedInAs(handle))
                            .foregroundStyle(.white.opacity(0.6))
                            .padding(.top, 6)
                    }
                    if Self.lapsed.contains(me.subscription.status) {
                        Text(Strings.paywallLapsed)
                            .multilineTextAlignment(.center)
                            .foregroundStyle(.red)
                            .padding(.top, 12)
                    }

                    VStack(alignment: .leading, spacing: 14) {
                        feature(Strings.paywallFeatureChannels)
                        feature(Strings.paywallFeatureFilters)
                        feature(Strings.paywallFeatureShare)
                    }
                    .padding(.top, 28)

                    offerSection.padding(.top, 36)

                    Button(Strings.paywallRestore) {
                        Task { await account.restore() }
                    }
                    .disabled(account.verifying)
                    .padding(.top, 12)
                    .accessibilityIdentifier("paywallRestore")

                    Text(Strings.paywallRenewalNotice)
                        .font(.caption)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white.opacity(0.5))
                        .padding(.top, 16)
                    HStack(spacing: 20) {
                        Link(Strings.termsOfUse, destination: LegalLinks.terms)
                        Link(Strings.settingsPrivacy, destination: LegalLinks.privacy)
                    }
                    .font(.footnote)
                    .padding(.top, 8)

                    Button(Strings.paywallSwitchAccount) {
                        Task { await account.logout() }
                    }
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.top, 12)
                    .accessibilityIdentifier("paywallSwitchAccount")
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
            ToastView(message: $toast)
        }
        .task { await loadOffer() }
        .onChange(of: account.notice) { _, notice in
            guard let notice else { return }
            toast = notice
            account.notice = nil
        }
    }

    @ViewBuilder
    private var offerSection: some View {
        if loading {
            VStack(spacing: 8) {
                ProgressView().tint(.white)
                Text(Strings.paywallLoading).foregroundStyle(.white.opacity(0.6))
            }
        } else if let offer = selected {
            VStack(spacing: 14) {
                VStack(spacing: 10) {
                    ForEach(offers) { plan in
                        planCard(plan, selected: plan.id == offer.id)
                    }
                }
                Text(priceText(offer))
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white)
                    .padding(.top, 6)
                Button {
                    Task {
                        guard let result = try? await purchase(
                            offer.product,
                            options: StoreBilling.options(accountTag: me.subscription.accountTag)
                        ) else {
                            toast = Strings.paywallFailed
                            return
                        }
                        await account.purchased(result)
                    }
                } label: {
                    HStack {
                        if account.verifying { ProgressView().tint(.black).padding(.trailing, 8) }
                        Text(offer.trial != nil ? Strings.paywallStartTrial : Strings.paywallSubscribe)
                            .font(.headline)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                }
                .foregroundStyle(.black)
                .background(.white, in: .rect(cornerRadius: 14))
                .disabled(account.verifying)
                .accessibilityIdentifier("paywallSubscribe")
            }
        } else {
            VStack(spacing: 8) {
                Text(Strings.paywallUnavailable)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white.opacity(0.8))
                Button(Strings.retry) { Task { await loadOffer() } }
            }
        }
    }

    private var selected: StoreBilling.Offer? {
        offers.first { $0.id == selectedID } ?? offers.first
    }

    private func loadOffer() async {
        loading = true
        offers = await account.billing.loadOffers()
        if selectedID == nil { selectedID = offers.first?.id }
        loading = false
    }

    /// Bir plan seçeneği: adı, fiyatı, yıllıkta indirim ve aylık karşılığı. Seçilen çerçeveli.
    private func planCard(_ plan: StoreBilling.Offer, selected: Bool) -> some View {
        let accent = Color(red: 0x7C / 255, green: 0x8C / 255, blue: 1)
        let monthly = offers.first { !$0.isYearly }
        let savings = plan.isYearly ? monthly.flatMap {
            SubscriptionPlans.savingsPercent(monthly: $0.product.price, yearly: plan.product.price)
        } : nil
        return Button {
            selectedID = plan.id
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(plan.isYearly ? Strings.planYearly : Strings.planMonthly)
                            .font(.headline)
                            .foregroundStyle(.white)
                        if let savings {
                            Text(Strings.planSavings(savings))
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(accent, in: .rect(cornerRadius: 6))
                        }
                    }
                    if plan.isYearly {
                        Text(Strings.planPerMonth(
                            (plan.product.price / 12).formatted(plan.product.priceFormatStyle.precision(.fractionLength(0)))
                        ))
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.6))
                    }
                }
                Spacer()
                Text(Strings.paywallPrice(plan.price, plan.period.map(periodUnit) ?? Strings.periodMonth))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(selected ? accent : .white.opacity(0.25), lineWidth: selected ? 2 : 1)
            )
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(plan.isYearly ? "planYearly" : "planMonthly")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func feature(_ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(Color(red: 0x7C / 255, green: 0x8C / 255, blue: 1))
            Text(text).foregroundStyle(.white)
        }
    }

    private func priceText(_ offer: StoreBilling.Offer) -> String {
        let unit = offer.period.map(periodUnit) ?? Strings.periodMonth
        if let trial = offer.trial {
            return Strings.paywallPriceTrial(periodLength(trial, times: offer.trialPeriods), offer.price, unit)
        }
        return Strings.paywallPrice(offer.price, unit)
    }

    /// "7 gün", "1 hafta": deneme süresi.
    private func periodLength(_ period: Product.SubscriptionPeriod, times: Int = 1) -> String {
        Strings.periodLength(period.value * max(times, 1), unitName(period.unit))
    }

    /// "ay" ya da "3 ay": fiyatın yanındaki dönem.
    private func periodUnit(_ period: Product.SubscriptionPeriod) -> String {
        period.value == 1 ? unitName(period.unit) : periodLength(period)
    }

    private func unitName(_ unit: Product.SubscriptionPeriod.Unit) -> String {
        switch unit {
        case .day: Strings.periodDay
        case .week: Strings.periodWeek
        case .month: Strings.periodMonth
        case .year: Strings.periodYear
        @unknown default: Strings.periodMonth
        }
    }
}
