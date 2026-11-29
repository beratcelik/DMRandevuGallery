import AVFoundation
import CoreImage
import Vision
import XCTest

@testable import DMRandevuGaleri

/// What the export actually does to a real video: are the faces gone, are the plates flattened,
/// and does an untouched export stay untouched.
///
/// These need a clip to work on. Point `DMRANDEVU_SAMPLE_VIDEO` at one, or drop `sample.mp4` in
/// the host app's Documents directory on the device; without it every test here skips rather than
/// failing, the same way the Android instrumented tests do.
final class VideoExportTests: XCTestCase {

    private let exporter = VideoExporter(
        // These exercise the picture, not the audio; the censor is never switched on.
        audioCensor: AudioCensor()
    )

    private lazy var sample: URL? = {
        if let path = ProcessInfo.processInfo.environment["DMRANDEVU_SAMPLE_VIDEO"],
           FileManager.default.fileExists(atPath: path) {
            return URL(fileURLWithPath: path)
        }
        let documents = FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("sample.mp4")
        return FileManager.default.fileExists(atPath: documents.path) ? documents : nil
    }()

    // MARK: - Faces

    /// The detector should struggle to find in the export what it found easily in the original.
    func testFaceBlurLeavesAlmostNothingToDetect() async throws {
        #if targetEnvironment(simulator)
        // Vision answers "could not create inference context" for face detection in the
        // simulator. The plate model and the whole export path run fine there; only this one
        // needs real hardware.
        throw XCTSkip("Vision's face detector needs a device")
        #else
        let input = try sampleVideo()
        let output = try scratch("faces.mp4")

        let result = try await exporter.export(
            input: input,
            output: output,
            options: ExportOptions(blurFaces: true)
        ) { _ in }

        guard case .exported(let url, let blurred, _) = result, blurred?.isEmpty == false else {
            throw XCTSkip("No faces in the sample — use a clip with a visible face")
        }

        let before = try await faceCount(in: input)
        let after = try await faceCount(in: url)
        XCTAssertGreaterThan(before, 0, "the sample has to have faces for this to mean anything")
        XCTAssertLessThanOrEqual(
            Double(after),
            Double(before) * Self.maxFacesLeft,
            "\(after) of \(before) sampled faces survived the mosaic"
        )
        #endif
    }

    // MARK: - Plates

    /// Deliberately *not* "the detector no longer finds a plate in the export" — it still does,
    /// and should. A mosaicked plate is still plate-shaped and still sitting where plates sit;
    /// what has gone is the number. So this asks a question the export can answer on its own:
    /// inside each box the detector pointed at, has the picture gone flat? A mosaic cell is a
    /// single colour, so the fine detail plate characters are made of cannot survive one.
    func testPlateBlurFlattensThePlatesItFound() async throws {
        let input = try sampleVideo()
        let output = try scratch("plates.mp4")

        let result = try await exporter.export(
            input: input,
            output: output,
            options: ExportOptions(blurPlates: true)
        ) { _ in }

        guard case .exported(let url, let covered, _) = result, let covered, !covered.isEmpty else {
            throw XCTSkip("No plates in the sample — use a clip with a visible plate")
        }

        let before = try await detail(in: input, covered: covered)
        let after = try await detail(in: url, covered: covered)
        guard !before.isEmpty else {
            throw XCTSkip("No frame with exactly one plate to measure")
        }

        let was = before.sorted()[before.count / 2]
        let now = after.sorted()[after.count / 2]
        XCTAssertLessThan(
            now,
            was * Self.maxDetailKept,
            "plate regions kept their detail (\(was) -> \(now)) — the mosaic is missing them"
        )
    }

    // MARK: - Watermark

    func testWatermarkKeepsTheVideoIntact() async throws {
        // Her renk bir kez, konumlar arasında dolaşarak: dördü de aynı yoldan geçiyor ama her biri
        // ayrı çiziliyor (şeritsiz gölgeli olan tuvali büyütüyor, ortadaki daha büyük yazıyla).
        let styles = [
            WatermarkStyle.default,
            WatermarkStyle(look: .yellow, placement: .top),
            WatermarkStyle(look: .light, placement: .center),
            WatermarkStyle(look: .shadow, placement: .top)
        ]
        for style in styles {
            try await assertExportsIntact(style)
        }
    }

