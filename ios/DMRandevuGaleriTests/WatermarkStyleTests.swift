import XCTest
@testable import DMRandevuGaleri

/// The Android twin is `WatermarkStyleTest.kt`; the cases match one for one.
final class WatermarkStyleTests: XCTestCase {

    func testAnInstallThatNeverChoseKeepsTheDriftingDarkLabel() {
        XCTAssertEqual(WatermarkLook.from(id: nil), .dark)
        XCTAssertEqual(WatermarkPlacement.from(id: nil), .wander)
        // A value written by a later build, or a typo, falls back the same way rather than crashing.
        XCTAssertEqual(WatermarkLook.from(id: "mor"), .dark)
        XCTAssertEqual(WatermarkPlacement.from(id: ""), .wander)
    }

    func testStoredIdsAreTheOnesBothPlatformsWrite() {
        // Renaming one silently resets everyone who picked it, so they are pinned here and in the
        // Android twin.
        XCTAssertEqual(WatermarkLook.allCases.map(\.rawValue), ["koyu", "sari", "beyaz", "golgeli"])
        XCTAssertEqual(WatermarkPlacement.allCases.map(\.rawValue), ["gezinen", "ust", "orta"])
    }

    func testTheLabelStaysInsideTheFrameWhereverItIsPlaced() {
        // Label sizes from a short handle on a landscape frame to a long one on a narrow portrait.
        let sizes: [(Double, Double)] = [(0.10, 0.02), (0.34, 0.04), (0.34, 0.12), (0.62, 0.08), (0.62, 0.30)]
        let seconds = (0...3_000).map { Double($0) * 0.1 } // five minutes
        for placement in WatermarkPlacement.allCases {
            for seed in 0..<20 {
                var generator = SeededGenerator(seed: UInt64(seed))
                let path = WanderPath(using: &generator)
                for (w, h) in sizes {
                    for t in seconds {
                        let c = WatermarkLayout.centre(
                            placement, path: path, seconds: t, labelWidth: w, labelHeight: h
                        )
                        XCTAssertLessThanOrEqual(abs(c.x) + w, 1 + 1e-9, "\(placement) \(w)×\(h) at \(t)")
                        XCTAssertLessThanOrEqual(abs(c.y) + h, 1 + 1e-9, "\(placement) \(w)×\(h) at \(t)")
                    }
                }
            }
        }
    }

    func testTheTopLabelSitsBelowTheReelsHeaderAndAboveItsCaption() {
        var generator = SeededGenerator(seed: 1)
        let path = WanderPath(using: &generator)
        for h in [0.03, 0.05, 0.08] {
            let c = WatermarkLayout.centre(.top, path: path, seconds: 12, labelWidth: 0.34, labelHeight: h)
            XCTAssertEqual(c.x, 0)
            // Top edge, as a share of the frame height from the top.
            XCTAssertEqual((1 - (c.y + h)) / 2, WatermarkLayout.topInset, accuracy: 1e-9)
            // Bottom edge well clear of the lower third, where Reels puts the caption and buttons.
            XCTAssertLessThan((1 - (c.y - h)) / 2, 0.3)
        }
    }

    func testFixedPlacementsDoNotMove() {
        var generator = SeededGenerator(seed: 7)
        let path = WanderPath(using: &generator)
        for placement in [WatermarkPlacement.top, .center] {
            let start = WatermarkLayout.centre(placement, path: path, seconds: 0, labelWidth: 0.34, labelHeight: 0.04)
            for t in 1...600 {
                let now = WatermarkLayout.centre(
                    placement, path: path, seconds: Double(t) * 0.5, labelWidth: 0.34, labelHeight: 0.04
                )
                XCTAssertEqual(now.x, start.x)
                XCTAssertEqual(now.y, start.y)
            }
        }
        let centre = WatermarkLayout.centre(.center, path: path, seconds: 3, labelWidth: 0.6, labelHeight: 0.1)
        XCTAssertEqual(centre.x, 0)
        XCTAssertEqual(centre.y, 0)
    }

    func testTheCentreLabelIsBiggerButFainterThanTheOthers() {
        XCTAssertGreaterThan(WatermarkLayout.widthFraction(.center), WatermarkLayout.widthFraction(.wander))
        for look in WatermarkLook.allCases {
            XCTAssertLessThan(
                WatermarkLayout.opacity(WatermarkStyle(look: look, placement: .center)),
                WatermarkLayout.opacity(WatermarkStyle(look: look, placement: .wander))
            )
        }
    }

    func testTheDefaultLooksExactlyAsTheWatermarkAlwaysHas() {
        let style = WatermarkStyle.default
        XCTAssertEqual(WatermarkLayout.opacity(style), 0.62)
        XCTAssertEqual(WatermarkLayout.widthFraction(style.placement), 0.34)
        XCTAssertEqual(style.look.text, 0xFFFF_FFFF)
        XCTAssertEqual(style.look.band, 0x7300_0000)
    }

    func testTheLabelIsShrunkToItsShareOfTheFrameButNeverEnlarged() {
        for placement in WatermarkPlacement.allCases {
            let share = WatermarkLayout.widthFraction(placement)
            // A long handle on a 1080-wide frame: shrunk to exactly its share.
            let long = WatermarkLayout.scale(placement, labelPixels: 2000, framePixels: 1080)
            XCTAssertEqual(2000 * long / 1080, share, accuracy: 1e-9)
            // A short handle on a 4K frame: left at its drawn size, smaller than its share.
            XCTAssertEqual(WatermarkLayout.scale(placement, labelPixels: 300, framePixels: 3840), 1)
        }
    }

    func testTheLabelAlwaysCarriesExactlyOneAtSign() {
        XCTAssertEqual(Watermark(handle: "trafik_cezasi").label, "@trafik_cezasi")
        XCTAssertEqual(Watermark(handle: "@trafik_cezasi").label, "@trafik_cezasi")
    }
}

/// SplitMix64, so a failing seed can be replayed (the same one `WanderPathTests` uses).
private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
