import AVFoundation
import Foundation

/// Dışa aktarmada konuşmanın nereden geleceği; ``VideoExporter`` bunu altyazı da, küfür filtresi de
/// için soruyor.
///
/// Protokol, çünkü dışa aktarma testleri sunucuya gitmeden altyazının basıldığını ve küfrün
/// biplendiğini sınayabilmeli. Android ikizi `Transcripts.kt`.
protocol Transcriber: Sendable {
    /// `input` dışa aktarılan videonun kendisi. Konuşma yoksa boş; alınamazsa fırlatır.
    func transcribe(input: URL, source: SpeechSource) async throws -> [TimedWord]
}

/// Konuşması istenen video: hangi videonun, hangi hesabın.
struct SpeechSource: Equatable, Sendable {
    /// Videonun ham adresi; konuşma bununla önbellekte bulunuyor.
    var mediaURL: String
    /// Sunucu yalnızca oturumun kendi hesabına ait videoyu yazıya döküyor.
    var salonId: String
}

/// Videoların konuşması, sunucudan alınmış ve videonun adresine göre saklanmış.
///
/// NEDEN TEK YERDE: aynı video hem oynatılırken (altyazı ekranda görünsün diye) hem dışa aktarılırken
/// (altyazı basılsın, küfür biplensin diye) yazıya dökülmeli. İkisi de buradan istiyor: oynatırken başlamış bir istek dışa aktarmada
/// bekleniyor, bitmiş olanın sonucu hemen geliyor — operatör ikinci kez beklemiyor, sunucu ikinci kez
/// ödemiyor. Başarısız olan saklanmıyor; bir sonraki istek yeniden deniyor.
///
/// İş, onu isteyenden bağımsız bir görevde yürüyor: operatör video bitmeden kaydırıp geçerse istek
/// yarıda kalmıyor, geri döndüğünde altyazı hazır.
actor Transcripts: Transcriber {

    private let repository: GalleryRepository
    private let session: URLSession
    private var tasks: [String: Task<[TimedWord], Error>] = [:]
    private var finished: [String: [TimedWord]] = [:]
    private var order: [String] = []

    init(repository: GalleryRepository, session: URLSession) {
        self.repository = repository
        self.session = session
    }

    func transcribe(input: URL, source: SpeechSource) async throws -> [TimedWord] {
        try await words(mediaURL: source.mediaURL, salonId: source.salonId, video: input)
    }

    /// `mediaURL`'deki videonun konuşması. `video` elde varsa (dışa aktarma) o kullanılıyor, yoksa
    /// (oynatma) video indiriliyor.
    func words(mediaURL: String, salonId: String, video: URL? = nil) async throws -> [TimedWord] {
        if let done = finished[mediaURL] { return done }
        let task = tasks[mediaURL] ?? {
            let task = Task.detached { [repository, session] in
                try await Self.fetch(mediaURL: mediaURL, salonId: salonId, video: video,
                                     repository: repository, session: session)
            }
            tasks[mediaURL] = task
            return task
        }()
        do {
            let words = try await task.value
            remember(mediaURL, words)
            return words
        } catch {
            tasks[mediaURL] = nil
            throw error
        }
    }

    /// Elde bitmiş bir sonuç varsa hemen, yoksa nil; bekletmiyor.
    func cached(_ mediaURL: String) -> [TimedWord]? { finished[mediaURL] }

    private func remember(_ mediaURL: String, _ words: [TimedWord]) {
        tasks[mediaURL] = nil
        if finished[mediaURL] == nil { order.append(mediaURL) }
        finished[mediaURL] = words
        while order.count > Self.maxEntries {
            finished[order.removeFirst()] = nil
        }
    }

    private static func fetch(
        mediaURL: String,
        salonId: String,
        video: URL?,
        repository: GalleryRepository,
        session: URLSession
    ) async throws -> [TimedWord] {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("transcribe-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let source: URL
        if let video, FileManager.default.fileExists(atPath: video.path) {
            source = video
        } else {
            source = dir.appendingPathComponent("video.mp4")
            try await download(mediaURL, to: source, repository: repository, session: session)
        }

        let audio = dir.appendingPathComponent("audio.m4a")
        let upload: URL
        do {
            // Ses izi yok: söylenecek bir şey de yok.
            guard try await AudioTrackCopy.copy(from: source, to: audio) else { return [] }
            upload = audio
        } catch {
            // Ses izi m4a'ya çıkarılamadıysa videonun kendisi gidiyor (OpenAI mp4'ü de okuyor),
            // yeter ki sunucunun 25 MB sınırına sığsın.
            let size = (try? FileManager.default.attributesOfItem(atPath: source.path)[.size] as? Int) ?? .max
            guard size <= maxUploadBytes else { throw error }
            upload = source
        }
        return try await repository.transcribe(salonId: salonId, audio: upload)
    }

    private static func download(
        _ mediaURL: String,
        to destination: URL,
        repository: GalleryRepository,
        session: URLSession
    ) async throws {
        guard let proxy = repository.proxyURL(mediaURL) else { throw InvalidServerAddressError() }
        var request = URLRequest(url: proxy)
        request.setValue(GalleryRepository.userAgent, forHTTPHeaderField: "User-Agent")
        let (temporary, response) = try await session.download(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 401 { throw UnauthorizedError() }
        guard (200..<300).contains(status) else { throw HTTPStatusError(code: status) }
        try? FileManager.default.removeItem(at: destination)
        try FileManager.default.moveItem(at: temporary, to: destination)
    }

    private static let maxEntries = 64
    private static let maxUploadBytes = 24 * 1024 * 1024
}

/// Bir videonun ses izini ayrı bir m4a dosyasına yazar.
///
/// NEDEN: sunucuya videonun tamamını değil yalnızca sesini göndermek — dakikası ~1 MB, video ise
/// onlarca megabayt olabiliyor ve OpenAI 25 MB'tan büyüğünü almıyor.
enum AudioTrackCopy {
    /// Yazdıysa true, videoda ses izi yoksa false.
    static func copy(from video: URL, to output: URL) async throws -> Bool {
        let asset = AVURLAsset(url: video)
        guard try await !asset.loadTracks(withMediaType: .audio).isEmpty else { return false }
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            throw HTTPStatusError(code: -1)
        }
        try? FileManager.default.removeItem(at: output)
        try await session.export(to: output, as: .m4a)
        return true
    }
}