    /// Sarı etiket gerçekten basılıyor ve `.top`'un dediği yerde duruyor: aynı karede, karenin üst
    /// üçte birinde sarı piksel sayısı belirgin biçimde artıyor, alt yarıda artmıyor.
    func testYellowLabelLandsAtTheTop() async throws {
        let input = try sampleVideo()
        let output = try scratch("watermark-yellow.mp4")

        let result = try await exporter.export(
            input: input,
            output: output,
            options: ExportOptions(
                watermark: Watermark(
                    handle: "trafik_cezasi",
                    style: WatermarkStyle(look: .yellow, placement: .top)
                )
            )
        ) { _ in }
        guard case .exported(let url, _, _) = result else {
            return XCTFail("A watermark always changes the picture, so this must re-encode")
        }

        let before = try await frame(at: 1, of: input)
        let after = try await frame(at: 1, of: url)
        let topGain = yellowPixels(after, rows: 0..<(1.0 / 3)) - yellowPixels(before, rows: 0..<(1.0 / 3))
        let bottomGain = yellowPixels(after, rows: 0.5..<1) - yellowPixels(before, rows: 0.5..<1)
        XCTAssertGreaterThan(topGain, 500, "no yellow label in the top third")
        XCTAssertLessThan(bottomGain, topGain / 10, "yellow appeared in the bottom half")
    }

    // MARK: - Subtitles

    /// İlk üç saniye boyunca konuşulan altı kelime; sunucunun yerine. Sınanan şey altyazının çizilip
    /// doğru yere basılması. Android ikizi `SubtitleExportTest`.
    private struct FakeTranscriber: Transcriber {
        func transcribe(input: URL, source: SpeechSource) async throws -> [TimedWord] {
            "bugün trafikte kırmızı ışıkta geçen bir araç".split(separator: " ").enumerated().map { i, word in
                TimedWord(text: String(word), startUs: Int64(i) * 450_000, endUs: Int64(i) * 450_000 + 400_000)
            }
        }
    }

    func testClassicSubtitlesAreBurnedInAboveTheBottomBand() async throws {
        let (before, after) = try await exportAndGrab(.classic, name: "subtitles-classic.mp4")
        // Beyaz yazı ve siyah kontur: altyazının durduğu bantta beyaz piksel belirgin biçimde artıyor,
        // karenin üst yarısında artmıyor.
        let bandGain = pixels(after, rows: 0.55..<0.78, whiteTest) - pixels(before, rows: 0.55..<0.78, whiteTest)
        let topGain = pixels(after, rows: 0..<0.5, whiteTest) - pixels(before, rows: 0..<0.5, whiteTest)
        XCTAssertGreaterThan(bandGain, 1_500, "no subtitle in the lower band")
        XCTAssertLessThan(topGain, bandGain / 10, "subtitle pixels in the top half")
    }

    func testWordsStyleHighlightsTheWordBeingSaid() async throws {
        let (before, after) = try await exportAndGrab(.words, name: "subtitles-words.mp4")
        // Saniye 1'de ikinci altyazının bir kelimesi söyleniyor: sarı.
        let gain = pixels(after, rows: 0..<1, yellowTest) - pixels(before, rows: 0..<1, yellowTest)
        XCTAssertGreaterThan(gain, 500, "no highlighted word")
    }

    private func exportAndGrab(_ style: SubtitleStyle, name: String) async throws -> (CGImage, CGImage) {
        let input = try sampleVideo()
        let output = try scratch(name)
        let exporter = VideoExporter(audioCensor: AudioCensor(), transcriber: FakeTranscriber())
        let result = try await exporter.export(
            input: input,
            output: output,
            options: ExportOptions(subtitles: style, speech: SpeechSource(mediaURL: "test://clip", salonId: "test"))
        ) { _ in }
        guard case .exported(let url, _, _) = result else {
            XCTFail("Subtitles have to re-encode")
            throw XCTSkip("no export")
        }
        return (try await frame(at: 1, of: input), try await frame(at: 1, of: url))
    }

    // MARK: - Title

