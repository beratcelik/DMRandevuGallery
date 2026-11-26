import Foundation

/// Every call the app makes against the DMRandevu server.
///
/// Instagram ile giriş (sunucu: routes/galleryAppRoutes.js) bir anahtar veriyor; anahtar paylaşılan
/// çerez kavanozunda `cheto_gallery` çerezi olarak duruyor (bkz. ``SessionStore``) ve her isteğe
/// URLSession tarafından ekleniyor. Galeri yolları (/admin/media-gallery-page, /admin/media-proxy, …)
/// aynı anahtarla, yalnızca o Instagram hesabı için açılıyor; abonelik yoksa 402 dönüyor.
final class GalleryRepository {

    /// The server rejects bot-shaped User-Agents (curl/python/java/…), so we announce
    /// ourselves explicitly instead of relying on the default.
    static let userAgent = "DMRandevuGaleri/1.0 (iOS)"

    private let session: URLSession
    private let settings: SettingsStore
    private let sessionStore: SessionStore
    private let decoder = JSONDecoder()

    /// Bir galeri yolu 402 dediğinde: abonelik az önce bitmiş olabilir, hesap yeniden yoklanıyor
    /// (Android'de bu işi ağ ara katmanı yapıyor).
    var onSubscriptionRequired: (@Sendable () -> Void)?

    init(session: URLSession, settings: SettingsStore, sessionStore: SessionStore) {
        self.session = session
        self.settings = settings
        self.sessionStore = sessionStore
    }

    private var base: String {
        var url = settings.baseURL
        while url.hasSuffix("/") { url.removeLast() }
        return url
    }

    /// URL that streams a CDN video through the server-side proxy (Range-capable). Nil when the
    /// stored server address is not a usable one.
    func proxyURL(_ rawURL: String) -> URL? {
        endpoint("/admin/media-proxy", query: [URLQueryItem(name: "url", value: rawURL)])
    }

    /// One endpoint on the server. Nil only if the (debug-only) server override is not a URL.
    private func endpoint(_ path: String, query: [URLQueryItem] = []) -> URL? {
        guard var components = URLComponents(string: base + path) else { return nil }
        if !query.isEmpty { components.queryItems = query }
        return components.url
    }

    private func require(_ url: URL?) throws -> URL {
        guard let url else { throw InvalidServerAddressError() }
        return url
    }

    /// Sunucunun alan adı: anahtarın çerezi buna bağlanıyor.
    var serverHost: String? { URL(string: base)?.host }

    // MARK: - Instagram ile giriş, hesap ve abonelik (/api/gallery/v1)

    /// Giriş adresi: PKCE challenge'ına bağlı bir Instagram yetkilendirme sayfası.
    func startSignIn(challenge: String) async throws -> URL {
        let (data, status) = try await postJSON("/api/gallery/v1/auth/start", ["challenge": challenge])
        if status == 503 { throw SignInClosedError() }
        let start = try decodeAccount(SignInStart.self, data, status)
        guard let url = URL(string: start.url) else { throw AccountRequestError(status: status, serverMessage: nil) }
        return url
    }

    /// Tarayıcıdan dönen kod + doğrulayıcı → anahtar ve hesap.
    func exchangeCode(_ code: String, verifier: String, deviceName: String) async throws -> SignedIn {
        let (data, status) = try await postJSON(
            "/api/gallery/v1/auth/token", ["code": code, "verifier": verifier, "deviceName": deviceName]
        )
        return try decodeAccount(SignedIn.self, data, status)
    }

    /// Yalnızca mağaza incelemesinin demo hesabı için: kullanıcı adı ve şifre.
    func demoSignIn(username: String, password: String, deviceName: String) async throws -> SignedIn {
        let (data, status) = try await postJSON(
            "/api/gallery/v1/auth/password",
            ["username": username, "password": password, "deviceName": deviceName]
        )
        if status == 401 || status == 404 { throw BadLoginError() }
        return try decodeAccount(SignedIn.self, data, status)
    }

