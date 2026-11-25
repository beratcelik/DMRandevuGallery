import Foundation

/// Hand-rolled singletons. One user, one screen pair, a handful of dependencies — a DI framework
/// would cost more than it saves here.
@MainActor
enum ServiceLocator {

    private(set) static var settings: SettingsStore!
    private(set) static var cookies: CookieStore!
    private(set) static var session: URLSession!
    private(set) static var repository: GalleryRepository!
    /// Trafik İhbar köprüsü. Galeri deposundan ayrı: başka bir sunucu, başka bir
    /// kimlik doğrulama ve 401'in bambaşka bir anlamı (bkz. IhbarRepository).
    private(set) static var ihbarRepository: IhbarRepository!
    /// Stretches the operator marked by hand, for clips the recognizer cannot place.
    static let manualMarks = ManualMarks()

    /// Videoların konuşması (altyazı, küfür filtresi); oynatma ve dışa aktarma aynı önbelleği kullanıyor.
    private(set) static var transcripts: Transcripts!

    private(set) static var exporter: VideoExporter!
    private(set) static var downloader: Downloader!

    static func start() {
        guard repository == nil else { return }

        settings = SettingsStore()
        cookies = CookieStore()

        let configuration = URLSessionConfiguration.default
        configuration.timeoutIntervalForRequest = 30
        configuration.httpCookieStorage = .shared
        configuration.httpCookieAcceptPolicy = .always
        configuration.httpShouldSetCookies = true
        // The login route rejects bot-shaped User-Agents, so we announce ourselves explicitly
        // instead of relying on the default.
        configuration.httpAdditionalHeaders = ["User-Agent": GalleryRepository.userAgent]
        session = URLSession(configuration: configuration)

        repository = GalleryRepository(session: session, settings: settings, cookies: cookies)
        ihbarRepository = IhbarRepository(session: session, settings: settings)
        transcripts = Transcripts(repository: repository, session: session)
        // Oynatırken alınmışsa önbellekten, yoksa dışa aktarılan videonun kendi sesinden.
        exporter = VideoExporter(audioCensor: AudioCensor(), transcriber: transcripts)
        // Eski sürümlerin küfür filtresi için indirdiği konuşma modelleri artık kullanılmıyor.
        Task.detached(priority: .background) { AudioCensor.removeObsoleteSpeechModels() }
        downloader = Downloader(session: session, repository: repository, exporter: exporter)
    }
}