    // Başlık gerçekten videoya basılıyor mu: üstteki bantta, ilk saniyelerde, biçimin renginde — ve
    // dört saniyeden sonra kalkmış mı. Android ikizi `TitleExportTest.kt`.

    func testBracketTitleIsWhiteBoxesBesideARedBar() async throws {
        let frames = try await exportTitle(.bracket)
        XCTAssertGreaterThan(titleGain(frames, redTest), 2_000, "no red bar")
        XCTAssertGreaterThan(titleGain(frames, whiteTest), 20_000, "no white boxes")
        assertTitleGone(frames)
    }

    func testHighlightTitleIsYellow() async throws {
        let frames = try await exportTitle(.highlight)
        XCTAssertGreaterThan(titleGain(frames, yellowTest), 20_000, "no yellow")
        assertTitleGone(frames)
    }

    func testPopTitleIsWhiteLettering() async throws {
        let frames = try await exportTitle(.pop)
        XCTAssertGreaterThan(titleGain(frames, whiteTest), 5_000, "no lettering")
        assertTitleGone(frames)
    }

    func testFlashTitleIsRedBoxes() async throws {
        let frames = try await exportTitle(.flash)
        XCTAssertGreaterThan(titleGain(frames, redTest), 20_000, "no red boxes")
        assertTitleGone(frames)
    }

    /// Kaynağın ve dışa aktarılanın karesi, başlık dururken (2 sn) ve kalktıktan sonra (4,6 sn).
    private struct TitleFrames {
        let before: CGImage
        let shown: CGImage
        let beforeLate: CGImage
        let late: CGImage
    }

    private func exportTitle(_ style: TitleStyle) async throws -> TitleFrames {
        let input = try sampleVideo()
        let output = try scratch("title-\(style.rawValue).mp4")
        let title = VideoTitle(text: "Sonunda Kaynakçılar\nÖğrenci çocukları da\nİsyan ettirdi!", style: style)
        let result = try await exporter.export(input: input, output: output, options: ExportOptions(title: title)) { _ in }
        guard case .exported(let url, _, _) = result else {
            XCTFail("A title has to re-encode")
            throw XCTSkip("no export")
        }
        return TitleFrames(
            before: try await frame(at: 2, of: input),
            shown: try await frame(at: 2, of: url),
            beforeLate: try await frame(at: 4.6, of: input),
            late: try await frame(at: 4.6, of: url)
        )
    }

    /// Başlık bandında (karenin üstten %10'u ile %45'i arası) `test`'e uyan piksel artışı.
    private func titleGain(_ frames: TitleFrames, _ test: (UInt8, UInt8, UInt8) -> Bool) -> Int {
        pixels(frames.shown, rows: 0.10..<0.45, test) - pixels(frames.before, rows: 0.10..<0.45, test)
    }

    private func assertTitleGone(_ frames: TitleFrames) {
        for test in [redTest, yellowTest] {
            let left = pixels(frames.late, rows: 0.10..<0.45, test) - pixels(frames.beforeLate, rows: 0.10..<0.45, test)
            XCTAssertLessThan(left, 1_500, "title still there after four seconds")
        }
    }

    // MARK: - 9:16

    // Yatay bir video 1080×1920 bir kareye ortalanıyor, bantlar seçilen dolguda; zaten dikey olan video
    // yeniden kodlanmıyor. Yatay klip `DMRANDEVU_LANDSCAPE_VIDEO` ile veriliyor, yoksa atlanıyor.
    // Android ikizi `VerticalExportTest.kt`.

    func testVerticalBlackBarsAboveAndBelow() async throws {
        let frame = try await exportLandscape(.black)
        let black: (UInt8, UInt8, UInt8) -> Bool = { r, g, b in r < 20 && g < 20 && b < 20 }
        XCTAssertGreaterThan(share(frame, rows: 0.05..<0.25, black), 0.98, "bars are not black")
        XCTAssertGreaterThan(share(frame, rows: 0.75..<0.95, black), 0.98, "bars are not black")
        XCTAssertLessThan(share(frame, rows: 0.40..<0.60, black), 0.5, "the video is missing")
    }

    func testVerticalWhiteBars() async throws {
        let frame = try await exportLandscape(.white)
        XCTAssertGreaterThan(share(frame, rows: 0.05..<0.25, whiteTest), 0.98, "bars are not white")
    }

