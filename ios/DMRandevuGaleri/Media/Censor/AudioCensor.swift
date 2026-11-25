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
    /// `words` is the video's transcript; it is not needed when `byHand`, where only `manual` is
    /// beeped and nothing is listened to. Returns an empty plan when there is nothing to do — no audio
    /// track, or no swearing — which the caller treats as "leave this video alone" rather than as a
    /// failure.
    func analyze(
        input: URL,
        tiers: Set<ProfanityLexicon.Tier>,
        manual: [CensorWindow] = [],
        byHand: Bool = false,
        words: [TimedWord]? = nil,
        onProgress: @escaping (Int) -> Void
    ) async throws -> CensorPlan {
        do {
            return try await analyzeOrThrow(
                input: input, tiers: tiers, manual: manual, byHand: byHand, words: words,
                onProgress: onProgress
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
        manual: [CensorWindow],
        byHand: Bool,
        words: [TimedWord]?,
        onProgress: @escaping (Int) -> Void
    ) async throws -> CensorPlan {
        // Checked before anything is decoded: a censor asked to listen with nothing to listen to
        // must fail, not quietly beep nothing.
        if !byHand && words == nil {
            throw CensorFailedError(
                message: "Censoring needs the video's transcript, and none was given", underlying: nil
            )
        }

        guard let audio = try await AudioTrackDecoder().decode(url: input, onProgress: { fraction in
            onProgress(Self.band(Self.decodeFrom, Self.decodeTo, fraction))
        }) else { return .nothing }
        if audio.frameCount == 0 { return .nothing }

        // By hand means the listening is already done, by someone who can hear what the transcript
        // missed. A choice rather than a guess: deciding this by whether any marks exist would
        // silently stop listening to the rest of a clip once one word was marked.
        let windows: [CensorWindow]
        if byHand {
            windows = Self.merge(manual, durationUs: audio.durationUs)
        } else {
            let heard = words ?? []
            let hits = lexicon.hits(heard.map(\.text), tiers: tiers)
            let found = CensorWindows.build(
                words: heard,
                hits: hits,
                durationUs: audio.durationUs,
                padUs: CensorWindows.speechPad,
                shiftAllowanceUs: CensorWindows.residualAllowance
            )
            // Marks stand alongside whatever was heard: the operator saw something the transcript
            // might not, and both belong in the same export. Joined without padding again: the
            // heard windows already carry theirs, and padding them twice made the beep on the
            // operator's clip 1.67 s for a 1.1 s phrase.
            windows = Self.join(found + Self.merge(manual, durationUs: audio.durationUs), durationUs: audio.durationUs)
        }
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

    /// Through the same arithmetic the rest uses, so overlapping beeps become one. Manual marks get
    /// the default padding here.
    private static func merge(
        _ windows: [CensorWindow],
        durationUs: Int64
    ) -> [CensorWindow] {
        let asWords = windows.map { TimedWord(text: "", startUs: $0.startUs, endUs: $0.endUs) }
        return CensorWindows.build(
            words: asWords,
            hits: Set(asWords.indices),
            durationUs: durationUs,
            // Already placed; they need no allowance for a timing that was never guessed.
            shiftAllowanceUs: 0
        )
    }

    /// Overlapping or nearly touching windows become one; nothing is widened.
    private static func join(_ windows: [CensorWindow], durationUs: Int64) -> [CensorWindow] {
        let asWords = windows.map { TimedWord(text: "", startUs: $0.startUs, endUs: $0.endUs) }
        return CensorWindows.build(
            words: asWords, hits: Set(asWords.indices), durationUs: durationUs, padUs: 0, shiftAllowanceUs: 0
        )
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
