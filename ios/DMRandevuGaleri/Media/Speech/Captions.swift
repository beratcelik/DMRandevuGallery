import Foundation

/// Videoların caption'ı, videodaki konuşmayla birlikte yazılmış ve videoya göre saklanmış.
///
/// NEDEN KONUŞMA DA GİDİYOR: takipçinin mesajı çoğu zaman "şu araca bakın" kadar; olayı anlatan,
/// videoda konuşan kişi. Konuşma altyazı ve küfür bipi için zaten yazıya dökülüyor (``Transcripts``),
/// caption isteğine de o metin ekleniyor — ikinci bir yazıya dökme yok.
///
/// NEDEN ARKADA, ÖNCEDEN: oynatmanın 5. saniyesinde (``SpeechPrefetch``) konuşma istendikten hemen
/// sonra açıklamasız caption da üretiliyor. Model 10-30 sn sürüyor; operatör caption sayfasını
/// açtığında metin çoğu zaman hazır. Bitmemişse sayfa aynı işi bekliyor, ikinci bir istek gitmiyor.
/// Başarısız olan saklanmıyor; sayfa açıldığında yeniden deneniyor.
///
/// Operatörün yazdığı açıklamayla üretilen saklanmıyor: her "yeniden üret" yeni bir yazım istiyor.
/// Android ikizi `Captions.kt`.
actor Captions {

    private let repository: GalleryRepository
    private let transcripts: Transcripts
    private var tasks: [String: Task<String, Error>] = [:]
    private var finished: [String: String] = [:]
    private var order: [String] = []

    init(repository: GalleryRepository, transcripts: Transcripts) {
        self.repository = repository
        self.transcripts = transcripts
    }

    /// Oynatmanın 5. saniyesi: konuşmayı yazıya döktür, ardından caption'ı arkada yaz. Beklemiyor.
    func prefetch(salonId: String, clientId: String, mediaURL: String) {
        _ = task(salonId: salonId, clientId: clientId, mediaURL: mediaURL)
    }

    /// Bir videonun açıklamasız caption'ı; arkada başlamış ya da bitmiş bir iş varsa o.
    func caption(salonId: String, clientId: String, mediaURL: String) async throws -> String {
        let key = Self.key(clientId, mediaURL)
        if let done = finished[key] { return done }
        return try await task(salonId: salonId, clientId: clientId, mediaURL: mediaURL).value
    }

    /// Operatörün açıklamasıyla, her seferinde yeniden; videodaki konuşma da ekleniyor.
    func withExplanation(salonId: String, clientId: String, mediaURL: String, explanation: String) async throws -> String {
        let spoken = try await Self.spoken(mediaURL: mediaURL, salonId: salonId, transcripts: transcripts)
        return try await repository.generateCaption(
            salonId: salonId,
            clientId: clientId,
            rawMediaURL: mediaURL,
            manualExplanation: explanation,
            transcript: spoken
        )
    }

    private func task(salonId: String, clientId: String, mediaURL: String) -> Task<String, Error> {
        let key = Self.key(clientId, mediaURL)
        if let running = tasks[key] { return running }
        let task = Task.detached { [repository, transcripts] in
            let spoken = try await Self.spoken(mediaURL: mediaURL, salonId: salonId, transcripts: transcripts)
            return try await repository.generateCaption(
                salonId: salonId,
                clientId: clientId,
                rawMediaURL: mediaURL,
                transcript: spoken
            )
        }
        tasks[key] = task
        // Sonucu kimse beklemese de (arkadaki iş) saklansın, hata ise saklanmasın.
        Task { [weak self] in
            do {
                let caption = try await task.value
                await self?.remember(key, caption)
            } catch {
                await self?.forget(key)
            }
        }
        return task
    }

    private func remember(_ key: String, _ caption: String) {
        tasks[key] = nil
        if finished[key] == nil { order.append(key) }
        finished[key] = caption
        while order.count > Self.maxEntries {
            finished[order.removeFirst()] = nil
        }
    }

    private func forget(_ key: String) {
        tasks[key] = nil
    }

    /// Videodaki konuşma, caption'a eklenecek biçimde; alınamazsa nil. Konuşma olmadan da caption
    /// yazılabiliyor (takipçinin mesajından), o yüzden yazıya dökmenin başarısızlığı caption'ı
    /// durdurmuyor — oturum kaybı dışında.
    private static func spoken(mediaURL: String, salonId: String, transcripts: Transcripts) async throws -> String? {
        do {
            let words = try await transcripts.words(mediaURL: mediaURL, salonId: salonId)
            return SpeechPrefetch.transcriptText(words)
        } catch is UnauthorizedError {
            throw UnauthorizedError()
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            print("GalleryCaption: caption without speech, transcription failed — \(error)")
            return nil
        }
    }

    private static func key(_ clientId: String, _ mediaURL: String) -> String { "\(clientId)|\(mediaURL)" }

    private static let maxEntries = 64
}
