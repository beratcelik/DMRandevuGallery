import XCTest
@testable import DMRandevuGaleri

/// The Android twin is `SubtitleCuesTest.kt`; the cases match one for one.
final class SubtitleCuesTests: XCTestCase {

    /// Words a third of a second apart, each 250 ms long, starting at `fromMs`.
    private func words(_ text: String, fromMs: Int64 = 0, stepMs: Int64 = 330) -> [TimedWord] {
        text.split(separator: " ").enumerated().map { i, word in
            let start = (fromMs + Int64(i) * stepMs) * 1_000
            return TimedWord(text: String(word), startUs: start, endUs: start + 250_000)
        }
    }

    private let sentence =
        "bugün trafikte bir araç kırmızı ışıkta geçti ve yayaya çarpmak üzereydi ama son anda durdu"

    func testStoredIdsAreTheOnesBothPlatformsWrite() {
        XCTAssertEqual(SubtitleStyle.allCases.map(\.rawValue), ["klasik", "kutulu", "kelime"])
        XCTAssertEqual(SubtitleStyle.from(id: nil), .classic)
        XCTAssertEqual(SubtitleStyle.from(id: "mor"), .classic)
    }

    func testEveryWordAppearsOnceInOrder() {
        let heard = words(sentence)
        for style in SubtitleStyle.allCases {
            let cues = SubtitleCues.build(heard, style: style)
            XCTAssertEqual(cues.flatMap { $0.words.map(\.text) }, heard.map(\.text))
        }
    }

    func testClassicCuesFitTwoShortLinesAndWordsCuesAFewWords() {
        let heard = words(sentence)
        for cue in SubtitleCues.build(heard, style: .classic) {
            XCTAssertLessThanOrEqual(cue.text.count, 42, cue.text)
        }
        for cue in SubtitleCues.build(heard, style: .words) {
            XCTAssertLessThanOrEqual(cue.words.count, 3, cue.text)
            // A single long word may stand alone over the limit; more than one may not.
            XCTAssertTrue(cue.words.count == 1 || cue.text.count <= 18, cue.text)
        }
    }

    func testALongCueIsSplitIntoTwoEvenLinesWithoutMovingItsWords() {
        let cue = SubtitleCues.build(words("Sürücü yayaya çarpmak üzereydi ama son"), style: .boxed)[0]
        let shown = SubtitleCues.displayText(cue, style: .boxed)
        XCTAssertEqual(shown, "Sürücü yayaya çarpmak\nüzereydi ama son")
        XCTAssertEqual(shown.replacingOccurrences(of: "\n", with: " "), cue.text)
        let short = SubtitleCues.build(words("tamam dur"), style: .classic)[0]
        XCTAssertEqual(SubtitleCues.displayText(short, style: .classic), "tamam dur")
    }

    func testAPauseOrTheEndOfASentenceStartsANewCue() {
        let heard = words("dur dedim.") + words("sonra gitti", fromMs: 700)
            + words("sessizlikten sonra", fromMs: 3_000)
        let cues = SubtitleCues.build(heard, style: .classic)
        XCTAssertEqual(cues.map(\.text), ["dur dedim.", "sonra gitti", "sessizlikten sonra"])
    }

    func testCuesAreHeldALittleButNeverOverlapTheNext() {
        let cues = SubtitleCues.build(
            words("bir iki üç dört beş altı yedi sekiz dokuz on on bir on iki", stepMs: 200),
            style: .words
        )
        for (a, b) in zip(cues, cues.dropFirst()) {
            XCTAssertLessThanOrEqual(a.endUs, b.startUs)
        }
        let lone = SubtitleCues.build(words("tamam"), style: .classic)[0]
        // Shown for at least the minimum, even though the word lasted a quarter of a second.
        XCTAssertGreaterThanOrEqual(lone.endUs - lone.startUs, SubtitleCues.minCueUs)
    }

