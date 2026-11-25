import SwiftUI

/// Ayarlar: hesap bilgisi, filigranın biçimi, şifre değiştirme, çıkış, gizlilik politikası ve sürüm.
///
/// FİLİGRAN: açıp kapatmak videonun yanındaki düğmede kalıyor (her video için düşünülen bir şey);
/// rengi ve yeri ise bir kere seçilip unutulan bir şey olduğu için burada.
///
/// NEDEN ALT SAYFA: uygulamanın başka hiçbir ayar ekranı yok ve tek amacı videoları gezmek olan bir
/// ekranın üstüne tam sayfa bir ekran eklemek gezinmeyi bozardı. Sağ üstteki dişli açıyor.
///
/// ŞİFRE: kişi yalnızca KENDİ şifresini değiştiriyor (sunucu hangi şifre olduğunu oturumdan biliyor).
/// Başarıda alanlar boşalıyor ve şifre hiçbir yerde saklanmıyor. Bir 401, kişinin kendi oturumunun
/// bittiği anlamına geliyor ve giriş ekranına dönülüyor; "mevcut şifre yanlış" ise sunucudan 400 ile
/// geliyor ve burada metniyle görünüyor.
///
/// ÇIKIŞ: önce sorulur, çünkü yanlışlıkla dokunulabilir ve geri dönüşü yeniden şifre girmektir.
struct SettingsView: View {

    let watermarkOn: Bool
    let onWatermarkStyle: (WatermarkStyle) -> Void
    let loadPreviewFrame: () async -> PreviewFrame?
    let subtitlesOn: Bool
    let onSubtitleStyle: (SubtitleStyle) -> Void
    /// "Otomatik paylaşım" bölümü için; yalnızca API paylaşımının açık olduğu hesapta verilir.
    let publishModel: GalleryViewModel?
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

    init(
        watermarkOn: Bool,
        watermarkStyle: WatermarkStyle,
        onWatermarkStyle: @escaping (WatermarkStyle) -> Void,
        loadPreviewFrame: @escaping () async -> PreviewFrame?,
        subtitlesOn: Bool,
        subtitleStyle: SubtitleStyle,
        onSubtitleStyle: @escaping (SubtitleStyle) -> Void,
        publishModel: GalleryViewModel? = nil,
        onLoggedOut: @escaping () -> Void,
        onSessionLost: @escaping () -> Void
    ) {
        self.watermarkOn = watermarkOn
        self.onWatermarkStyle = onWatermarkStyle
        self.loadPreviewFrame = loadPreviewFrame
        self.subtitlesOn = subtitlesOn
        self.onSubtitleStyle = onSubtitleStyle
        self.publishModel = publishModel
        self.onLoggedOut = onLoggedOut
        self.onSessionLost = onSessionLost
        _watermarkStyle = State(initialValue: watermarkStyle)
        _subtitleStyle = State(initialValue: subtitleStyle)
    }

    /// Yeni şifrenin asgari uzunluğu; sunucudaki kuralın (AdminCredentialsManager) aynısı.
    private static let minPasswordLength = 10

    /// Mağaza kayıtlarındaki (App Store, Play) gizlilik politikasının aynısı.
    ///
    /// NEDEN SABİT, sunucu adresinden türetilmiyor: giriş ekranında sunucu adresi değiştirilebiliyor
    /// (yerel deneme sunucusu gibi), ama politika her zaman şirketinki. İki mağaza da politikanın
    /// uygulamanın İÇİNDEN de açılabilmesini istiyor; yoksa inceleme reddediyor.
    private static let privacyPolicyURL = URL(string: "https://cheto.ai/privacy")!

    private let settings = ServiceLocator.settings!
    private let repository = ServiceLocator.repository!

    @State private var changing = false
    @State private var current = ""
    @State private var new = ""
    @State private var repeatNew = ""
    @State private var busy = false
    @State private var message: String?
    @State private var messageIsError = false
    @State private var confirmLogout = false

    @Environment(\.dismiss) private var dismiss

    private var mismatch: Bool { !repeatNew.isEmpty && new != repeatNew }
    private var canSubmit: Bool {
        !busy && !current.isEmpty && new.count >= Self.minPasswordLength && new == repeatNew
    }
    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent(Strings.settingsUser, value: settings.adminUsername)
                    LabeledContent(Strings.settingsInstagram, value: "@\(settings.igUsername)")
                }

                watermarkSection

                subtitleSection

                if let publishModel, let state = publishModel.publishState, state.enabled {
                    PublishSection(model: publishModel, state: state, onSessionLost: onSessionLost)
                }

                Section {
                    if !changing {
                        Button(Strings.settingsChangePassword) {
                            changing = true
                            message = nil
                        }
                        .accessibilityIdentifier("changePasswordButton")
                    } else {
                        SecureField(Strings.settingsCurrentPassword, text: $current)
                            .textContentType(.password)
                            .accessibilityIdentifier("currentPassword")
                        SecureField(Strings.settingsNewPassword, text: $new)
                            .textContentType(.newPassword)
                            .accessibilityIdentifier("newPassword")
                        SecureField(Strings.settingsRepeatPassword, text: $repeatNew)
                            .textContentType(.newPassword)
                            .accessibilityIdentifier("repeatPassword")
                        if mismatch {
                            Text(Strings.settingsPasswordMismatch)
                                .font(.footnote)
                                .foregroundStyle(.red)
                        }
                        HStack {
                            Button(Strings.cancel, role: .cancel) {
                                changing = false
                                current = ""; new = ""; repeatNew = ""
                            }
                            .disabled(busy)
                            Spacer()
                            Button(Strings.settingsChangePassword) { submit() }
                                .buttonStyle(.borderedProminent)
                                .disabled(!canSubmit)
                                .accessibilityIdentifier("submitPassword")
                        }
                    }
                    if let message {
                        Text(message)
                            .foregroundStyle(messageIsError ? Color.red : Color.accentColor)
                            .accessibilityIdentifier("settingsMessage")
                    }
                }

                Section {
                    Button(Strings.logout, role: .destructive) { confirmLogout = true }
                        .accessibilityIdentifier("logoutButton")
                }

                Section {
                    Link(Strings.settingsPrivacy, destination: Self.privacyPolicyURL)
                        .accessibilityIdentifier("privacyPolicyLink")
                }

                if !version.isEmpty {
                    Section {
                        LabeledContent(Strings.settingsVersion, value: version)
                    }
                }
            }
            // Kaydırınca klavye kapanıyor; altta duran düğmelere her zaman erişilebilsin.
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(Strings.settings)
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
                        await repository.logout()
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

    private func submit() {
        // Klavye kapanıyor: açık kalırsa altındaki "Çıkış yap" düğmesine dokunulamıyordu (şifre
        // alanları kalktığı hâlde klavye yerinde kalıyor).
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil
        )
        busy = true
        message = nil
        Task {
            defer { busy = false }
            do {
                try await repository.changePassword(current: current, new: new)
                current = ""; new = ""; repeatNew = ""
                changing = false
                message = Strings.settingsPasswordChanged
                messageIsError = false
            } catch is UnauthorizedError {
                // Oturum bitti: şifreyi değiştirmenin anlamı kalmadı, giriş ekranına dönülüyor.
                onSessionLost()
            } catch let error as PasswordChangeError {
                message = error.message
                messageIsError = true
            } catch {
                // Ağ yok: şifrenin değişip değişmediği belli değil, ama değişmediğini varsaymak güvenli.
                message = Strings.settingsPasswordFailed
                messageIsError = true
            }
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