    func testVerticalBlurredBarsCarryThePicture() async throws {
        let frame = try await exportLandscape(.blur)
        let flat: (UInt8, UInt8, UInt8) -> Bool = { r, g, b in (r < 20 && g < 20 && b < 20) || (r > 235 && g > 235 && b > 235) }
        XCTAssertLessThan(share(frame, rows: 0.05..<0.25, flat), 0.2, "bars are flat")
    }

    func testVerticalTitleSitsInTheBarAboveTheVideo() async throws {
        // Videonun üstünde bant kalıyorsa başlık oraya, videonun hemen üstüne iniyor (TitleLayout.autoTop).
        let frame = try await exportLandscape(.black, title: VideoTitle(text: "Köprüde zincirleme kaza", style: .flash))
        // Video 656..1264 arasında (karenin %34'ü ile %66'sı).
        XCTAssertGreaterThan(share(frame, rows: 0.12..<0.34, redTest), 0.01, "no title in the bar")
        XCTAssertLessThan(share(frame, rows: 0.35..<0.65, redTest), 0.001, "the title is on the picture")
    }

    func testVerticalDraggedTitleStaysWhereItWasPut() async throws {
        // Elle verilen yer çerçevenin oranı: alt banda konan başlık orada çıkıyor.
        let title = VideoTitle(text: "Köprüde zincirleme kaza", style: .flash, position: TitlePosition(x: 0.1, y: 0.75))
        let frame = try await exportLandscape(.black, title: title, name: "vertical-dragged.mp4")
        XCTAssertGreaterThan(share(frame, rows: 0.74..<0.90, redTest), 0.01, "no title in the lower bar")
        XCTAssertLessThan(share(frame, rows: 0.05..<0.66, redTest), 0.001, "the title is still at the top")
    }

    func testVerticalLeavesAnAlreadyVerticalVideoAlone() async throws {
        let input = try sampleVideo()
        let size = try await size(of: AVURLAsset(url: input))
        try XCTSkipUnless(VerticalFrame.isVertical(width: Int(size.width), height: Int(size.height)), "the sample is not 9:16")
        let result = try await exporter.export(
            input: input, output: try scratch("vertical-untouched.mp4"), options: ExportOptions(vertical: .blur)
        ) { _ in }
        guard case .nothingToDo = result else { return XCTFail("an already vertical video was re-encoded") }
    }

    private func exportLandscape(_ fill: VerticalFill, title: VideoTitle? = nil, name: String? = nil) async throws -> CGImage {
        guard let path = ProcessInfo.processInfo.environment["DMRANDEVU_LANDSCAPE_VIDEO"],
              FileManager.default.fileExists(atPath: path) else {
            throw XCTSkip("Set DMRANDEVU_LANDSCAPE_VIDEO to a landscape clip to run this")
        }
        let output = try scratch(name ?? "vertical-\(fill.rawValue)\(title == nil ? "" : "-title").mp4")
        let result = try await exporter.export(
            input: URL(fileURLWithPath: path), output: output, options: ExportOptions(title: title, vertical: fill)
        ) { _ in }
        guard case .exported(let url, _, _) = result else {
            XCTFail("A landscape video has to be reframed")
            throw XCTSkip("no export")
        }
        let size = try await size(of: AVURLAsset(url: url))
        XCTAssertEqual(size.width, 1080)
        XCTAssertEqual(size.height, 1920)
        return try await frame(at: 2, of: url)
    }

    /// `rows` bandındaki piksellerin `test`'e uyan payı.
    private func share(_ image: CGImage, rows: Range<Double>, _ test: (UInt8, UInt8, UInt8) -> Bool) -> Double {
        let all = Double(image.width) * Double(image.height) * (rows.upperBound - rows.lowerBound)
        return Double(pixels(image, rows: rows, test)) / all
    }

    private let redTest: (UInt8, UInt8, UInt8) -> Bool = { r, g, b in r > 190 && g < 60 && b < 60 }
    private let whiteTest: (UInt8, UInt8, UInt8) -> Bool = { r, g, b in r > 235 && g > 235 && b > 235 }
    private let yellowTest: (UInt8, UInt8, UInt8) -> Bool = { r, g, b in r > 200 && g > 170 && b < 80 }

