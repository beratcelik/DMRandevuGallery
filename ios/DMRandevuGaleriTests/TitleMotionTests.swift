import XCTest
@testable import DMRandevuGaleri

/// Android ikizi `TitleMotionTest.kt`; durumlar bire bir aynı.
final class TitleMotionTests: XCTestCase {

    private let ms: Int64 = 1_000

    func testTheTitleShowsForTheFirstFourSecondsAndFadesAtTheEnd() {
        XCTAssertFalse(TitleMotion.visible(-1))
        XCTAssertTrue(TitleMotion.visible(0))
        XCTAssertTrue(TitleMotion.visible(3_999 * ms))
        XCTAssertFalse(TitleMotion.visible(4_000 * ms))
        XCTAssertEqual(TitleMotion.fade(3_000 * ms), 1)
        XCTAssertEqual(TitleMotion.fade(TitleMotion.endUs - TitleMotion.fadeUs), 1)
        XCTAssertEqual(TitleMotion.fade(TitleMotion.endUs - TitleMotion.fadeUs / 2), 0.5, accuracy: 1e-4)
        XCTAssertEqual(TitleMotion.fade(TitleMotion.endUs), 0)
    }

    func testTheBracketOpensFirstAndTheBoxesSlideOutOfItSlowingDown() {
        XCTAssertEqual(TitleMotion.bar(0), 0)
        XCTAssertEqual(TitleMotion.bar(TitleMotion.barUs), 1)
        // Kutular bant açılmaya başladıktan sonra yola çıkıyor.
        XCTAssertEqual(TitleMotion.slide(TitleMotion.slideDelayUs), 0)
        XCTAssertEqual(TitleMotion.slide(TitleMotion.slideDelayUs + TitleMotion.slideUs), 1)
        // Yavaşlayarak: yolun ilk yarısı sürenin yarısından çok önce bitiyor.
        XCTAssertGreaterThan(TitleMotion.slide(TitleMotion.slideDelayUs + TitleMotion.slideUs / 4), 0.5)
        assertMonotonic { TitleMotion.slide($0) }
    }

    func testHighlighterLinesOpenOneAfterAnother() {
        let t = TitleMotion.wipeUs / 2
        XCTAssertGreaterThan(TitleMotion.wipe(t, line: 0), TitleMotion.wipe(t, line: 1))
        XCTAssertEqual(TitleMotion.wipe(TitleMotion.wipeStaggerUs, line: 1), 0)
        XCTAssertEqual(TitleMotion.wipe(TitleMotion.wipeStaggerUs * 2 + TitleMotion.wipeUs, line: 2), 1)
        assertMonotonic { TitleMotion.wipe($0, line: 1) }
    }

    func testPopWordsOvershootAndSettleAtFullSize() {
        XCTAssertEqual(TitleMotion.popScale(0), 0)
        XCTAssertEqual(TitleMotion.popScale(1), 1, accuracy: 1e-5)
        let peak = (1...99).map { TitleMotion.popScale(Double($0) / 100) }.max()!
        XCTAssertTrue((1.05...1.15).contains(peak), "peak \(peak)")
        // Görünür olmak büyümeden önce: sıfır boyda kelime yok.
        XCTAssertEqual(TitleMotion.popAlpha(0.25), 1)
    }

    func testALongPopTitleHasAllItsWordsMovingWithinASecond() {
        let words = 15
        let lastStart = Int64(words - 1) * TitleMotion.popStagger(words)
        XCTAssertLessThanOrEqual(lastStart, TitleMotion.popSpreadUs)
        XCTAssertEqual(TitleMotion.pop(lastStart, word: words - 1, of: words), 0)
        XCTAssertEqual(TitleMotion.popStagger(3), TitleMotion.popStaggerUs)
        XCTAssertEqual(TitleMotion.popStagger(1), TitleMotion.popStaggerUs)
    }

    func testFlashSlamsDownFromLargeFlashesOnImpactAndItsShakeDiesOut() {
        XCTAssertEqual(TitleMotion.slam(0), TitleMotion.slamFrom)
        XCTAssertEqual(TitleMotion.slam(TitleMotion.slamUs), 1)
        XCTAssertEqual(TitleMotion.flash(TitleMotion.slamUs - 1), 0)
        XCTAssertEqual(TitleMotion.flash(TitleMotion.slamUs), 1)
        XCTAssertEqual(TitleMotion.flash(TitleMotion.slamUs + TitleMotion.flashUs), 0)
        XCTAssertEqual(TitleMotion.shake(TitleMotion.slamUs - 1), 0)
        XCTAssertEqual(TitleMotion.shake(TitleMotion.slamUs + TitleMotion.shakeUs), 0)
        let early = (0..<45).map { abs(TitleMotion.shake(TitleMotion.slamUs + Int64($0) * ms)) }.max()!
        let late = (300..<345).map { abs(TitleMotion.shake(TitleMotion.slamUs + Int64($0) * ms)) }.max()!
        XCTAssertGreaterThan(early, late)
        XCTAssertLessThanOrEqual(early, TitleMotion.shakeAmplitude)
    }

    func testNothingMovesBetweenTheEndOfTheEffectAndTheFade() {
        // Dışa aktarma bu aralıkta tek bir çizimi yeniden kullanıyor; bir efekt orada hâlâ sürseydi
        // donmuş görünürdü.
        for style in TitleStyle.allCases {
            for units in [1, 3, 12] {
                let settled = TitleMotion.settledUs(style, units: units)
                XCTAssertLessThan(settled, TitleMotion.endUs - TitleMotion.fadeUs, "\(style) \(units)")
                switch style {
                case .bracket:
                    XCTAssertEqual(TitleMotion.bar(settled), 1)
                    XCTAssertEqual(TitleMotion.slide(settled), 1)
                case .highlight:
                    XCTAssertEqual(TitleMotion.wipe(settled, line: units - 1), 1)
                case .pop:
                    XCTAssertEqual(TitleMotion.pop(settled, word: units - 1, of: units), 1)
                case .flash:
                    XCTAssertEqual(TitleMotion.slam(settled), 1)
                    XCTAssertEqual(TitleMotion.flash(settled), 0)
                    XCTAssertEqual(TitleMotion.shake(settled), 0)
                }
                XCTAssertTrue(TitleMotion.still(style, units: units, at: settled))
                XCTAssertFalse(TitleMotion.still(style, units: units, at: settled - 1))
                XCTAssertFalse(TitleMotion.still(style, units: units, at: TitleMotion.endUs - TitleMotion.fadeUs))
            }
        }
    }

    private func assertMonotonic(_ value: (Int64) -> Double, file: StaticString = #filePath, line: UInt = #line) {
        var last = -1.0
        for t in stride(from: Int64(0), through: 2_000, by: 10) {
            let v = value(t * ms)
            XCTAssertGreaterThanOrEqual(v, last, "t=\(t)", file: file, line: line)
            last = v
        }
    }
}
