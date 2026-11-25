import AuthenticationServices
import SwiftUI

/// Mağaza kayıtlarındaki politika ve koşullar; iki mağaza da uygulamanın içinden açılmasını istiyor.
enum LegalLinks {
    static let privacy = URL(string: "https://cheto.ai/privacy")!
    static let terms = URL(string: "https://cheto.ai/terms")!
}

/// Giriş: yalnızca "Instagram ile giriş yap". Sunucu adresi, kullanıcı adı ve şifre sorulmuyor;
/// sunucu her zaman cheto.ai ve hesap Instagram'dan geliyor. Android ikizi: `LoginScreen.kt`.
///
/// DEMO GİRİŞİ: mağaza incelemesi Instagram hesabı açamıyor; onlara verilen demo kullanıcı adı ve
/// şifresi logoya uzun basınca açılan pencereye yazılıyor. Sıradan kullanıcı onu hiç görmüyor.
struct LoginView: View {

    let account: AccountSession
    let busy: Bool
    let error: SignInError?

    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @State private var demoOpen = false
    @State private var demoUser = ""
    @State private var demoPassword = ""

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                Spacer(minLength: 60)
                AppMark()
                    .onLongPressGesture { demoOpen = true }
                    .accessibilityIdentifier("loginLogo")

                Text(Strings.loginTitle)
                    .font(.largeTitle.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.top, 20)
                Text(Strings.loginTagline)
                    .font(.body)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white.opacity(0.75))
                    .padding(.top, 8)

                Button {
                    Task {
                        await account.signIn { url in
                            try await webAuthenticationSession.authenticate(
                                using: url,
                                callback: .customScheme(DeepLinks.scheme),
                                preferredBrowserSession: .shared,
                                additionalHeaderFields: [:]
                            )
                        }
                    }
                } label: {
                    HStack {
                        if busy { ProgressView().tint(.black).padding(.trailing, 8) }
                        Text(Strings.loginInstagram).font(.headline)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                }
                .foregroundStyle(.black)
                .background(.white, in: .rect(cornerRadius: 14))
                .disabled(busy)
                .accessibilityIdentifier("loginInstagram")
                .padding(.top, 40)

                Text(Strings.loginInstagramHint)
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white.opacity(0.6))
                    .padding(.top, 12)

                if let error {
                    Text(signInErrorText(error))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.red)
                        .padding(.top, 20)
                        .accessibilityIdentifier("loginError")
                }

                Text(Strings.loginTermsNotice)
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white.opacity(0.5))
                    .padding(.top, 40)
                HStack(spacing: 20) {
                    Link(Strings.termsOfUse, destination: LegalLinks.terms)
                    Link(Strings.settingsPrivacy, destination: LegalLinks.privacy)
                }
                .font(.footnote)
                .padding(.top, 8)
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 24)
        }
        .alert(Strings.loginDemoTitle, isPresented: $demoOpen) {
            // Uyarı penceresindeki alanlar kimlik taşımıyor (yalnızca düğmeler); UI testleri onları
            // pencerenin içinde arıyor.
            TextField(Strings.loginUsername, text: $demoUser)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            SecureField(Strings.loginPassword, text: $demoPassword)
            Button(Strings.loginSubmit) {
                let user = demoUser, password = demoPassword
                demoPassword = ""
                Task { await account.demoSignIn(username: user, password: password) }
            }
            .accessibilityIdentifier("demoSubmit")
            Button(Strings.cancel, role: .cancel) { demoPassword = "" }
        }
    }
}

func signInErrorText(_ error: SignInError) -> String {
    switch error {
    case .network: Strings.loginErrorNetwork
    case .closed: Strings.loginErrorClosed
    case .expired: Strings.loginErrorExpired
    case .badLogin: Strings.loginErrorBadLogin
    case .noInstagram: Strings.loginErrorNoInstagram
    case .server(let message): message
    }
}

/// Uygulamanın simgesi: bir DM balonu ve içinde oynat üçgeni, mavi zeminde.
private struct AppMark: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(red: 0x3D / 255, green: 0x5A / 255, blue: 0xFE / 255))
            Image(systemName: "bubble.left.fill")
                .font(.system(size: 52))
                .foregroundStyle(.white)
            Image(systemName: "play.fill")
                .font(.system(size: 20))
                .foregroundStyle(Color(red: 0x3D / 255, green: 0x5A / 255, blue: 0xFE / 255))
                .offset(x: 2, y: -3)
        }
        .frame(width: 96, height: 96)
        // Tek bir öğe: içindeki simgeler okunmuyor, ama logo bulunabilir kalıyor (UI testleri gizli
        // demo girişini ona uzun basarak açıyor).
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Strings.loginTitle)
        .accessibilityAddTraits(.isImage)
    }
}

/// Saklı anahtar sunucuya soruluyor.
struct CheckingView: View {
    var body: some View {
        VStack(spacing: 16) {
            ProgressView().tint(.white)
            Text(Strings.checkingSession).foregroundStyle(.white)
        }
    }
}

/// Anahtar var ama sunucuya ulaşılamadı: oturum kapatılmıyor, yeniden deneniyor.
struct UnreachableView: View {
    let account: AccountSession

    var body: some View {
        VStack(spacing: 12) {
            Text(Strings.unreachableTitle).font(.title2.weight(.semibold)).foregroundStyle(.white)
            Text(Strings.unreachableBody)
                .multilineTextAlignment(.center)
                .foregroundStyle(.white.opacity(0.7))
            Button(Strings.retry) { account.refresh() }
                .buttonStyle(.borderedProminent)
                .padding(.top, 12)
            Button(Strings.logout) { Task { await account.logout() } }
                .foregroundStyle(.white.opacity(0.7))
        }
        .padding(28)
    }
}
