import AuthenticationServices
import Foundation
import Observation
import StoreKit
import UIKit

/// Hesabın tek sahibi: Instagram ile giriş, oturumun yoklanması, abonelik ve çıkış. Uygulamanın gövdesi
/// `state`'i çiziyor (giriş → ödeme → galeri). Android ikizi: `AccountSession.kt`.
///
/// GİRİŞ AKIŞI: PKCE doğrulayıcısı diske yazılıyor (``SessionStore/pendingVerifier``), sunucu bir
/// Instagram yetkilendirme adresi veriyor, adres `ASWebAuthenticationSession`'da açılıyor. Instagram'dan
/// sonra sunucu `ai.cheto.gallery://auth?code=…` adresine gidiyor; oturum onu yakalayıp geri veriyor ve
/// kod doğrulayıcıyla bir anahtara bozduruluyor. Kod tek başına işe yaramıyor.
///
/// NEDEN `ASWebAuthenticationSession`: Meta girişini gömülü bir web görünümünde yasaklıyor ve orada
/// kişinin Safari'deki Instagram oturumu da yok. Bu oturum Safari'nin çerezlerini paylaşıyor.
@MainActor
@Observable
final class AccountSession {

    private(set) var state: AccountState
    /// Ekranda kısa süre görünen cümle (kanal bağlama sonucu, satın alma sonucu).
    var notice: String?
    /// Bir satın alma sunucuda doğrulanırken (ödeme ekranındaki düğme bekliyor).
    private(set) var verifying = false

    @ObservationIgnored private let repository: GalleryRepository
    @ObservationIgnored private let session: SessionStore
    @ObservationIgnored private let settings: SettingsStore
    @ObservationIgnored let billing = StoreBilling()
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var verifyTask: Task<Void, Never>?
    @ObservationIgnored private var updatesTask: Task<Void, Never>?

    init(repository: GalleryRepository, session: SessionStore, settings: SettingsStore) {
        self.repository = repository
        self.session = session
        self.settings = settings
        state = session.token == nil ? .signedOut() : .checking
        session.restoreCookie(host: repository.serverHost)
        updatesTask = billing.listen { [weak self] transaction in
            await self?.verify(transaction, silent: true)
        }
        if session.token != nil { refresh() }
    }

    var me: Me? { state.me }

    private var deviceName: String { "Apple \(UIDevice.current.model)" }

    // MARK: - Giriş

    /// Instagram girişi. `authenticate` yetkilendirme adresini tarayıcı oturumunda açıp dönen
    /// adresi veriyor (SwiftUI'nin `webAuthenticationSession`'ı).
    func signIn(authenticate: (URL) async throws -> URL) async {
        if case .signedOut(true, _) = state { return }
        state = .signedOut(busy: true)
        do {
            let verifier = Pkce.newVerifier()
            session.pendingVerifier = verifier
            let url = try await repository.startSignIn(challenge: Pkce.challenge(verifier))
            let callback = try await authenticate(url)
            guard let link = DeepLinks.parse(callback) else {
                state = .signedOut(error: .expired)
                return
            }
            await handle(link)
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            // Kişi vazgeçti: hata değil.
            state = .signedOut()
        } catch is SignInClosedError {
            state = .signedOut(error: .closed)
        } catch {
            state = .signedOut(error: .network)
        }
    }

    /// Mağaza incelemesinin demo hesabı (giriş ekranında logoya uzun basınca).
    func demoSignIn(username: String, password: String) async {
        state = .signedOut(busy: true)
        do {
            signedIn(try await repository.demoSignIn(
                username: username.trimmingCharacters(in: .whitespaces), password: password, deviceName: deviceName
            ))
        } catch is BadLoginError {
            state = .signedOut(error: .badLogin)
        } catch let error as AccountRequestError {
            state = .signedOut(error: error.serverMessage.map(SignInError.server) ?? .network)
        } catch {
            state = .signedOut(error: .network)
        }
    }

    /// Tarayıcıdan dönen bağlantı (giriş oturumundan ya da `onOpenURL`'den).
    func handle(_ link: DeepLinks.Link) async {
        switch link {
        case .auth(let code):
            await redeem(code)
        case .return(let message, let error):
            if case .signedOut = state {
                // Girişin kendisi tarayıcıda reddedildi (ör. izin verilmedi).
                state = .signedOut(error: error.map(SignInError.server))
            } else {
                if let text = error ?? message { notice = text }
                // Bir kanal bağlandı ya da koptu: Ayarlar'daki satırlar yenilensin.
                refresh()
            }
        }
    }

