import Foundation

/// A stretch of audio to beep.
struct CensorWindow: Equatable {
    var startUs: Int64
    var endUs: Int64

    var durationUs: Int64 { endUs - startUs }
}

/// Turns "these words are swearing" into "beep from here to here".
enum CensorWindows {

    /// `hits` are indices into `words`. `durationUs` bounds the last window so padding cannot run
    /// off the end of the audio.
    static func build(
        words: [TimedWord],
        hits: Set<Int>,
        durationUs: Int64,
        padUs: Int64 = padDefault,
        mergeGapUs: Int64 = mergeGapDefault,
        shiftAllowanceUs: Int64 = shiftAllowance
    ) -> [CensorWindow] {
        if hits.isEmpty { return [] }

        let spans: [(Int64, Int64)] = hits
            .filter { words.indices.contains($0) }
            .map { index -> (Int64, Int64) in
                let word = words[index]
                // Runs past where the word reportedly ends, by however much the timing source is
                // known to miss. With whisper on the phone that was a lot: it put "Amına koydu mu"
                // at 30.00-30.97 s where the words really are at 30.68-31.78 s, and ending the beep
                // where the word reportedly ended stopped in the middle of the swearing.
                // ``shiftAllowance`` was sized for that. Scribe's timings are good to a fraction
                // of that, so the censor passes ``residualAllowance`` (see AudioCensor).
                let end = word.endUs + shiftAllowanceUs
                return (max(0, word.startUs - padUs), min(durationUs, end + padUs))
            }
            .filter { $0.1 > $0.0 }
            .sorted { $0.0 < $1.0 }

        var merged: [CensorWindow] = []
        for (start, end) in spans {
            if let last = merged.last, start - last.endUs < mergeGapUs {
                merged[merged.count - 1] = CensorWindow(
                    startUs: last.startUs,
                    endUs: max(last.endUs, end)
                )
            } else {
                merged.append(CensorWindow(startUs: start, endUs: end))
            }
        }
        return merged
    }

    /// How far past a word's reported end the beep may reach to find the word itself.
    ///
    /// Sized from the measured error — 680 to 810 ms on the operator's own clip — with enough
    /// margin that the end of a phrase, where the drift is largest, is still covered.
    static let shiftAllowance: Int64 = 900_000

    /// How far either side of a word the beep reaches when the timings are ElevenLabs Scribe's.
    ///
    /// Measured on the operator's clip: Scribe puts "Amına" at 30.84 s, where cutting the audio by
    /// hand finds the phrase starting at 30.68 s — the opening consonant, 160 ms before the word
    /// Scribe times. 200 ms covers it; the tail is ``residualAllowance`` on top.
    static let speechPad: Int64 = 200_000

    /// What is left to cover when the timings are good (Scribe's): their residual error, a frame
    /// or two either way, plus a little for the word boundary.
    static let residualAllowance: Int64 = 350_000

    /// How far either side of the word the beep reaches, for the leading consonant that starts
    /// before the recognizer says the word does.
    static let padDefault: Int64 = 120_000

    /// Two windows closer than this become one, rather than a beep-gap-beep stutter.
    static let mergeGapDefault: Int64 = 300_000
}