    func testTheCueOnScreenAndTheWordBeingSaidAreFoundByTime() {
        let cues = SubtitleCues.build(words("bir iki üç dört beş altı"), style: .words)
        let first = cues[0]
        XCTAssertEqual(SubtitleCues.at(cues, timeUs: 0), 0)
        XCTAssertEqual(SubtitleCues.at(cues, timeUs: first.words[1].startUs + 1), 0)
        XCTAssertEqual(first.activeWord(at: first.words[1].startUs + 1), 1)
        XCTAssertEqual(first.activeWord(at: first.startUs), 0)
        XCTAssertNil(SubtitleCues.at(cues, timeUs: cues[cues.count - 1].endUs + 1))
        XCTAssertNil(SubtitleCues.at([], timeUs: 0))
    }

    func testBeepedWordsKeepOnlyTheirFirstLetter() {
        XCTAssertEqual(SubtitleCues.mask("sikeceğim"), "s********")
        XCTAssertEqual(SubtitleCues.mask("amına,"), "a****,")
        XCTAssertEqual(SubtitleCues.mask("\"oğlu!\""), "\"o***!\"")
        XCTAssertEqual(SubtitleCues.mask("..."), "...")
        let cue = SubtitleCues.build(words("sen ne yapıyorsun"), style: .classic, masked: [1])[0]
        XCTAssertEqual(cue.text, "sen n* yapıyorsun")
    }

    func testAWordIsMaskedWhenABeepTouchesItOrTheLexiconFlagsIt() {
        let heard = words("bir iki üç dört")
        let beep = CensorWindow(startUs: heard[1].startUs + 100_000, endUs: heard[1].endUs + 50_000)
        XCTAssertEqual(SubtitleCues.maskedIndices(heard, beeped: [beep], flagged: [3]), [1, 3])
        XCTAssertEqual(SubtitleCues.maskedIndices(heard, beeped: [], flagged: []), [])
    }

    func testWhatWhisperWritesForSilenceNeverReachesThePicture() {
        let heard = words("[MÜZİK ÇALIYOR] merhaba (alkış) nasılsın ♪ Altyazı M.K.")
        let cues = SubtitleCues.build(heard, style: .classic)
        XCTAssertEqual(cues.map(\.text).joined(separator: " "), "merhaba nasılsın")
        XCTAssertTrue(SubtitleCues.build(words("Altyazı M.K."), style: .classic).isEmpty)
        // Speaker-change dashes go too, whether alone or stuck to the word.
        XCTAssertEqual(
            SubtitleCues.build(words("- Dur dur. -Ay tamam"), style: .classic).map(\.text).joined(separator: " "),
            "Dur dur. Ay tamam"
        )
        // Indices still refer to the original list, so masking lines up with what was heard.
        XCTAssertEqual(SubtitleCues.speechOnly(heard).map(\.index), [2, 4])
    }

    func testTheSubtitlesStayInsideTheFrameAndClearOfTheReelsCaption() {
        for style in SubtitleStyle.allCases {
            for h in [0.04, 0.1, 0.2, 0.5] {
                let y = SubtitleLayout.centreY(style, blockHeight: h)
                XCTAssertTrue(y - h >= -1 - 1e-9 && y + h <= 1 + 1e-9, "\(style) \(h)")
            }
            // A two-line block sits with its bottom edge above the bottom quarter.
            let h = 0.06
            let bottomFromBottom = (SubtitleLayout.centreY(style, blockHeight: h) - h + 1) / 2
            XCTAssertGreaterThanOrEqual(bottomFromBottom, SubtitleLayout.bottomInset - 1e-9, "\(style)")
        }
        // Text scales with the short side, so a landscape clip gets the same size letters.
        XCTAssertEqual(
            SubtitleLayout.textPixels(.classic, frameWidth: 1080, frameHeight: 1920),
            SubtitleLayout.textPixels(.classic, frameWidth: 1920, frameHeight: 1080)
        )
    }
}
