import XCTest
@testable import DMRandevuGaleri

/// Android ikizi `TitleLayoutTest.kt`; durumlar bire bir aynı.
final class TitleLayoutTests: XCTestCase {

    func testStoredIdsAreTheOnesBothPlatformsWrite() {
        XCTAssertEqual(TitleStyle.allCases.map(\.rawValue), ["koseli", "fosforlu", "patlama", "flas"])
        // Hiç seçmemiş ya da tanınmayan bir değer, sahibinin örneğine düşüyor.
        XCTAssertEqual(TitleStyle.from(id: nil), .bracket)
        XCTAssertEqual(TitleStyle.from(id: "neon"), .bracket)
    }

    func testTheTitleSitsJustUnderTheReelsHeaderUnlessAFixedTopWatermarkIsThere() {
        XCTAssertEqual(TitleLayout.top(watermarkBottom: nil), TitleLayout.topInset, accuracy: 1e-9)
        XCTAssertEqual(TitleLayout.topInset, WatermarkLayout.topInset, accuracy: 1e-9)
        XCTAssertEqual(TitleLayout.top(watermarkBottom: 0.16), 0.16 + TitleLayout.watermarkGap, accuracy: 1e-9)
    }

    func testInA9By16FrameTheTitleSitsInTheBarJustAboveTheVideoWhenItFits() {
        // 1920'lik karede video 656'da başlıyor: 0,1 boyundaki başlık videonun hemen üstüne.
        let videoTop = 656.0 / 1920
        let top = TitleLayout.autoTop(base: TitleLayout.topInset, blockHeight: 0.1, videoTop: videoTop)
        XCTAssertEqual(top, videoTop - TitleLayout.videoGap - 0.1, accuracy: 1e-9)
        XCTAssertGreaterThanOrEqual(top, TitleLayout.topInset)
        // Banda sığmıyorsa (4:5 videonun 285 piksellik bandı) her zamanki yerinde.
        XCTAssertEqual(TitleLayout.autoTop(base: TitleLayout.topInset, blockHeight: 0.1, videoTop: 285.0 / 1920),
                       TitleLayout.topInset, accuracy: 1e-9)
        // Çerçeve yoksa her zamanki yerinde.
        XCTAssertEqual(TitleLayout.autoTop(base: TitleLayout.topInset, blockHeight: 0.1, videoTop: nil),
                       TitleLayout.topInset, accuracy: 1e-9)
    }

    func testTheTitleGoesIntoTheFrameOnlyWhenTheBarsAreAboveAndBelow() {
        XCTAssertTrue(TitleLayout.usesFrame(VerticalFrame.plan(width: 1920, height: 1080)))
        XCTAssertTrue(TitleLayout.usesFrame(VerticalFrame.plan(width: 1080, height: 1350)))
        // Telefon ekranı kaydı: bantlar yanlarda; başlık videonun kendi karesinde kalıyor.
        XCTAssertFalse(TitleLayout.usesFrame(VerticalFrame.plan(width: 1080, height: 2340)))
        XCTAssertFalse(TitleLayout.usesFrame(nil))
        let canvas = TitleLayout.canvasInFrame(VerticalFrame.plan(width: 1920, height: 1080)!, watermarkBottomOnVideo: 0.2)
        XCTAssertEqual(canvas.width, 1080)
        XCTAssertEqual(canvas.height, 1920)
        XCTAssertEqual(canvas.videoTop!, 656.0 / 1920, accuracy: 1e-9)
        // Videodaki filigran çerçeveye çevriliyor: videonun %20'si, 656'dan başlayan 608'lik videoda.
        XCTAssertEqual(canvas.watermarkBottom!, (656 + 0.2 * 608) / 1920, accuracy: 1e-9)
    }

