import AVFoundation
import XCTest
@testable import DMRandevuGaleri

/// The whole censor path over a real clip, on the phone that has to run it.
///
/// The clips are the operator's own, dropped into the host app's Documents directory rather than
/// committed — they are customers' videos. `censor_test.mp4` contains "Amına kodumun" at about
/// 30.7 s, the phrase the timings were measured against by cutting the audio by hand;
/// `censor_clean.mp4` is a clip with plenty of speech and none of it profane, which is the harder of
/// the two negatives — a silent clip would pass without the lexicon ever being consulted.
///
/// The transcript is the one ElevenLabs Scribe returned for these very clips (2026-11-25), fixed here
/// rather than fetched: the test is about where the beep lands given what the server says, and must
/// not depend on the network or a key. Android twin: `CensorAudioExportTest`.
final class CensorAudioExportTests: XCTestCase {

    /// What the server hands back for a clip, as Scribe timed it.
    private struct Scribe: Transcriber {
        let words: [TimedWord]
        func transcribe(input: URL, source: SpeechSource) async throws -> [TimedWord] { words }
    }

    private let source = SpeechSource(mediaURL: "test://censor", salonId: "test")

    private func clip(_ name: String) -> URL? {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// The phrase the spike located, verified by cutting the audio at those times and hearing
    /// exactly it.
    private let knownFromUs: Int64 = 30_680_000
    private let knownToUs: Int64 = 31_780_000

    func testBeepsTheSwearingAndLeavesTheRestAlone() async throws {
        guard let input = clip("censor_test.mp4") else {
            throw XCTSkip("No censor_test.mp4 in Documents")
        }

        let output = FileManager.default.temporaryDirectory
            .appendingPathComponent("censored.mp4")
        try? FileManager.default.removeItem(at: output)

        let started = Date()
        let exporter = VideoExporter(audioCensor: AudioCensor(), transcriber: Scribe(words: Self.swearing))
        let result = try await exporter.export(
            input: input, output: output, options: ExportOptions(speech: source, censorAudio: true)
        ) { _ in }
        print("censor export took \(Int(-started.timeIntervalSinceNow * 1000))ms")

        guard case .exported(let url, _, let censored) = result else {
            return XCTFail("nothing was censored: \(result)")
        }
        let windows = censored ?? []
        print("windows: " + windows.map { "\($0.startUs / 1000)-\($0.endUs / 1000)ms" }.joined(separator: ", "))
        XCTAssertFalse(windows.isEmpty, "no censor windows")

        // Containment, not overlap: a window sitting 700 ms early still overlaps the phrase, and
        // that is exactly the bug the Android build shipped and had to be told about.
        let covering = windows.filter { $0.startUs <= knownFromUs && $0.endUs >= knownToUs }
        // Guarded, not asserted: XCTAssert carries on, and indexing this next would take the
        // whole test process down with an out-of-range crash instead of reporting the failure.
        guard let covered = covering.first else {
            return XCTFail(
                "no window covers \(knownFromUs / 1000)-\(knownToUs / 1000)ms; got "
                    + windows.map { "\($0.startUs / 1000)-\($0.endUs / 1000)" }
                        .joined(separator: ", ")
            )
        }
        // And not by being enormous. The phrase is 1.1 s; the beep lands at about 1.43 s.
        XCTAssertTrue(
            covering.contains { $0.endUs - $0.startUs < 1_600_000 },
            "the covering window is too wide: "
                + covering.map { "\(($0.endUs - $0.startUs) / 1000)ms" }.joined(separator: ", ")
        )

        try await assertVideoIntact(input: input, output: url)
        try await assertBeepInside(output: url, window: covered)
    }

    func testAClipWithNoSwearingIsLeftCompletelyAlone() async throws {
        guard let input = clip("censor_clean.mp4") else {
            throw XCTSkip("No censor_clean.mp4 in Documents")
        }

        let output = FileManager.default.temporaryDirectory
            .appendingPathComponent("clean.mp4")
        try? FileManager.default.removeItem(at: output)

        let exporter = VideoExporter(audioCensor: AudioCensor(), transcriber: Scribe(words: Self.clean))
        let result = try await exporter.export(
            input: input, output: output, options: ExportOptions(speech: source, censorAudio: true)
        ) { _ in }

        // Nothing to censor and no picture filter, so the original is handed over untouched
        // rather than re-encoded to change nothing.
        guard case .nothingToDo = result else {
            return XCTFail("a clean clip was re-encoded: \(result)")
        }
    }

    /// The picture and the track layout have to survive the audio being rebuilt.
    private func assertVideoIntact(input: URL, output: URL) async throws {
        let before = try await probe(input)
        let after = try await probe(output)
        XCTAssertEqual(before.width, after.width, "width")
        XCTAssertEqual(before.height, after.height, "height")
        XCTAssertTrue(after.hasAudio, "audio track missing")
        XCTAssertEqual(
            Double(before.durationUs), Double(after.durationUs), accuracy: 500_000,
            "duration moved"
        )
        // A portrait clip composed as landscape is the failure the preferred transform guards.
        XCTAssertEqual(before.portrait, after.portrait, "orientation flipped")
    }

    /// Listens for the beep where it should be, and for its absence where it should not.
    private func assertBeepInside(output: URL, window: CensorWindow) async throws {
        guard let audio = try await AudioTrackDecoder().decode(url: output) else {
            return XCTFail("the exported file has no audio")
        }
        let inside = share(audio, fromUs: window.startUs, toUs: window.endUs)
        // Well clear of the window, and of the crossfades at its edges.
        let outsideFrom = min(window.endUs + 2_000_000, audio.durationUs - 1_000_000)
        let outside = share(audio, fromUs: outsideFrom, toUs: outsideFrom + 800_000)

        print("1 kHz share inside=\(inside) outside=\(outside)")
        XCTAssertGreaterThan(inside, 0.2, "no beep inside the window")
        XCTAssertGreaterThan(inside, outside * 10, "the beep leaked outside the window")
    }

    /// How much of the energy in a stretch sits at 1 kHz, by Goertzel — one bin is all this needs.
    private func share(
        _ audio: AudioTrackDecoder.DecodedAudio,
        fromUs: Int64,
        toUs: Int64
    ) -> Double {
        let channels = audio.channelCount
        let from = Int(fromUs * Int64(audio.sampleRate) / 1_000_000)
        let to = Int(toUs * Int64(audio.sampleRate) / 1_000_000)
        guard to > from else { return 0 }

        let k = 2 * cos(2 * Double.pi * PcmOps.beepHz / Double(audio.sampleRate))
        var s1 = 0.0
        var s2 = 0.0
        var total = 0.0
        var counted = 0
        for i in 0..<(to - from) {
            let index = (from + i) * channels
            if index >= audio.samples.count { break }
            let sample = Double(audio.samples[index]) / 32768
            let s0 = sample + k * s1 - s2
            s2 = s1
            s1 = s0
            total += sample * sample
            counted += 1
        }
        guard counted > 0, total > 0 else { return 0 }
        let power = s1 * s1 + s2 * s2 - k * s1 * s2
        return (power / Double(counted)) / (total / Double(counted))
    }

    private struct Probe {
        var width: Int
        var height: Int
        var durationUs: Int64
        var hasAudio: Bool
        var portrait: Bool
    }

    private func probe(_ url: URL) async throws -> Probe {
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration).microseconds ?? 0
        let hasAudio = try await !asset.loadTracks(withMediaType: .audio).isEmpty
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            return Probe(width: 0, height: 0, durationUs: duration, hasAudio: hasAudio, portrait: false)
        }
        let size = try await track.load(.naturalSize)
        let transform = try await track.load(.preferredTransform)
        let presented = size.applying(transform)
        return Probe(
            width: Int(abs(presented.width)),
            height: Int(abs(presented.height)),
            durationUs: duration,
            hasAudio: hasAudio,
            portrait: abs(presented.height) >= abs(presented.width)
        )
    }

    private static func w(_ text: String, _ startMs: Int64, _ endMs: Int64) -> TimedWord {
        TimedWord(text: text, startUs: startMs * 1_000, endUs: endMs * 1_000)
    }

    /// Scribe on censor_test.mp4.
    private static let swearing: [TimedWord] = [
        w("Gel", 10420, 10560),
        w("buraya", 10600, 10760),
        w("gel,", 10800, 10900),
        w("gel", 11120, 11260),
        w("buraya", 11300, 11480),
        w("gel.", 11520, 11660),
        w("Yaptığın,", 15280, 15780),
        w("yaptığın", 15920, 16280),
        w("doğru", 16340, 16600),
        w("bir", 16620, 16740),
        w("hareket", 16780, 17060),
        w("mi?", 17100, 17200),
        w("Oğlum", 17620, 17800),
        w("kaynak", 17860, 18200),
        w("yapıyorsun.", 18220, 18580),
        w("Manyak", 18620, 18980),
        w("mısın", 19000, 19220),
        w("sen?", 19280, 19480),
        w("Lan", 20260, 20420),
        w("kaynak", 20480, 20820),
        w("yapıyor", 20840, 21140),
        w("kaynak.", 21200, 21680),
        w("Sinyal", 22100, 22300),
        w("vermiştin.", 22340, 22720),
        w("Lan", 23200, 23360),
        w("sinyal", 23440, 23720),
        w("verince", 23740, 23960),
        w("kaynak", 24000, 24280),
        w("yapılmıyor", 24300, 24680),
        w("mu?", 24720, 24800),
        w("Bak", 25140, 25280),
        w("dayı", 25400, 25580),
        w("arabada", 25800, 26140),
        w("çocuk", 26200, 26460),
        w("var.", 26480, 26660),
        w("Kafanı", 26920, 27200),
        w("kırarım", 27260, 27560),
        w("senin.", 27620, 27880),
        w("Lan", 28180, 28300),
        w("senin", 28380, 28560),
        w("kafanı", 28620, 28900),
        w("kırarım.", 28980, 29200),
        w("Amına", 30840, 31140),
        w("kodumun", 31180, 31520),
        w("oğlu", 31560, 31760),
        w("seni.", 31840, 32100)
    ]

    /// Scribe on censor_clean.mp4: speech, plate numbers, no swearing.
    private static let clean: [TimedWord] = [
        w("Plakaları", 2400, 3120),
        w("net", 3140, 3340),
        w("çek.", 3380, 3580),
        w("Eee", 4260, 4380),
        w("hareket", 4420, 4760),
        w("ediyorsun,", 4820, 5220),
        w("nasıl", 5260, 5440),
        w("çekeyim", 5480, 5740),
        w("plakaları", 5780, 6320),
        w("net?", 6380, 6620),
        w("On", 7160, 7260),
        w("altı", 7340, 7600),
        w("Bursa", 7840, 8320),
        w("Van", 8440, 8720),
        w("Bulavarı", 8900, 9320),
        w("dokuz", 9580, 9880),
        w("yüz", 9900, 10000),
        w("elli", 10060, 10280),
        w("sekiz.", 10360, 10760),
        w("Bu", 10920, 11020),
        w("bir.", 11080, 11400),
        w("Müsaade", 13320, 13940),
        w("et", 13960, 14020),
        w("oğlum.", 14120, 14420),
        w("Altmış", 15880, 16239),
        w("bir", 16280, 16379),
        w("AKN", 16500, 16880),
        w("iki", 16900, 17260),
        w("yüz", 17320, 17420),
        w("otuz", 17420, 17640),
        w("sekiz.", 17660, 18160),
        w("Altmış", 18420, 18700),
        w("bir", 18740, 18860),
        w("AKP", 18920, 19440),
        w("dört", 19520, 19740),
        w("yüz", 19780, 19960),
        w("yirmi", 20000, 20240),
        w("bir.", 20300, 20600),
        w("Yeminle", 21360, 21700),
        w("bakıyorum,", 21740, 22040),
        w("net", 22100, 22220),
        w("çek.", 22280, 22460),
        w("Altmış", 22520, 22820),
        w("bir", 22880, 23000),
        w("AİZ", 23100, 23600),
        w("dokuz", 23940, 24140),
        w("yüz", 24180, 24320),
        w("kırk", 24420, 24680),
        w("bir.", 24760, 24920),
        w("Altmış", 27800, 28100),
        w("bir", 28180, 28320),
        w("SC", 28440, 28600),
        w("dört", 29040, 29280),
        w("yüz", 29320, 29320),
        w("altmış", 29440, 29760),
        w("altı.", 29820, 30220),
        w("Otuz", 30300, 30520),
        w("dokuz", 30580, 30800),
        w("ADK", 30960, 31280),
        w("altı", 31380, 31860),
        w("yüz", 31880, 32060),
        w("yirmi", 32080, 32640),
        w("yedi.", 33420, 33600),
        w("Çek,", 33700, 33700),
        w("çek,", 33700, 33900),
        w("çek,", 33980, 33980),
        w("çek.", 34000, 34180)
    ]
}
