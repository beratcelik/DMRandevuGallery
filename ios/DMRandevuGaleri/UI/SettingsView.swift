import AuthenticationServices
import StoreKit
import SwiftUI

/// Ayarlar: hesap ve abonelik, kanallar (WhatsApp, Messenger), filigranın biçimi, altyazı, çıkış,
/// gizlilik politikası ve sürüm.
///
/// FİLİGRAN: açıp kapatmak videonun yanındaki düğmede kalıyor (her video için düşünülen bir şey);
/// rengi ve yeri ise bir kere seçilip unutulan bir şey olduğu için burada.
///
/// NEDEN ALT SAYFA: uygulamanın başka hiçbir ayar ekranı yok ve tek amacı videoları gezmek olan bir
/// ekranın üstüne tam sayfa bir ekran eklemek gezinmeyi bozardı. Sağ üstteki dişli açıyor.
///
/// KANALLAR: Instagram girişle geliyor; WhatsApp ve Messenger'ı bağlamak Meta'nın kendi sayfalarında
/// (Embedded Signup, Facebook girişi) yapılıyor. Sunucu tek kullanımlık bir web oturumu açıyor, sayfa
/// tarayıcı oturumunda (`ASWebAuthenticationSession`) açılıyor, bitince sunucu
/// `ai.cheto.gallery://return?msg=…` adresine gidiyor, oturum onu geri veriyor ve satırlar yenileniyor.
///
/// ÇIKIŞ: önce sorulur, çünkü yanlışlıkla dokunulabilir ve geri dönüşü yeniden Instagram girişidir.
struct SettingsView: View {

    let watermarkOn: Bool
    let onWatermarkStyle: (WatermarkStyle) -> Void
    let loadPreviewFrame: () async -> PreviewFrame?
    let subtitlesOn: Bool
    let onSubtitleStyle: (SubtitleStyle) -> Void
    /// "Otomatik paylaşım" bölümü için; yalnızca API paylaşımının açık olduğu hesapta verilir.
    let publishModel: GalleryViewModel?
    /// Plan değiştirme sayfasını o plan seçili açar (Ayarlar kapanır).
    let onUpgrade: (PlanTier) -> Void
    let onLoggedOut: () -> Void
    let onSessionLost: () -> Void

    /// Sayfa açılınca bir kez: arkadaki videonun o anki karesi. Gelene kadar önizleme düz zeminde.
    @State private var previewFrame: PreviewFrame?

    /// Sayfanın kendi kopyası: sayfa içeriği açıkken dışarıdan gelen değerle yeniden çizilmeyebiliyor,
    /// seçim ise anında görünmeli. Her değişiklik `onWatermarkStyle` ile ViewModel'e gidiyor ki arkadaki
    /// oynatıcı da yeni biçimi göstersin.
    @State private var watermarkStyle: WatermarkStyle

    /// Aynı nedenle altyazı biçiminin de kopyası.
    @State private var subtitleStyle: SubtitleStyle

    /// 9:16 dışa aktarma; aynı nedenle kopyası. Her değişiklik ViewModel'e gidiyor ki oynatıcıdaki
    /// başlık da yerini hemen değiştirsin (9:16'da videonun üstündeki banda iniyor).
    @State private var exportVertical: Bool
    @State private var verticalFill: VerticalFill
    let onVertical: (Bool) -> Void
    let onVerticalFill: (VerticalFill) -> Void

    init(
        watermarkOn: Bool,
        watermarkStyle: WatermarkStyle,
        onWatermarkStyle: @escaping (WatermarkStyle) -> Void,
        loadPreviewFrame: @escaping () async -> PreviewFrame?,
        subtitlesOn: Bool,
        subtitleStyle: SubtitleStyle,
        onSubtitleStyle: @escaping (SubtitleStyle) -> Void,
        verticalOn: Bool,
        verticalFill: VerticalFill,
        onVertical: @escaping (Bool) -> Void,
        onVerticalFill: @escaping (VerticalFill) -> Void,
        publishModel: GalleryViewModel? = nil,
        onUpgrade: @escaping (PlanTier) -> Void,
        onLoggedOut: @escaping () -> Void,
        onSessionLost: @escaping () -> Void
    ) {
        self.watermarkOn = watermarkOn
        self._exportVertical = State(initialValue: verticalOn)
        self._verticalFill = State(initialValue: verticalFill)
        self.onVertical = onVertical
        self.onVerticalFill = onVerticalFill
        self.onWatermarkStyle = onWatermarkStyle
        self.loadPreviewFrame = loadPreviewFrame
        self.subtitlesOn = subtitlesOn
        self.onSubtitleStyle = onSubtitleStyle
        self.publishModel = publishModel
        self.onUpgrade = onUpgrade
        self.onLoggedOut = onLoggedOut
        self.onSessionLost = onSessionLost
        _watermarkStyle = State(initialValue: watermarkStyle)
        _subtitleStyle = State(initialValue: subtitleStyle)
    }