    private func redeem(_ code: String) async {
        guard let verifier = session.pendingVerifier else {
            // Aynı bağlantı ikinci kez geldiyse ve giriş zaten bittiyse söylenecek bir şey yok;
            // girişteyken ise giriş yarım kalmış demek.
            if case .signedOut = state { state = .signedOut(error: .expired) }
            return
        }
        state = .signedOut(busy: true)
        defer { session.pendingVerifier = nil }
        do {
            signedIn(try await repository.exchangeCode(code, verifier: verifier, deviceName: deviceName))
        } catch let error as AccountRequestError {
            // 400 invalid_code: kod zaten kullanılmış ya da süresi dolmuş.
            state = .signedOut(error: error.status == 400 ? .expired : error.serverMessage.map(SignInError.server) ?? .network)
        } catch {
            state = .signedOut(error: .network)
        }
    }

    private func signedIn(_ result: SignedIn) {
        session.store(token: result.token, host: repository.serverHost)
        apply(result.me)
    }

    // MARK: - Yoklama

    /// Hesabı, kanalları ve aboneliği sunucudan yeniden okur.
    func refresh() {
        guard session.token != nil else {
            state = .signedOut()
            return
        }
        if refreshTask != nil { return }
        if state == .unreachable { state = .checking }
        refreshTask = Task {
            defer { refreshTask = nil }
            do {
                apply(try await repository.me())
            } catch is UnauthorizedError {
                signOutLocally()
            } catch {
                // Galeri ya da ödeme ekranı açıksa olduğu gibi kalıyor; yalnızca açılışta bekleniyorsa.
                if state == .checking { state = .unreachable }
            }
        }
    }

    private func apply(_ me: Me) {
        settings.igUsername = me.account.igUsername ?? ""
        let next = AccountGate.route(me)
        let wasPaywall: Bool = if case .paywall = state { true } else { false }
        state = next
        // Ödenmiş ama sunucuya hiç ulaşmamış bir işlem (uygulama ödemeden hemen sonra kapandı, ağ
        // yoktu) ödeme ekranına her girişte sessizce yeniden gösteriliyor.
        if case .paywall = next, !wasPaywall {
            Task { await restore(silent: true) }
        }
    }

    /// Galeri yolu 402 dedi; abonelik az önce bitmiş olabilir.
    func onSubscriptionRequired() {
        if case .ready = state { refresh() }
    }

    /// Ekranlardan biri oturumun bittiğini düşünüyor (bir 401): anahtar hemen silinmiyor, önce /me ile
    /// soruluyor. 401 her zaman "oturumun bitti" demek değil (medya vekili Meta'nın cevabını
    /// iletebiliyordu); oturumu yalnızca /me'nin 401'i bitirir.
    func sessionLost() {
        guard session.token != nil else {
            state = .signedOut()
            return
        }
        if verifyTask != nil { return }
        verifyTask = Task {
            defer { verifyTask = nil }
            do {
                apply(try await repository.me())
            } catch is UnauthorizedError {
                signOutLocally()
            } catch {
                // Ağ yok ya da sunucu cevap vermedi: oturum açık kalıyor.
            }
        }
    }

    /// Anahtar gerçekten geçersiz: girişe dönülüyor.
    func signOutLocally() {
        session.clearToken()
        state = .signedOut()
    }

    /// Sunucudaki anahtarı iptal eder (deneyerek) ve girişe döner.
    func logout() async {
        await repository.logout()
        settings.igUsername = ""
        state = .signedOut()
    }

    // MARK: - Abonelik

    /// SwiftUI'nin satın alma eyleminin sonucu (ödeme ekranından).
    func purchased(_ result: Product.PurchaseResult) async {
        switch StoreBilling.outcome(of: result) {
        case .purchased(let transaction): await verify(transaction, silent: false)
        case .pending: notice = Strings.paywallPending
        case .cancelled: break
        case .failed: notice = Strings.paywallFailed
        }
    }

    /// Bu Apple kimliğindeki abonelikleri sunucuya yeniden gösterir. `silent` ise yalnızca
    /// bitirilmemişleri ve hiçbir cümle söylemeden.
    func restore(silent: Bool = false) async {
        let transactions: [Transaction]?
        if silent {
            transactions = await billing.unfinishedTransactions()
        } else {
            transactions = await billing.restoredTransactions()
        }
        guard let transactions else {
            if !silent { notice = Strings.paywallStoreUnavailable }
            return
        }
        if transactions.isEmpty {
            if !silent { notice = Strings.paywallNothingToRestore }
            return
        }
        for transaction in transactions { await verify(transaction, silent: silent) }
    }

    private func verify(_ transaction: Transaction, silent: Bool) async {
        // Girişsizken gelen bir yenileme: bitirilmeden bekliyor, giriş yapılınca ödeme ekranı gösteriyor.
        guard let current = me else { return }
        verifying = true
        defer { verifying = false }
        do {
            let subscription = try await repository.verifyApplePurchase(transactionId: String(transaction.id))
            await transaction.finish()
            apply(Me(account: current.account, channels: current.channels, subscription: subscription))
        } catch is UnauthorizedError {
            sessionLost()
        } catch let error as AccountRequestError {
            if !silent { notice = error.serverMessage ?? Strings.paywallVerifyFailed }
        } catch {
            if !silent { notice = Strings.paywallVerifyFailed }
        }
    }
}
