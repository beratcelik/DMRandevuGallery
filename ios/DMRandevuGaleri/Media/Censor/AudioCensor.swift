import AVFoundation
import Foundation

/// Everything the export needs to know about censoring one video: where the swearing is, and the
/// audio to put there instead.
struct CensorPlan {
    var sampleRate: Int
    var channelCount: Int
    /// Frames in the source audio, as decoded.
    var sourceFrameCount: Int64
    var windows: [CensorWindow]
    var patches: [PcmPatch]

    var isEmpty: Bool { patches.isEmpty }

    static let nothing = CensorPlan(
        sampleRate: 0, channelCount: 0, sourceFrameCount: 0, windows: [], patches: []
    )
}

/// Works out what to censor in a video, and renders the audio that will replace it.
///
/// WHERE THE SWEARING COMES FROM: the video's transcript, which the server gets from ElevenLabs
/// Scribe (see ``Transcripts``) — the same words the subtitles use. This used to be found on the
/// phone by several whisper passes plus a timing pass, a minute or more per clip and a quarter of a
/// gigabyte of models. Whisper also wrote the swearing around: on the operator's own clip small
/// heard "Ama ne kodumu" for "Amına kodumun", and base timed it 700 ms early. Scribe wrote it as said,
/// at the right time, in a second and a half. The lexicon still decides what is swearing; only the
/// hearing moved.
///
/// The separation model still runs here, on the phone, and ships in the app: it is what keeps the
/// music playing under the beep, and it only runs inside the windows. Android twin: `AudioCensor.kt`.
///
/// Nothing here falls back to leaving the audio alone. Every failure throws, because the quiet
/// alternative is an export with the swearing still in it.
struct AudioCensor {

    struct CensorFailedError: Error {
        var message: String
        var underlying: Error?
    }

    var lexicon = ProfanityLexicon()

    /// Decodes `input`, finds the swearing in `words`, and renders the replacement audio.
    ///
    /// `words` is the video's transcript (the server's, ElevenLabs Scribe). Returns an empty plan when
    /// there is nothing to do — no audio track, or no swearing — which the caller treats as "leave
    /// this video alone" rather than as a failure.
    ///
    /// ONLY WHAT WAS HEARD: there was a by-hand mode that beeped stretches the operator marked on
    /// the scrubber, for clips the on-phone recognizer missed. The server's transcript catches the
    /// swearing well enough that the owner had it removed.
    func analyze(
        input: URL,
        tiers: Set<ProfanityLexicon.Tier>,
        words: [TimedWord]?,
        onProgress: @escaping (Int) -> Void
    ) async throws -> CensorPlan {
        do {
            return try await analyzeOrThrow(
                input: input, tiers: tiers, words: words, onProgress: onProgress
            )
        } catch let error as CensorFailedError {
            throw error
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw CensorFailedError(message: "Censoring the audio failed", underlying: error)
        }
    }

    private func analyzeOrThrow(
        input: URL,
        tiers: Set<ProfanityLexicon.Tier>,
        words: [TimedWord]?,
        onProgress: @escaping (Int) -> Void
    ) async throws -> CensorPlan {
        // Checked before anything is decoded: a censor asked to listen with nothing to listen to
        // must fail, not quietly beep nothing.
        guard let heard = words else {
            throw CensorFailedError(
                message: "Censoring needs the video's transcript, and none was given", underlying: nil
            )
        }

        guard let audio = try await AudioTrackDecoder().decode(url: input, onProgress: { fraction in
            onProgress(Self.band(Self.decodeFrom, Self.decodeTo, fraction))
        }) else { return .nothing }
        if audio.frameCount == 0 { return .nothing }

        let hits = lexicon.hits(heard.map(\.text), tiers: tiers)
        let windows = CensorWindows.build(
            words: heard,
            hits: hits,
            durationUs: audio.durationUs,
            padUs: CensorWindows.speechPad,
            shiftAllowanceUs: CensorWindows.residualAllowance
        )
        onProgress(Self.decodeTo)
        if windows.isEmpty { return .nothing }

        let separator = try VoiceSeparator()
        let patches = try BeepPatcher.render(
            audio: audio, windows: windows, separator: separator
        ) { fraction in
            onProgress(Self.band(Self.separateFrom, Self.separateTo, fraction))
        }

        onProgress(Self.separateTo)
        return CensorPlan(
            sampleRate: audio.sampleRate,
            channelCount: audio.channelCount,
            sourceFrameCount: audio.frameCount,
            windows: windows,
            patches: patches
        )
    }

    /// Deletes the speech models earlier versions downloaded (a quarter of a gigabyte) from when the
    /// censor listened on the phone. Run once at start, off the main thread.
    static func removeObsoleteSpeechModels() {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return
        }
        try? FileManager.default.removeItem(at: base.appendingPathComponent("censor-models", isDirectory: true))
    }

    private static func band(_ from: Int, _ to: Int, _ fraction: Double) -> Int {
        from + min(max(0, Int(Double(to - from) * fraction)), to - from)
    }

    // Separation dominates now that recognition is the server's: one decode, then the model over
    // each window.
    private static let decodeFrom = 0
    private static let decodeTo = 20
    private static let separateFrom = 20
    private static let separateTo = 100
}