    func testADraggedTitleNeverLeavesTheFrame() {
        func clamp(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> [Double] {
            let p = TitleLayout.clampPosition(TitlePosition(x: x, y: y), blockWidth: w, blockHeight: h,
                                              frameWidth: 1080, frameHeight: 1920)
            return [p.left, p.top]
        }
        XCTAssertEqual(clamp(0.1, 0.2, 500, 300), [108, 384])
        // Sağa ve aşağı taşan konum kenara yaslanıyor.
        XCTAssertEqual(clamp(0.9, 0.95, 500, 300), [580, 1620])
        XCTAssertEqual(clamp(-0.3, -1, 500, 300), [0, 0])
        // Kareden büyük blok sol üste yaslanıyor.
        XCTAssertEqual(clamp(0.5, 0.5, 2000, 3000), [0, 0])
    }

    func testOnlyTheFixedTopWatermarkHasABottomEdgeTheTitleMustClear() {
        XCTAssertNil(WatermarkLayout.bottomEdge(.wander, labelWidth: 800, labelHeight: 134, frameWidth: 1080, frameHeight: 1920))
        XCTAssertNil(WatermarkLayout.bottomEdge(.center, labelWidth: 800, labelHeight: 134, frameWidth: 1080, frameHeight: 1920))
        // 800 piksellik etiket 1080'lik karede payına (0,34) küçülüyor.
        let scale = 0.34 * 1080 / 800
        XCTAssertEqual(
            WatermarkLayout.bottomEdge(.top, labelWidth: 800, labelHeight: 134, frameWidth: 1080, frameHeight: 1920)!,
            WatermarkLayout.topInset + 134 * scale / 1920,
            accuracy: 1e-9
        )
    }

    func testTheBracketsBoxesStartInsideTheBarSoItReadsAsABracket() {
        let size = 70.0
        let g = TitleLayout.geometry(
            .bracket, frameWidth: 1080, frameHeight: 1920, top: 0.12, size: size, lineWidths: [600, 700, 300]
        )
        let bar = try! XCTUnwrap(g.bar)
        XCTAssertEqual(g.boxes.count, 3)
        for box in g.boxes {
            // Kutu bandın içinden başlıyor: bandın solunda kırmızı bir şerit açıkta, sağı örtülü.
            XCTAssertTrue(box.left > bar.left && box.left < bar.right)
        }
        // Kutular arasında boşluk yok; bant üstten ve alttan taşıyor.
        XCTAssertEqual(g.boxes[0].bottom, g.boxes[1].top, accuracy: 1e-3)
        XCTAssertTrue(bar.top < g.boxes[0].top && bar.bottom > g.boxes[2].bottom)
        // Üst kenar istenen yerde: bandın tepesi.
        XCTAssertEqual(bar.top, 0.12 * 1920, accuracy: 1e-2)
        // Her satırın kutusu kendi genişliğinde.
        XCTAssertEqual(g.boxes[1].width, 700 + 2 * TitleLayout.padX * size, accuracy: 1e-3)
    }

    func testPopAndFlashAreCentredBracketAndHighlighterHangFromTheLeftMargin() {
        for style in [TitleStyle.pop, .flash] {
            let g = TitleLayout.geometry(style, frameWidth: 1080, frameHeight: 1920, top: 0.12, size: 80, lineWidths: [400, 900])
            for box in g.boxes { XCTAssertEqual(box.centreX, 540, accuracy: 1e-3) }
        }
        let g = TitleLayout.geometry(.highlight, frameWidth: 1080, frameHeight: 1920, top: 0.12, size: 80, lineWidths: [400, 900])
        for box in g.boxes { XCTAssertEqual(box.left, 1080 * TitleLayout.margin, accuracy: 1e-3) }
        // Fosforlu satırlar arasında küçük bir boşluk var.
        XCTAssertGreaterThan(g.boxes[1].top, g.boxes[0].bottom)
    }

    func testAFullWidthLineStillFitsBetweenTheMargins() {
        let edge = min(TitleLayout.margin, TitleLayout.popMargin)
        for style in TitleStyle.allCases {
            let size = TitleLayout.textPixels(style, frameWidth: 1080, frameHeight: 1920)
            let widest = TitleLayout.maxTextWidth(style, frameWidth: 1080, size: size)
            let g = TitleLayout.geometry(style, frameWidth: 1080, frameHeight: 1920, top: 0.12, size: size, lineWidths: [widest])
            let box = g.boxes[0]
            XCTAssertGreaterThanOrEqual(box.left, 1080 * edge - 1e-3, "\(style)")
            XCTAssertLessThanOrEqual(box.right, 1080 * (1 - edge) + 1e-3, "\(style)")
        }
    }

    func testTypeIsSizedFromTheShortSideSoALandscapeTitleDoesNotSpanTheFrame() {
        for style in TitleStyle.allCases {
            XCTAssertEqual(
                TitleLayout.textPixels(style, frameWidth: 1080, frameHeight: 1920),
                TitleLayout.textPixels(style, frameWidth: 1920, frameHeight: 1080),
                accuracy: 1e-3
            )
        }
    }
}
