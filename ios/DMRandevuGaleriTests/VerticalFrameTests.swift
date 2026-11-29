import XCTest
@testable import DMRandevuGaleri

/// Android ikizi `VerticalFrameTest.kt`; durumlar bire bir aynı.
final class VerticalFrameTests: XCTestCase {

    func testStoredIdsAreTheOnesBothPlatformsWrite() {
        XCTAssertEqual(VerticalFill.allCases.map(\.rawValue), ["siyah", "beyaz", "bulanik"])
        XCTAssertEqual(VerticalFill.from(id: nil), .black)
        XCTAssertEqual(VerticalFill.from(id: "mor"), .black)
    }

    func testAVideoThatIsAlready9By16IsLeftAlone() {
        XCTAssertTrue(VerticalFrame.isVertical(width: 1080, height: 1920))
        XCTAssertTrue(VerticalFrame.isVertical(width: 720, height: 1280))
        // Kodlayıcının bir iki piksel kırpması 9:16'yı bozmuyor.
        XCTAssertTrue(VerticalFrame.isVertical(width: 1080, height: 1918))
        XCTAssertNil(VerticalFrame.plan(width: 1080, height: 1920))
        XCTAssertNil(VerticalFrame.plan(width: 576, height: 1024))
        // Boyu bilinmeyen videoya da dokunulmuyor.
        XCTAssertNil(VerticalFrame.plan(width: 0, height: 0))
        XCTAssertFalse(VerticalFrame.isVertical(width: 1920, height: 1080))
    }

    func testALandscapeVideoIsCentredFullWidthWithBarsAboveAndBelow() {
        XCTAssertEqual(VerticalFrame.plan(width: 1920, height: 1080), plan(1080, 1920, 0, 656, 1080, 608))
        // Kare ve 4:5 de aynı yoldan.
        XCTAssertEqual(VerticalFrame.plan(width: 1080, height: 1080), plan(1080, 1920, 0, 420, 1080, 1080))
        XCTAssertEqual(VerticalFrame.plan(width: 1080, height: 1350), plan(1080, 1920, 0, 285, 1080, 1350))
    }

    func testAVideoTallerThan9By16GetsBarsAtTheSides() {
        XCTAssertEqual(VerticalFrame.plan(width: 1080, height: 2340), plan(1080, 1920, 97, 0, 886, 1920))
    }

    func testASmallVideoIsNeverEnlarged() {
        XCTAssertEqual(VerticalFrame.plan(width: 640, height: 360), plan(640, 1138, 0, 389, 640, 360))
    }

    func testEveryPlanIsEvenSizedCentredAndHoldsTheWholeVideo() {
        let sizes = [(1920, 1080), (1280, 720), (1080, 1080), (1080, 1350), (1080, 2340), (3840, 2160),
                     (480, 270), (720, 1600), (2160, 3840 + 200), (1000, 999)]
        for (w, h) in sizes {
            guard let p = VerticalFrame.plan(width: w, height: h) else { return XCTFail("\(w)×\(h) has no plan") }
            for value in [p.width, p.height, p.videoWidth, p.videoHeight] {
                XCTAssertEqual(value % 2, 0, "\(w)×\(h): \(value) is odd")
            }
            XCTAssertTrue(VerticalFrame.isVertical(width: p.width, height: p.height), "\(w)×\(h) is not 9:16")
            XCTAssertLessThanOrEqual(p.width, VerticalFrame.maxWidth)
            XCTAssertEqual(p.width, p.videoLeft * 2 + p.videoWidth)
            XCTAssertEqual(p.height, p.videoTop * 2 + p.videoHeight)
            XCTAssertTrue(p.videoWidth <= w && p.videoHeight <= h, "\(w)×\(h) enlarged")
            // Oran korunuyor (yuvarlama payıyla).
            let ratio = Double(p.videoWidth) / Double(p.videoHeight)
            XCTAssertEqual(ratio, Double(w) / Double(h), accuracy: ratio * 0.01, "\(w)×\(h) distorted")
        }
    }

    private func plan(_ w: Int, _ h: Int, _ l: Int, _ t: Int, _ vw: Int, _ vh: Int) -> VerticalFrame.Plan {
        VerticalFrame.Plan(width: w, height: h, videoLeft: l, videoTop: t, videoWidth: vw, videoHeight: vh)
    }
}