    /// Hesap, kanallar ve abonelik. 401 → oturum bitti.
    func me() async throws -> Me {
        let url = try require(endpoint("/api/gallery/v1/me"))
        let (data, response) = try await session.data(from: url)
        return try decodeAccount(Me.self, data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    /// WhatsApp/Messenger bağlama sayfasına tek kullanımlık bağlantı (tarayıcıda açılacak).
    func webSession(path: String) async throws -> URL {
        let (data, status) = try await postJSON("/api/gallery/v1/web-session", ["path": path])
        let web = try decodeAccount(WebSession.self, data, status)
        guard let url = URL(string: web.url) else { throw AccountRequestError(status: status, serverMessage: nil) }
        return url
    }

    /// StoreKit'in işlemini sunucuya doğrulatır (sunucu App Store Server API'ye soruyor).
    func verifyApplePurchase(transactionId: String) async throws -> Subscription {
        let (data, status) = try await postJSON(
            "/api/gallery/v1/billing/apple", ["transactionId": transactionId], timeout: 60
        )
        return try decodeAccount(SubscriptionResponse.self, data, status).subscription
    }

    /// Çıkış: sunucudaki anahtarı iptal etmeyi DENER, her durumda yerelini siler. Çıkış ağın
    /// varlığına bağlı bir şey olmamalı.
    func logout() async {
        _ = try? await postJSON("/api/gallery/v1/auth/logout", [:])
        sessionStore.clearToken()
    }

    private func postJSON(
        _ path: String,
        _ body: [String: String],
        timeout: TimeInterval = 30
    ) async throws -> (Data, Int) {
        var request = URLRequest(url: try require(endpoint(path)))
        request.httpMethod = "POST"
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        request.timeoutInterval = timeout
        let (data, response) = try await session.data(for: request)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }

    private func decodeAccount<T: Decodable>(_ type: T.Type, _ data: Data, _ status: Int) throws -> T {
        if status == 401 { throw UnauthorizedError() }
        guard (200..<300).contains(status) else {
            let reason = try? decoder.decode(CaptionError.self, from: data)
            throw AccountRequestError(status: status, serverMessage: reason?.reason)
        }
        return try decoder.decode(type, from: data)
    }

    func loadPage(igId: String, offset: Int, limit: Int) async throws -> GalleryPage {
        let url = try require(
            endpoint("/admin/media-gallery-page", query: [
                URLQueryItem(name: "igId", value: igId),
                URLQueryItem(name: "offset", value: String(offset)),
                URLQueryItem(name: "limit", value: String(limit))
            ])
        )
        let (data, response) = try await session.data(from: url)
        try check((response as? HTTPURLResponse)?.statusCode ?? 0)
        return try decoder.decode(GalleryPage.self, from: data)
    }

    /// Deletes the whole conversation. A 404 means it is already gone — same end state.
    /// `seenUntil` is the conversation's `lastCustomerAt` as this phone loaded it. The server
    /// refuses (409, ``ConversationChangedError``) when the customer has written since.
    func deleteConversation(salonId: String, clientId: String, seenUntil: Int64?) async throws {
        let query = seenUntil.map { [URLQueryItem(name: "seenUntil", value: String($0))] } ?? []
        var request = URLRequest(
            url: try require(endpoint("/admin/conversation/\(salonId)/\(clientId)", query: query))
        )
        request.httpMethod = "DELETE"
        let (_, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 { throw UnauthorizedError() }
        if status == 409 { throw ConversationChangedError() }
        if !(200..<300).contains(status) && status != 404 { throw HTTPStatusError(code: status) }
    }

    /// OpenAI-backed caption; slow enough (10-30 s) to need its own read timeout.
    /// `transcript`: videodaki konuşma, altyazı için zaten yazıya dökülmüş hâli (bkz. ``Captions``).
    func generateCaption(
        salonId: String,
        clientId: String,
        rawMediaURL: String,
        manualExplanation: String? = nil,
        transcript: String? = nil
    ) async throws -> String {
        var payload: [String: String] = [
            "salonId": salonId,
            "clientId": clientId,
            "mediaUrl": rawMediaURL
        ]
        if let manualExplanation, !manualExplanation.trimmingCharacters(in: .whitespaces).isEmpty {
            payload["manualExplanation"] = manualExplanation
        }
        if let transcript, !transcript.trimmingCharacters(in: .whitespaces).isEmpty {
            payload["transcript"] = transcript
        }

        var request = URLRequest(url: try require(endpoint("/admin/generate-caption")))
        request.httpMethod = "POST"
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        request.timeoutInterval = 90

        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 { throw UnauthorizedError() }
        if !(200..<300).contains(status) {
            // Sunucu neden üretemediğini gövdede yazıyor ("Conversation not found", "No
            // conversation messages found", model hatası). Eskiden yalnızca durum kodu
            // taşınıyordu, sayfada da tek bir "üretilemedi" kalıyordu: arızanın nedeni
            // yalnızca sunucu günlüğünden okunabiliyordu.
            let reason = (try? decoder.decode(CaptionError.self, from: data))?.reason
            throw CaptionFailedError(status: status, serverMessage: reason)
        }
        return try decoder.decode(CaptionResponse.self, from: data).caption
    }

    /// `audio` (bir videonun ses izi, m4a) içindeki konuşma, zamanlı kelimeler olarak: altyazının
    /// hammaddesi.
    ///
    /// NEDEN SUNUCUDA: telefonda çalışabilen whisper modelleri ya yanlış yazıyordu (small, gerçek bir
    /// klipte "Suzuki Swift" yerine "suzu ki svift") ya da 30 saniyelik bir videoyu dakikalarca
    /// işliyordu (medium) — oynatırken gösterilen bir altyazı için ikisi de olmaz. Sunucu sesi OpenAI'a
    /// veriyor ve birkaç saniyede noktalamalı metni zamanlarıyla döndürüyor.
    func transcribe(salonId: String, audio: URL) async throws -> [TimedWord] {
        var request = URLRequest(url: try require(endpoint(
            "/admin/transcribe", query: [URLQueryItem(name: "salonId", value: salonId)]
        )))
        request.httpMethod = "POST"
        request.setValue("audio/mp4", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 150

        let (data, response) = try await session.upload(for: request, fromFile: audio)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 { throw UnauthorizedError() }
        if !(200..<300).contains(status) {
            let reason = (try? decoder.decode(CaptionError.self, from: data))?.reason
            throw TranscriptionFailedError(status: status, serverMessage: reason)
        }
        return try decoder.decode(TranscriptResponse.self, from: data).words.map {
            TimedWord(text: $0.text, startUs: $0.startMs * 1_000, endUs: $0.endMs * 1_000)
        }
    }

    // MARK: - API ile paylaşım ("Planla"), sunucuda routes/galleryPublishRoutes.js

    /// Pencere, sıra ve paylaşımın şu an çalışıp çalışmadığı.
    func publishState(igId: String) async throws -> PublishState {
        let url = try require(endpoint("/admin/gallery-publish", query: [URLQueryItem(name: "igId", value: igId)]))
        let (data, response) = try await session.data(for: URLRequest(url: url))
        return try decodePublish(PublishState.self, data, response)
    }

    func savePublishWindow(igId: String, window: PublishWindow) async throws -> PublishState {
        var request = URLRequest(url: try require(endpoint(
            "/admin/gallery-publish/window", query: [URLQueryItem(name: "igId", value: igId)]
        )))
        request.httpMethod = "PUT"
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(window)
        let (data, response) = try await session.data(for: request)
        return try decodePublish(PublishState.self, data, response)
    }

    /// Dışa aktarılmış videoyu sunucuya yükler, sonra açıklamasıyla sıraya ekler.
    ///
    /// NEDEN İKİ İSTEK: sunucuda çok parçalı gövde ayrıştırıcısı yok ve açıklama bir başlığa
    /// sığmıyor. Video önce ham gövde olarak diske akıyor (altyazıdaki ses yüklemesiyle aynı yol),
    /// onu adıyla anan JSON ikinci istekte geliyor. Sıraya eklenmeyen yükleme sunucuda altı saat
    /// sonra siliniyor.
    func enqueueForPublish(
        igId: String,
        video: URL,
        caption: String,
        salonId: String,
        clientId: String
    ) async throws -> PublishEnqueued {
        var upload = URLRequest(url: try require(endpoint(
            "/admin/gallery-publish/upload", query: [URLQueryItem(name: "igId", value: igId)]
        )))
        upload.httpMethod = "POST"
        upload.setValue("video/mp4", forHTTPHeaderField: "Content-Type")
        upload.timeoutInterval = 300
        let (uploadData, uploadResponse) = try await session.upload(for: upload, fromFile: video)
        let uploaded = try decodePublish(PublishUpload.self, uploadData, uploadResponse)

        var request = URLRequest(url: try require(endpoint("/admin/gallery-publish/queue")))
        request.httpMethod = "POST"
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "igId": igId,
            "uploadId": uploaded.uploadId,
            "caption": caption,
            "salonId": salonId,
            "clientId": clientId
        ])
        let (data, response) = try await session.data(for: request)
        return try decodePublish(PublishEnqueued.self, data, response)
    }

    /// Henüz paylaşılmaya başlamamış bir videoyu sıradan çıkarır (biteni listeden siler).
    func removeFromPublishQueue(igId: String, itemId: String) async throws -> PublishState {
        var request = URLRequest(url: try require(endpoint(
            "/admin/gallery-publish/queue/\(itemId)", query: [URLQueryItem(name: "igId", value: igId)]
        )))
        request.httpMethod = "DELETE"
        let (data, response) = try await session.data(for: request)
        return try decodePublish(PublishState.self, data, response)
    }

    /// Sıradaki bir videonun açıklamasını değiştirir. Paylaşım başlamışsa sunucu 409 ile reddediyor.
    func updatePublishCaption(igId: String, itemId: String, caption: String) async throws -> PublishState {
        var request = URLRequest(url: try require(endpoint(
            "/admin/gallery-publish/queue/\(itemId)", query: [URLQueryItem(name: "igId", value: igId)]
        )))
        request.httpMethod = "PATCH"
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: ["caption": caption])
        let (data, response) = try await session.data(for: request)
        return try decodePublish(PublishState.self, data, response)
    }

    /// Paylaşım yollarının cevabı. 403 `not_enabled` ve 404 (bu yolu bilmeyen eski sunucu) aynı
    /// şey: bu hesapta düğme olmamalı. Gerisi sunucunun Türkçe cümlesiyle ``PublishFailedError``.
    private func decodePublish<T: Decodable>(_ type: T.Type, _ data: Data, _ response: URLResponse) throws -> T {
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 { throw UnauthorizedError() }
        if (200..<300).contains(status) { return try decoder.decode(type, from: data) }
        let reason = try? decoder.decode(CaptionError.self, from: data)
        if status == 404 && reason?.message == nil { throw PublishDisabledError() }
        if status == 403 && reason?.error == "not_enabled" { throw PublishDisabledError() }
        throw PublishFailedError(status: status, serverMessage: reason?.reason)
    }

    /// Anahtarın çerezi, AVFoundation'ın vekil adresten video akıtabilmesi için.
    func sessionCookies() -> [HTTPCookie] {
        guard let url = URL(string: base) else { return [] }
        return sessionStore.cookies(for: url)
    }

    /// Maps the server's 401 onto a typed failure the UI reacts to; everything else is generic.
    private func check(_ status: Int) throws {
        if status == 401 { throw UnauthorizedError() }
        if status == 402 {
            onSubscriptionRequired?()
            throw SubscriptionRequiredError()
        }
        if !(200..<300).contains(status) { throw HTTPStatusError(code: status) }
    }
}
