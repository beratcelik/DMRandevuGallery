import Foundation

/// Hand-rolled singletons. One user, one screen pair, a handful of dependencies — a DI framework
/// would cost more than it saves here.
@MainActor
enum ServiceLocator {

    private(set) static var settings: SettingsStore!
    /// Instagram girişinin anahtarı (Anahtarlık + çerez) ve bekleyen PKCE doğrulayıcısı.
    private(set) static var sessionStore: SessionStore!
    /// Giriş, abonelik ve çıkış; uygulamanın gövdesi hangi ekranı çizeceğini buradan okuyor.
    private(set) static var account: AccountSession!
    private(set) static var session: URLSession!
    private(set) static var repository: GalleryRepository!
    /// Trafik İhbar köprüsü. Galeri deposundan ayrı: başka bir sunucu, başka bir
    /// kimlik doğrulama ve 401'in bambaşka bir anlamı (bkz. IhbarRepository).
    private(set) static var ihbarRepository: IhbarRepository!
    /// Stretches the operator marked by hand, for clips the recognizer cannot place.
    static let manualMarks = ManualMarks()

    /// Videoların konuşması (altyazı, küfür filtresi); oynatma ve dışa aktarma aynı önbelleği kullanıyor.
    private(set) static var transcripts: Transcripts!
    /// Videoların caption'ı, konuşmasıyla birlikte; oynatmanın 5. saniyesinde arkada yazılıyor.
    private(set) static var captions: Captions!

    private(set) static var exporter: VideoExporter!
    private(set) static var downloader: Downloader!

    static func start() {
        guard repository == nil else { return }

        settings = SettingsStore()
        settings.forgetPasswordLogin()
        sessionStore = SessionStore()

        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 30
        configuration.httpCookieStorage = .shared
        configuration.httpCookieAcceptPolicy = .always
        configuration.httpShouldSetCookies = true
        // The server rejects bot-shaped User-Agents, so we announce ourselves explicitly instead of
        // relying on the default. The sign-in token rides as the `cheto_gallery` cookie (SessionStore).
        configuration.httpAdditionalHeaders = ["User-Agent": GalleryRepository.userAgent]
        session = URLSession(configuration: configuration)

        repository = GalleryRepository(session: session, settings: settings, sessionStore: sessionStore)
        repository.onSubscriptionRequired = {
            Task { @MainActor in ServiceLocator.account?.onSubscriptionRequired() }
        }
        account = AccountSession(repository: repository, session: sessionStore, settings: settings)
        ihbarRepository = IhbarRepository(session: session, settings: settings)
        transcripts = Transcripts(repository: repository, session: session)
        captions = Captions(repository: repository, transcripts: transcripts)
        // Oynatırken alınmışsa önbellekten, yoksa dışa aktarılan videonun kendi sesinden.
        exporter = VideoExporter(audioCensor: AudioCensor(), transcriber: transcripts)
        // Eski sürümlerin küfür filtresi için indirdiği konuşma modelleri artık kullanılmıyor.
        Task.detached(priority: .background) { AudioCensor.removeObsoleteSpeechModels() }
        downloader = Downloader(session: session, repository: repository, exporter: exporter)
    }
}
