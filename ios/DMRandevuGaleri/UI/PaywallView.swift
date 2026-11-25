import StoreKit
import SwiftUI

/// Ödeme ekranı: girişli ama aboneliği olmayan (ya da biten) hesap. Aynı içerik galeri açıkken plan
/// değiştirmek için alttan da açılıyor (``UpgradeSheet``). Android ikizi: `PaywallScreen.kt`.
///
/// ÜÇ PLAN (``PlanTier``): Instagram, Tüm kanallar, Cheto Profesyonel; her biri aylık ya da yıllık.
/// Fiyatlar App Store'dan geliyor, yıllığın indirimi ve aylık karşılığı burada hesaplanıyor.
///
/// MAĞAZA KURALLARI: fiyat, dönem, deneme süresi ve otomatik yenileme satın alma düğmesinin yanında
/// yazılı olmalı; "geri yükle", kullanım koşulları ve gizlilik politikası buradan açılabilmeli.
/// Deneme yazısı ancak kişi tanıtım teklifine uygunsa çıkıyor (``StoreBilling/loadOffers()``).
///
/// Abonelik Instagram hesabına bağlı ve sunucuda doğrulanıyor: Android'de alınmışsa ya da web'deki
/// Cheto üyeliğinden geliyorsa burada ikinci bir abonelik satılmıyor (``PlanTier/canBuyHere(_:platform:)``).
struct PaywallView: View {

    let account: AccountSession
    let me: Me

    @State private var toast: String?

    var body: some View {
        ZStack {
            PaywallContent(account: account, me: me, initialTier: .channels, fullScreen: true, toast: $toast)
            ToastView(message: $toast)
        }
    }
}

/// Galeri açıkken plan seçimi: Ayarlar'dan, kilitli bir kanaldan, dolan video hakkından ya da
/// asistandan açılıyor ve `initialTier` seçili geliyor. Plan değişince kendiliğinden kapanıyor.
struct UpgradeSheet: View {

    let account: AccountSession
    let initialTier: PlanTier

    @Environment(\.dismiss) private var dismiss
    @State private var toast: String?
    @State private var openedWith: String?

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()
                if let me = account.me {
                    PaywallContent(account: account, me: me, initialTier: initialTier, fullScreen: false, toast: $toast)
                }
                ToastView(message: $toast)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Strings.cancel) { dismiss() }
                }
            }
        }
        .onAppear { openedWith = account.me?.subscription.tier }
        .onChange(of: account.me?.subscription.tier) { _, tier in
            if tier != openedWith { dismiss() }
        }
    }
}

private struct PaywallContent: View {

    let account: AccountSession
    let me: Me
    let initialTier: PlanTier
    let fullScreen: Bool
    @Binding var toast: String?

    @Environment(\.purchase) private var purchase
    @State private var offers: [StoreBilling.Offer] = []
    @State private var loading = true
    @State private var yearly = false
    @State private var selectedTier: PlanTier?

    /// Sunucunun "biten" saydığı durumlar: daha önce abone olmuş, şimdi değil.
    private static let lapsed: Set<String> = ["expired", "canceled", "revoked", "on_hold", "paused"]
    private static let accent = Color(red: 0x7C / 255, green: 0x8C / 255, blue: 1)

    private static func elsewhereText(_ elsewhere: PlanTier.Elsewhere) -> String {
        switch elsewhere {
        case .chetoMembership: Strings.planFromWeb
        case .webPlan: Strings.planFromWebPlan
        case .webTrial: Strings.planWebTrial
        case .managed: Strings.planManaged
        case .otherStore: Strings.planOtherStoreGoogle
        }
    }