    private func assertExportsIntact(_ style: WatermarkStyle) async throws {
        let input = try sampleVideo()
        let output = try scratch("watermark.mp4")

        let result = try await exporter.export(
            input: input,
            output: output,
            options: ExportOptions(watermark: Watermark(handle: "trafik_cezasi", style: style))
        ) { _ in }

        guard case .exported(let url, _, _) = result else {
            return XCTFail("A watermark always changes the picture, so this must re-encode (\(style))")
        }

        let original = AVURLAsset(url: input)
        let marked = AVURLAsset(url: url)
        let originalSize = try await size(of: original)
        let markedSize = try await size(of: marked)

        XCTAssertEqual(markedSize.width, originalSize.width, "frame width preserved")
        XCTAssertEqual(markedSize.height, originalSize.height, "frame height preserved")
        // Hoisted out of the assertions: XCTAssert's arguments are autoclosures, which cannot
        // await.
        let markedDuration = CMTimeGetSeconds(try await marked.load(.duration))
        let originalDuration = CMTimeGetSeconds(try await original.load(.duration))
        XCTAssertEqual(markedDuration, originalDuration, accuracy: 0.2, "duration preserved")

        let hasAudio = try await !marked.loadTracks(withMediaType: .audio).isEmpty
        let hadAudio = try await !original.loadTracks(withMediaType: .audio).isEmpty
        XCTAssertEqual(hasAudio, hadAudio, "the audio track survives the video-only pass")
    }

    /// Nothing asked for means nothing done — no re-encode, and the caller delivers the original.
    func testNoOptionsMeansNoReEncode() async throws {
        let input = try sampleVideo()
        let output = try scratch("untouched.mp4")

        let result = try await exporter.export(
            input: input,
            output: output,
            options: .none
        ) { _ in }

        guard case .nothingToDo = result else {
            return XCTFail("An empty option set must not re-encode anything")
        }
        XCTAssertFalse(
            FileManager.default.fileExists(atPath: output.path),
            "and must not write a file either"
        )
    }

    // MARK: - Measuring

