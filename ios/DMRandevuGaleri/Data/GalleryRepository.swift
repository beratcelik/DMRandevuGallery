import Foundation

/// Every call the app makes against the DMRandevu admin API. All endpoints are gated by the
/// express-session cookie, which `URLSession`'s shared cookie jar carries automatically.
final class GalleryRepository {

    /// The login route rejects bot-shaped User-Agents (curl/python/java/…), so we announce
    /// ourselves explicitly instead of relying on the default.
    static let userAgent = "DMRandevuGaleri/1.0 (iOS)"

    private let session: URLSession
    private let settings: SettingsStore
    private let cookies: CookieStore
    private let decoder = JSONDecoder()

    /// Blocks the redirect on the login route. Kept as one long-lived object because a task
    /// delegate is held weakly for the life of the task only.
    private let redirectBlocker = RedirectBlocker()

    init(session: URLSession, settings: SettingsStore, cookies: CookieStore) {
        self.session = session
        self.settings = settings
        self.cookies = cookies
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

    /// One endpoint on the configured server.
    ///
    /// The address is whatever the operator typed on the login screen, so it can perfectly well be
    /// something that is not a URL at all. Every one of these used to be a force unwrap, which
    /// turned a typo into a crash.
    private func endpoint(_ path: String, query: [URLQueryItem] = []) -> URL? {
        guard var components = URLComponents(string: base + path) else { return nil }
        if !query.isEmpty { components.queryItems = query }
        return components.url
    }

    private func require(_ url: URL?) throws -> URL {
        guard let url else { throw InvalidServerAddressError() }
        return url
    }

    /// The login route answers with a 302 either way, so success is decided by the Location
    /// header — redirects must stay off or we would follow it and lose that signal.
    func login(baseURL: String, username: String, password: String) async throws -> Bool {
        var trimmed = baseURL
        while trimmed.hasSuffix("/") { trimmed.removeLast() }
        // Checked before it is stored, so a typo cannot be persisted and break the next launch.
        guard let url = URL(string: "\(trimmed)/admin/auth/login"),
              url.scheme != nil, url.host != nil else {
            throw InvalidServerAddressError()
        }
        settings.baseURL = baseURL

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = formBody(["username": username, "password": password])

        // The Set-Cookie on this very 302 is what the cookie jar stores.
        let (_, response) = try await session.data(for: request, delegate: redirectBlocker)
        guard let http = response as? HTTPURLResponse else { return false }
        let location = http.value(forHTTPHeaderField: "Location") ?? ""
        let redirected = (300..<400).contains(http.statusCode)
        return redirected && !location.contains("/admin/login")
    }

    /// Account identifier → Instagram id.
    ///
    /// A numeric entry is already an id and is used as-is — the same passthrough the server does.
    /// That also means the app can talk to a server that does not carry the resolve endpoint yet,
    /// as long as the id is typed instead of the @handle.
    func resolveAccount(_ igUsername: String) async throws -> ResolveResponse {
        var account = igUsername.trimmingCharacters(in: .whitespaces)
        if account.hasPrefix("@") { account.removeFirst() }
        if !account.isEmpty, account.allSatisfy(\.isNumber) {
            return ResolveResponse(igId: account, username: account)
        }

        let url = try require(
            endpoint("/admin/media-gallery-resolve", query: [
                URLQueryItem(name: "username", value: account)
            ])
        )
        let (data, response) = try await session.data(from: url)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 404 {
            // Either the account is unknown, or this server predates the resolve endpoint. Fall
            // back to the handles we already know the id for, so the app keeps working against a
            // server that has not been updated yet.
            if let known = Self.knownAccounts[account.lowercased()] {
                return ResolveResponse(igId: known, username: account)
            }
            throw AccountNotFoundError()
        }
        try check(status)
        return try decoder.decode(ResolveResponse.self, from: data)
    }

    /// Cheapest authenticated call that proves the stored session cookie is still good.
    func isSessionValid(igId: String) async -> Bool {
        do {
            _ = try await loadPage(igId: igId, offset: 0, limit: 1)
            return true
        } catch {
            return false
        }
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
    func generateCaption(
        salonId: String,
        clientId: String,
        rawMediaURL: String,
        manualExplanation: String? = nil
    ) async throws -> String {
        var payload: [String: String] = [
            "salonId": salonId,
            "clientId": clientId,
            "mediaUrl": rawMediaURL
        ]
        if let manualExplanation, !manualExplanation.trimmingCharacters(in: .whitespaces).isEmpty {
            payload["manualExplanation"] = manualExplanation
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

    /// Cookies for the proxy host, so AVFoundation can stream a video the session gates.
    func sessionCookies() -> [HTTPCookie] {
        guard let url = URL(string: base) else { return [] }
        return cookies.cookies(for: url)
    }

    /// Kişinin KENDİ şifresini değiştirir. Hangi şifrenin değiştiği oturumdan belli; istekte kullanıcı
    /// adı yok. Sunucu "mevcut şifre yanlış"ı 400 ile söylüyor, 401 ile değil: 401 "oturumun bitti"
    /// demek ve kişiyi giriş ekranına atardı.
    func changePassword(current: String, new: String) async throws {
        var request = URLRequest(url: try require(endpoint("/admin/account/password")))
        request.httpMethod = "POST"
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(
            withJSONObject: ["currentPassword": current, "newPassword": new]
        )
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 { throw UnauthorizedError() }
        guard (200..<300).contains(status) else {
            // Giriş denemeleriyle aynı hatalı-deneme bütçesi; sunucu 429'da düz metinle yanıtlıyor.
            let reason = status == 429
                ? "Çok fazla hatalı deneme. 15 dakika sonra tekrar deneyin."
                : (try? decoder.decode(CaptionError.self, from: data))?.error
            throw PasswordChangeError(message: reason ?? "Şifre değiştirilemedi (HTTP \(status)).")
        }
    }

    /// Çıkış: sunucudaki oturumu kapatmayı DENER, her durumda yerel çerezi siler.
    ///
    /// Sunucuya ulaşılamasa bile çıkış yapılmış olmalı; çıkış ağın varlığına bağlı bir şey olmamalı.
    /// Sunucu oturumu en geç yedi gün sonra kendiliğinden bitiyor.
    func logout() async {
        if let url = endpoint("/admin/logout") {
            _ = try? await session.data(for: URLRequest(url: url), delegate: redirectBlocker)
        }
        clearSession()
    }

    func clearSession() {
        cookies.clear()
    }

    /// Maps the server's 401 onto a typed failure the UI reacts to; everything else is generic.
    private func check(_ status: Int) throws {
        if status == 401 { throw UnauthorizedError() }
        if !(200..<300).contains(status) { throw HTTPStatusError(code: status) }
    }

    private func formBody(_ fields: [String: String]) -> Data {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return fields
            .map { key, value in
                let encoded = value.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
                return "\(key)=\(encoded)"
            }
            .joined(separator: "&")
            .data(using: .utf8) ?? Data()
    }

    /// Handle → Instagram id, for servers without /admin/media-gallery-resolve.
    ///
    /// İhbar hesabının kimliği burada İKİNCİ KEZ yazılmıyor: aynı çifti
    /// ``IhbarAccount`` düğmenin görünürlük kararı için zaten tutuyor. İki kopya
    /// birbirinden kaysaydı, eski bir sunucuya bağlanıldığında hesap doğru
    /// çözülür ama düğme ait olduğu hesapta kaybolurdu.
    private static let knownAccounts = [
        IhbarAccount.handle: IhbarAccount.igId,
        "trafykamerasi": "17841472755272054"
    ]
}

/// Refuses every redirect, turning the login route's 302 into a response we can read.
private final class RedirectBlocker: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest
    ) async -> URLRequest? {
        nil
    }
}
