import AVFoundation
import SwiftUI

/// Tek pencere; hangi ekranın çizileceğine ``AccountState`` karar veriyor: giriş → ödeme → galeri.
/// Bir gezinme yığını bu kadar hedef için yalnızca dolaylılık eklerdi. Android ikizi: `MainActivity`.
@main
struct DMRandevuGaleriApp: App {

    private let account: AccountSession

    init() {
        ServiceLocator.start()
        account = ServiceLocator.account
        // Videos have sound worth hearing, and the operator should not have to notice the ring
        // switch to get it.
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    var body: some Scene {
        WindowGroup {
            ZStack {
                Color.black.ignoresSafeArea()
                switch account.state {
                case .checking:
                    CheckingView()
                case .unreachable:
                    UnreachableView(account: account)
                case .signedOut(let busy, let error):
                    LoginView(account: account, busy: busy, error: error)
                case .paywall(let me):
                    PaywallView(account: account, me: me)
                case .ready(_, let igId):
                    GalleryView(igId: igId, onSessionLost: { account.sessionLost() })
                        .id(igId)
                }
            }
            // Giriş ve kanal bağlama dönüşleri tarayıcı oturumunun kendisinden geliyor; bu, oturum
            // dışında (ör. Safari'de) açılmış bir sayfanın uygulamaya dönmesi için.
            .onOpenURL { url in
                guard let link = DeepLinks.parse(url) else { return }
                Task { await account.handle(link) }
            }
            .preferredColorScheme(.dark)
            .statusBarHidden()
        }
    }
}