    /// The frame at `seconds`, upright as a viewer sees it.
    private func frame(at seconds: Double, of url: URL) async throws -> CGImage {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        return try await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 600)).image
    }

    /// Sarıya yakın piksel sayısı, karenin `rows` yükseklik bandında (0 = üst kenar).
    private func yellowPixels(_ image: CGImage, rows: Range<Double>) -> Int {
        pixels(image, rows: rows) { r, g, b in r > 190 && g > 160 && b < 90 }
    }

    /// `test`'i geçen piksel sayısı, karenin `rows` yükseklik bandında (0 = üst kenar).
    private func pixels(_ image: CGImage, rows: Range<Double>, _ test: (UInt8, UInt8, UInt8) -> Bool) -> Int {
        let width = image.width
        let height = image.height
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        pixels.withUnsafeMutableBytes { buffer in
            let context = CGContext(
                data: buffer.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            )
            context?.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        // A bitmap context's memory starts at the top row, whatever its drawing coordinates say.
        var count = 0
        for y in Int(Double(height) * rows.lowerBound)..<Int(Double(height) * rows.upperBound) {
            for x in 0..<width {
                let i = (y * width + x) * 4
                if test(pixels[i], pixels[i + 1], pixels[i + 2]) { count += 1 }
            }
        }
        return count
    }

    /// Faces the detector finds across the clip, sampled at a fixed rate.
    private func faceCount(in url: URL) async throws -> Int {
        var found = 0
        try await forEachSampledFrame(in: url) { image, _ in
            let request = VNDetectFaceRectanglesRequest()
            request.revision = VNDetectFaceRectanglesRequestRevision3
            try? VNImageRequestHandler(ciImage: image).perform([request])
            found += request.results?.count ?? 0
        }
        return found
    }

    /// Detail inside each plate box the export covered, frame by frame.
    private func detail(in url: URL, covered: BlurTimeline) async throws -> [Double] {
        let context = CIContext()
        var measured: [Double] = []
        try await forEachSampledFrame(in: url) { image, timeUS in
            guard let regions = covered.regions(at: timeUS), regions.count == 1,
                  let region = regions.first else { return }
            let frame = image.extent
            // Well inside the mosaic, away from its softened rim.
            let halfWidth = region.box.width / 2 * frame.width * Self.core
            let halfHeight = region.box.height / 2 * frame.height * Self.core
            let centreY = (1 - region.box.midY) * frame.height
            let rect = CGRect(
                x: region.box.midX * frame.width - halfWidth,
                y: centreY - halfHeight,
                width: halfWidth * 2,
                height: halfHeight * 2
            ).intersection(frame).integral
            guard rect.width >= 3, rect.height >= 1 else { return }
            if let step = meanNeighbourStep(image, rect, context) { measured.append(step) }
        }
        return measured
    }

    /// Mean brightness step between neighbouring pixels — what a mosaic destroys.
    private func meanNeighbourStep(_ image: CIImage, _ rect: CGRect, _ context: CIContext) -> Double? {
        let width = Int(rect.width)
        let height = Int(rect.height)
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        pixels.withUnsafeMutableBytes { buffer in
            context.render(
                image,
                toBitmap: buffer.baseAddress!,
                rowBytes: width * 4,
                bounds: rect,
                format: .RGBA8,
                colorSpace: CGColorSpace(name: CGColorSpace.sRGB)
            )
        }

        var total = 0.0
        var count = 0
        for row in 0..<height {
            for column in 0..<(width - 1) {
                let here = (row * width + column) * 4
                let next = here + 4
                total += abs(luma(pixels, here) - luma(pixels, next))
                count += 1
            }
        }
        return count == 0 ? nil : total / Double(count)
    }

    private func luma(_ pixels: [UInt8], _ offset: Int) -> Double {
        0.299 * Double(pixels[offset])
            + 0.587 * Double(pixels[offset + 1])
            + 0.114 * Double(pixels[offset + 2])
    }

    /// Walks the video at ``sampleMS``, handing each frame over upright.
    private func forEachSampledFrame(
        in url: URL,
        _ body: (CIImage, Int64) throws -> Void
    ) async throws {
        let asset = AVURLAsset(url: url)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { return }
        let orientation = RegionScanner.orientation(from: try await track.load(.preferredTransform))

        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(
            track: track,
            outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
        )
        reader.add(output)
        reader.startReading()
        defer { reader.cancelReading() }

        var nextUS: Int64 = 0
        while let buffer = output.copyNextSampleBuffer() {
            guard let timeUS = CMSampleBufferGetPresentationTimeStamp(buffer).microseconds,
                  timeUS >= nextUS,
                  let pixels = CMSampleBufferGetImageBuffer(buffer) else { continue }
            nextUS = timeUS + Self.sampleMS * 1_000
            try body(CIImage(cvPixelBuffer: pixels).oriented(orientation), timeUS)
        }
    }

    private func size(of asset: AVURLAsset) async throws -> CGSize {
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            return .zero
        }
        let natural = try await track.load(.naturalSize)
        let transform = try await track.load(.preferredTransform)
        let oriented = natural.applying(transform)
        return CGSize(width: abs(oriented.width), height: abs(oriented.height))
    }

    // MARK: - Fixtures

    private func sampleVideo() throws -> URL {
        try XCTUnwrap(sample, "no sample video")
    }

    private func scratch(_ name: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: url)
        return url
    }

    override func setUpWithError() throws {
        try XCTSkipIf(sample == nil, "Set DMRANDEVU_SAMPLE_VIDEO to a clip to run these")
    }

    private static let sampleMS: Int64 = 200

    /// How many of the originally-detected faces may still be findable. Not zero: the detector
    /// occasionally fires on a mosaicked blob, and the two files do not decode to identical
    /// moments.
    private static let maxFacesLeft = 0.15

    /// Well inside the mosaic, away from its softened rim.
    private static let core: CGFloat = 0.5

    /// How much of the plate's own detail may survive. Not zero: a small plate gets only a few
    /// mosaic cells across it, and their edges are themselves detail, as is what the encoder puts
    /// back. What must go is the black-on-white contrast of the characters.
    private static let maxDetailKept = 0.7
}
