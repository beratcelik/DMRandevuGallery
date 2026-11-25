import AVFoundation
import XCTest
@testable import DMRandevuGaleri

/// Does the audio that reaches the recognizer still line up with the video it came from?
///
/// Written because the second pass placed a word 1350 ms early on this platform and by exactly
/// the same amount inside a short snippet — a uniform shift, which is what audio going missing
/// from the front of the buffer looks like, not a model being imprecise.
final class AudioPipelineTests: XCTestCase {

    private func clip(_ name: String) -> URL? {
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    func testTheDecodedAudioIsAsLongAsTheVideo() async throws {
        guard let input = clip("censor_test.mp4") else { throw XCTSkip("No censor_test.mp4") }

        let asset = AVURLAsset(url: input)
        let assetUs = try await asset.load(.duration).microseconds ?? 0
        guard let audio = try await AudioTrackDecoder().decode(url: input) else {
            return XCTFail("no audio track")
        }
        print("[pipeline] asset \(assetUs / 1000)ms, decoded \(audio.durationUs / 1000)ms, "
            + "\(audio.frameCount) frames @ \(audio.sampleRate)Hz x\(audio.channelCount)")

        XCTAssertEqual(
            Double(audio.durationUs), Double(assetUs), accuracy: 100_000,
            "the decode lost or gained more than 100ms against the asset"
        )
    }

    /// First moment the signal rises well clear of the noise floor.
    private func onsetMs(_ samples: [Float], rate: Int) -> Int {
        let window = rate / 100 // 10 ms
        guard window > 0, samples.count > window else { return 0 }
        var peak: Float = 0
        for value in samples { peak = max(peak, abs(value)) }
        let threshold = max(0.02, peak * 0.1)
        var index = 0
        while index + window <= samples.count {
            var loudest: Float = 0
            for i in index..<(index + window) { loudest = max(loudest, abs(samples[i])) }
            if loudest >= threshold { return index * 1000 / rate }
            index += window
        }
        return 0
    }
}