    private var current: PlanTier? { me.subscription.entitled ? PlanTier.of(me.subscription.tier) : nil }
    private var canBuy: Bool { PlanTier.canBuyHere(me.subscription, platform: "apple") }
    private var tiers: [PlanTier] { PlanTier.allCases.filter { tier in offers.contains { $0.tier == tier } } }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Text(fullScreen ? Strings.paywallTitle : Strings.planChooseTitle)
                    .font(.title2.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white)
                    .padding(.top, fullScreen ? 40 : 8)
                if let handle = me.account.igUsername {
                    Text(Strings.paywallSignedInAs(handle))
                        .foregroundStyle(.white.opacity(0.6))
                        .padding(.top, 6)
                }
                if fullScreen && Self.lapsed.contains(me.subscription.status) {
                    Text(Strings.paywallLapsed)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.red)
                        .padding(.top, 12)
                }
                if !canBuy {
                    Text(Self.elsewhereText(PlanTier.elsewhere(me.subscription)))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.top, 20)
                }

                Picker("", selection: $yearly) {
                    Text(Strings.planMonthly).tag(false)
                    Text(Strings.planYearly).tag(true)
                }
                .pickerStyle(.segmented)
                .padding(.top, 20)
                .accessibilityIdentifier("planPeriod")

                offerSection.padding(.top, 16)

                if canBuy {
                    Button(Strings.paywallRestore) {
                        Task { await account.restore() }
                    }
                    .disabled(account.verifying)
                    .padding(.top, 12)
                    .accessibilityIdentifier("paywallRestore")
                }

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

                if fullScreen {
                    Button(Strings.paywallSwitchAccount) {
                        Task { await account.logout() }
                    }
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.top, 12)
                    .accessibilityIdentifier("paywallSwitchAccount")
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 24)
        }
        .task { await loadOffers() }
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
            .padding(.top, 20)
        } else if let chosen = offer(for: selectedTier ?? initialTier) ?? offers.first {
            VStack(spacing: 10) {
                ForEach(tiers) { tier in
                    if let plan = offer(for: tier) {
                        tierCard(plan, selected: tier == chosen.tier)
                    }
                }
                if canBuy {
                    Text(priceText(chosen))
                        .font(.headline)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white)
                        .padding(.top, 8)
                    Button {
                        Task {
                            guard let result = try? await purchase(
                                chosen.product,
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
                            Text(buttonTitle(chosen)).font(.headline)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                    }
                    .foregroundStyle(.black)
                    .background(.white, in: .rect(cornerRadius: 14))
                    .disabled(account.verifying)
                    .accessibilityIdentifier("paywallSubscribe")
                }
            }
        } else {
            VStack(spacing: 8) {
                Text(Strings.paywallUnavailable)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white.opacity(0.8))
                Button(Strings.retry) { Task { await loadOffers() } }
            }
            .padding(.top, 20)
        }
    }

    private func offer(for tier: PlanTier) -> StoreBilling.Offer? {
        offers.first { $0.tier == tier && $0.isYearly == yearly }
            ?? offers.first { $0.tier == tier }
    }

    private func buttonTitle(_ offer: StoreBilling.Offer) -> String {
        if me.subscription.entitled && me.subscription.source == "store" { return Strings.planChange }
        return offer.trial != nil ? Strings.paywallStartTrial : Strings.paywallSubscribe
    }

    private func loadOffers() async {
        loading = true
        offers = await account.billing.loadOffers()
        if selectedTier == nil { selectedTier = initialTier }
        loading = false
    }

    /// Bir planın adı, neleri açtığı ve seçili dönemdeki fiyatı. Seçilen çerçeveli.
    private func tierCard(_ plan: StoreBilling.Offer, selected: Bool) -> some View {
        let monthly = offers.first { $0.tier == plan.tier && !$0.isYearly }
        let savings = plan.isYearly ? monthly.flatMap {
            SubscriptionPlans.savingsPercent(monthly: $0.product.price, yearly: plan.product.price)
        } : nil
        return Button {
            selectedTier = plan.tier
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(plan.tier.title).font(.headline).foregroundStyle(.white)
                    Spacer()
                    Text(Strings.paywallPrice(plan.price, plan.period.map(periodUnit) ?? Strings.periodMonth))
                        .font(.headline)
                        .foregroundStyle(.white)
                }
                HStack(spacing: 8) {
                    if plan.tier == current {
                        badge(Strings.planCurrent, color: .white)
                    }
                    if let savings {
                        badge(Strings.planSavings(savings), color: Self.accent)
                    }
                    if plan.isYearly {
                        Text(Strings.planPerMonth(
                            (plan.product.price / 12).formatted(plan.product.priceFormatStyle.precision(.fractionLength(0)))
                        ))
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.6))
                    }
                }
                ForEach(plan.tier.features, id: \.self) { feature in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.footnote)
                            .foregroundStyle(Self.accent)
                        Text(feature)
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.85))
                            .multilineTextAlignment(.leading)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(selected ? Self.accent : .white.opacity(0.25), lineWidth: selected ? 2 : 1)
            )
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("plan_\(plan.tier.rawValue)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.black)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color, in: .rect(cornerRadius: 6))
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

extension PlanTier {
    /// Planın adı (Ayarlar da kullanıyor).
    var title: String {
        switch self {
        case .ig: Strings.planNameIg
        case .channels: Strings.planNameChannels
        case .pro: Strings.planNamePro
        }
    }

    fileprivate var features: [String] {
        switch self {
        case .ig: [Strings.planIgF1, Strings.planIgF2, Strings.planCommonFilters]
        case .channels: [Strings.planChannelsF1, Strings.planChannelsF2, Strings.planCommonFilters]
        case .pro: [Strings.planProF1, Strings.planProF2, Strings.planProF3]
        }
    }
}