    /// Bağlama sayfalarına giden yollar; sunucu yalnızca bunlara web oturumu açıyor (WEB_PATHS).
    private enum ConnectPath {
        static let instagram = "/portal/connect/instagram"
        static let whatsapp = "/portal/connect/whatsapp"
        static let messenger = "/portal/connect/messenger"
        static let assistant = "/portal/settings"
    }

    private let settings = ServiceLocator.settings!
    private let repository = ServiceLocator.repository!
    private let account = ServiceLocator.account!

    @State private var confirmLogout = false
    /// Bağlama sayfası hazırlanırken o kanalın yolu (satırında dönen çark).
    @State private var opening: String?
    @State private var message: String?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    var body: some View {
        NavigationStack {
            Form {
                accountSection

                channelsSection

                assistantSection

                watermarkSection

                subtitleSection

                verticalSection

                if let publishModel, let state = publishModel.publishState, state.enabled {
                    PublishSection(model: publishModel, state: state, onSessionLost: onSessionLost)
                }

                Section {
                    Button(Strings.logout, role: .destructive) { confirmLogout = true }
                        .accessibilityIdentifier("logoutButton")
                }

                Section {
                    Link(Strings.settingsPrivacy, destination: LegalLinks.privacy)
                        .accessibilityIdentifier("privacyPolicyLink")
                    Link(Strings.termsOfUse, destination: LegalLinks.terms)
                }

                if !version.isEmpty {
                    Section {
                        LabeledContent(Strings.settingsVersion, value: version)
                    }
                }
            }
            .navigationTitle(Strings.settings)
            // Sayfa her açılışta hesabı yeniden okuyor: kanal bağlama oturumu kapatılmış olabilir,
            // abonelik mağazada değişmiş olabilir.
            .task { account.refresh() }
            .overlay { ToastView(message: $message) }
            .onChange(of: account.notice) { _, notice in
                guard let notice else { return }
                message = notice
                account.notice = nil
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Strings.cancel) { dismiss() }
                }
            }
            .confirmationDialog(
                Strings.settingsLogoutTitle,
                isPresented: $confirmLogout,
                titleVisibility: .visible
            ) {
                Button(Strings.logout, role: .destructive) {
                    Task {
                        await account.logout()
                        onLoggedOut()
                    }
                }
                Button(Strings.cancel, role: .cancel) {}
            } message: {
                Text(Strings.settingsLogoutBody)
            }
        }
    }

    // MARK: - Filigran

    /// Önizleme, renk (2×2 örnek) ve yer (üçlü seçici).
    ///
    /// NEDEN ÖNİZLEME: sayfa videonun üstünü kapatıyor, örnekler de yalnızca rengi gösteriyor; yerin ve
    /// boyun nasıl durduğu ancak bir video karesinin üstünde görülüyor. Seçim değiştikçe önizleme de
    /// değişiyor.
    ///
    /// Örnekler hesabın gerçek adıyla, koyudan açığa geçen bir zemin üstünde çiziliyor: gölgeli beyaz
    /// düz koyu bir zeminde hep iyi görünür, asıl soru açık bir gökyüzünde okunup okunmadığı.
    private var watermarkSection: some View {
        Section {
            WatermarkPreview(
                watermark: Watermark(handle: settings.igUsername, style: watermarkStyle),
                frame: previewFrame
            )
            .frame(maxWidth: previewFrame?.isLandscape == true ? .infinity : 170)
            .frame(maxWidth: .infinity)
            .task { previewFrame = await loadPreviewFrame() }
            Text(Strings.settingsWatermarkLook)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(WatermarkLook.allCases, id: \.self) { look in
                    swatch(look)
                }
            }
            Text(Strings.settingsWatermarkPlacement)
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Picker(Strings.settingsWatermarkPlacement, selection: Binding(
                get: { watermarkStyle.placement },
                set: { choose(WatermarkStyle(look: watermarkStyle.look, placement: $0)) }
            )) {
                ForEach(WatermarkPlacement.allCases, id: \.self) { placement in
                    Text(placement.title).tag(placement)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityIdentifier("watermarkPlacement")
        } header: {
            Text(Strings.settingsWatermark)
        } footer: {
            Text(watermarkOn ? Strings.settingsWatermarkHintOn : Strings.settingsWatermarkHintOff)
        }
    }

    // MARK: - Altyazı

    /// Önizleme ve üçlü seçici. Açıp kapatmak, filigran gibi, videonun yanındaki düğmede.
    private var subtitleSection: some View {
        Section {
            SubtitlePreview(style: subtitleStyle, sample: Strings.subtitleSample, frame: previewFrame)
                .frame(maxWidth: previewFrame?.isLandscape == true ? .infinity : 170)
                .frame(maxWidth: .infinity)
            Picker(Strings.settingsSubtitles, selection: Binding(
                get: { subtitleStyle },
                set: { style in
                    subtitleStyle = style
                    onSubtitleStyle(style)
                }
            )) {
                ForEach(SubtitleStyle.allCases, id: \.self) { style in
                    Text(style.title).tag(style)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .accessibilityIdentifier("subtitleStyle")
        } header: {
            Text(Strings.settingsSubtitles)
        } footer: {
            Text(subtitlesOn ? Strings.settingsSubtitlesHintOn : Strings.settingsSubtitlesHintOff)
        }
    }

    // MARK: - 9:16

    /// "Her zaman 9:16 dışa aktar" ve boşluğun dolgusu, arkadaki videonun bir karesiyle önizlenmiş.
    /// Android ikizi `VerticalExportSection.kt`.
    private var verticalSection: some View {
        Section {
            Toggle(Strings.settingsVerticalSwitch, isOn: Binding(
                get: { exportVertical },
                set: { on in
                    exportVertical = on
                    onVertical(on)
                }
            ))
            .accessibilityIdentifier("verticalSwitch")
            if exportVertical {
                VerticalPreview(fill: verticalFill, frame: previewFrame)
                    .frame(maxWidth: 140)
                    .frame(maxWidth: .infinity)
                Picker(Strings.settingsVertical, selection: Binding(
                    get: { verticalFill },
                    set: { fill in
                        verticalFill = fill
                        onVerticalFill(fill)
                    }
                )) {
                    ForEach(VerticalFill.allCases, id: \.self) { fill in
                        Text(fill.label).tag(fill)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .accessibilityIdentifier("verticalFill")
            }
        } header: {
            Text(Strings.settingsVertical)
        } footer: {
            Text(verticalHint)
        }
    }

    private var verticalHint: String {
        if !exportVertical { return Strings.settingsVerticalHintOff }
        if let image = previewFrame?.image, VerticalFrame.isVertical(width: image.width, height: image.height) {
            return Strings.settingsVerticalHintAlready
        }
        return Strings.settingsVerticalHintOn
    }

    private func swatch(_ look: WatermarkLook) -> some View {
        let selected = look == watermarkStyle.look
        let label = Watermark(handle: settings.igUsername).label
        return Button {
            choose(WatermarkStyle(look: look, placement: watermarkStyle.placement))
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    LinearGradient(
                        colors: [Color(red: 0.18, green: 0.23, blue: 0.27), Color(red: 0.79, green: 0.83, blue: 0.85)],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    Text(label)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color(argb: look.text))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background {
                            if let band = look.band {
                                RoundedRectangle(cornerRadius: 4).fill(Color(argb: band))
                            }
                        }
                        .shadow(color: look.shadow ? .black.opacity(0.8) : .clear, radius: 2, y: 1)
                        .compositingGroup()
                        .opacity(look.opacity)
                        .padding(.horizontal, 8)
                }
                .frame(height: 56)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                Text(look.title)
                    .font(.caption)
                    .foregroundStyle(.primary)
            }
            .padding(4)
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(selected ? Color.accentColor : Color.secondary.opacity(0.3), lineWidth: selected ? 2 : 1)
            )
        }
        // Form içinde düz düğme: yoksa bütün satır tek bir düğme gibi davranıyor.
        .buttonStyle(.plain)
        .accessibilityIdentifier("watermarkLook_\(look.rawValue)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func choose(_ style: WatermarkStyle) {
        watermarkStyle = style
        onWatermarkStyle(style)
    }
}

// MARK: - Hesap, abonelik, kanallar

private extension SettingsView {

    var me: Me? { account.me }

    /// Instagram hesabı ve aboneliğin özeti. App Store'da alınmışsa "Aboneliği yönet" Apple'ın abonelik
    /// sayfasını açıyor (iptal orada); Android'de alınmışsa yalnızca nerede yönetildiği yazıyor.
    @ViewBuilder
    var accountSection: some View {
        Section(Strings.settingsAccount) {
            let handle = me?.account.igUsername ?? settings.igUsername
            if !handle.isEmpty {
                LabeledContent(Strings.settingsInstagram, value: "@\(handle)")
            }
            if let subscription = me?.subscription {
                LabeledContent(Strings.settingsSubscription, value: PlanTier.of(subscription.tier)?.title ?? "")
                Text(subscriptionText(SubscriptionSummary.of(subscription)))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("subscriptionStatus")
                if let quota = subscription.quota {
                    Text(Strings.subscriptionQuota(quota.used, quota.limit))
                        .font(.footnote)
                        .foregroundStyle(quota.reached ? Color.red : Color.secondary)
                }
                if PlanTier.canBuyHere(subscription, platform: "apple") {
                    Button(Strings.planChange) {
                        let tier = PlanTier.of(subscription.tier)
                        onUpgrade(tier == nil || tier == .ig ? .channels : tier!)
                    }
                    .accessibilityIdentifier("changePlan")
                }
                switch subscription.platform {
                case "apple":
                    Button(Strings.subscriptionManage) {
                        Task {
                            guard let scene = UIApplication.shared.connectedScenes
                                .compactMap({ $0 as? UIWindowScene }).first else { return }
                            try? await AppStore.showManageSubscriptions(in: scene)
                            account.refresh()
                        }
                    }
                case "google":
                    Text(Strings.subscriptionManageGoogle)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                default:
                    EmptyView()
                }
            }
        }
    }

    @ViewBuilder
    var channelsSection: some View {
        Section {
            if let channels = me?.channels {
                let tier = PlanTier.of(me?.subscription.tier) ?? .channels
                channelRow(Strings.channelInstagram, status: channels.ig, path: ConnectPath.instagram)
                // Instagram planında WhatsApp ve Messenger kilitli: bağlamak yerine plan yükseltme.
                if tier.allows("whatsapp") {
                    channelRow(Strings.channelWhatsapp, status: channels.wa, path: ConnectPath.whatsapp)
                    channelRow(Strings.channelFacebook, status: channels.fb, path: ConnectPath.messenger)
                } else {
                    lockedChannelRow(Strings.channelWhatsapp)
                    lockedChannelRow(Strings.channelFacebook)
                }
            }
        } header: {
            Text(Strings.settingsChannels)
        } footer: {
            Text(Strings.settingsChannelsHint)
        }
    }

    func channelRow(_ name: String, status: String, path: String) -> some View {
        HStack {
            Text(name)
            Spacer()
            if status == "connected" {
                Label(Strings.channelConnected, systemImage: "checkmark.circle.fill")
                    .foregroundStyle(Color.accentColor)
            } else if opening == path {
                ProgressView()
            } else {
                Button(status == "expired" ? Strings.channelReconnect : Strings.channelConnect) {
                    connect(path)
                }
                .accessibilityIdentifier("connect\(name)")
            }
        }
    }

    func lockedChannelRow(_ name: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                Text(Strings.channelLocked).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button(Strings.channelUpgrade) { onUpgrade(.channels) }
                .accessibilityIdentifier("upgrade\(name)")
        }
    }

    /// Cheto asistanı: açık mı kapalı mı. Açmak için ya Cheto Profesyonel'e geçiliyor (planda yoksa) ya
    /// da asistan Cheto'nun ayarlarında kuruluyor (tarayıcıda, sunucu yalnızca Profesyonel'e açıyor).
    @ViewBuilder
    var assistantSection: some View {
        if let assistant = me?.assistant {
            Section {
                LabeledContent(Strings.assistantTitle, value: assistant.enabled ? Strings.assistantOn : Strings.assistantOff)
                    .accessibilityIdentifier("assistantStatus")
                if assistant.included {
                    if opening == ConnectPath.assistant {
                        ProgressView()
                    } else {
                        Button(assistant.enabled ? Strings.assistantSettings : Strings.assistantSetup) {
                            connect(ConnectPath.assistant)
                        }
                    }
                } else {
                    Button(Strings.assistantUpgrade) { onUpgrade(.pro) }
                        .accessibilityIdentifier("assistantUpgrade")
                }
            } footer: {
                Text(assistant.included ? Strings.assistantHintSetup : Strings.assistantHintLocked)
            }
        }
    }

    func connect(_ path: String) {
        guard opening == nil else { return }
        opening = path
        Task {
            defer { opening = nil }
            do {
                let url = try await repository.webSession(path: path)
                let callback = try await webAuthenticationSession.authenticate(
                    using: url,
                    callback: .customScheme(DeepLinks.scheme),
                    preferredBrowserSession: .shared,
                    additionalHeaderFields: [:]
                )
                if let link = DeepLinks.parse(callback) { await account.handle(link) }
            } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
                // Kişi sayfayı kapattı; yine de bağlanmış olabilir.
                account.refresh()
            } catch is UnauthorizedError {
                onSessionLost()
            } catch {
                message = Strings.channelOpenFailed
            }
        }
    }

    func subscriptionText(_ summary: SubscriptionSummary) -> String {
        switch summary {
        case .managed: Strings.subscriptionManaged
        case .demo: Strings.subscriptionDemo
        case .trial(let endsAt, let renews):
            renews ? Strings.subscriptionTrialRenews(formatDate(endsAt)) : Strings.subscriptionTrialEnds(formatDate(endsAt))
        case .renews(let at): Strings.subscriptionRenews(formatDate(at))
        case .ends(let at): Strings.subscriptionEnds(formatDate(at))
        case .paymentIssue: Strings.subscriptionPaymentIssue
        case .inactive: Strings.subscriptionInactive
        }
    }
}

private extension WatermarkLook {
    var title: String {
        switch self {
        case .dark: Strings.watermarkLookDark
        case .yellow: Strings.watermarkLookYellow
        case .light: Strings.watermarkLookLight
        case .shadow: Strings.watermarkLookShadow
        }
    }
}

private extension SubtitleStyle {
    var title: String {
        switch self {
        case .classic: Strings.subtitleStyleClassic
        case .boxed: Strings.subtitleStyleBoxed
        case .words: Strings.subtitleStyleWords
        }
    }
}

private extension WatermarkPlacement {
    var title: String {
        switch self {
        case .wander: Strings.watermarkPlacementWander
        case .top: Strings.watermarkPlacementTop
        case .center: Strings.watermarkPlacementCenter
        }
    }
}

private extension Color {
    /// ARGB, `WatermarkLook`'un sakladığı biçim.
    init(argb: UInt32) {
        self.init(
            .sRGB,
            red: Double((argb >> 16) & 0xFF) / 255,
            green: Double((argb >> 8) & 0xFF) / 255,
            blue: Double(argb & 0xFF) / 255,
            opacity: Double((argb >> 24) & 0xFF) / 255
        )
    }
}

/// 9:16 bir kutu: ortada video karesi (sığdırılmış), çevresinde seçilen dolgu. Kare gelmediyse yatay
/// bir yer tutucu, ki düzen yine görülsün. Bulanıklık dışa aktarmadakiyle aynı oranda (Core Image).
private struct VerticalPreview: View {
    let fill: VerticalFill
    let frame: PreviewFrame?

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                fill == .white ? Color.white : Color.black
                if fill == .blur, let frame {
                    Image(decorative: frame.image, scale: 1)
                        .resizable()
                        .scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .blur(radius: VerticalFrame.blurSigma * proxy.size.width)
                        .clipped()
                    Color.black.opacity(1 - VerticalFrame.blurDim)
                }
                if let frame {
                    Image(decorative: frame.image, scale: 1)
                        .resizable()
                        .scaledToFit()
                } else {
                    LinearGradient(
                        colors: [Color(red: 0.18, green: 0.23, blue: 0.27), Color(red: 0.79, green: 0.83, blue: 0.85)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    .aspectRatio(16.0 / 9.0, contentMode: .fit)
                }
            }
        }
        .aspectRatio(VerticalFrame.aspect, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .accessibilityIdentifier("verticalPreview")
    }
}

extension VerticalFill {
    /// Seçicide görünen ad.
    var label: String {
        switch self {
        case .black: return Strings.verticalFillBlack
        case .white: return Strings.verticalFillWhite
        case .blur: return Strings.verticalFillBlur
        }
    }
}
