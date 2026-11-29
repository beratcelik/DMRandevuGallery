import AVFoundation
import CoreImage
import Foundation

/// The one place a frame is filtered, used by the export and by the player alike.
///
/// Deliberately shared rather than reimplemented per surface: a preview that is a
/// re-implementation is a preview that can quietly stop matching what actually gets written to
/// the file.
enum VideoFilterPipeline {

    /// A composition that applies `blur`, `subtitles`, `title` and `watermark` to every frame of
    /// `asset`, or nil when none was asked for.
    ///
    /// The composition works for playback and for export without change — an `AVPlayerItem` and an
    /// `AVAssetExportSession` both take one.
    static func composition(
        for asset: AVAsset,
        blur: BlurTimeline?,
        watermark: Watermark?,
        subtitles: SubtitleOverlay? = nil,
        title: TitleOverlay? = nil,
        vertical: VerticalFrameRenderer? = nil
    ) async throws -> AVMutableVideoComposition? {
        let mosaic = try blur.flatMap { timeline -> MosaicRenderer? in
            timeline.isEmpty ? nil : try MosaicRenderer(timeline: timeline)
        }
        let mark = watermark.map { WatermarkOverlay(watermark: $0) }
        guard mosaic != nil || mark != nil || subtitles != nil || title != nil || vertical != nil else { return nil }

        let composition = try await AVMutableVideoComposition.videoComposition(
            with: asset
        ) { request in
            // `sourceImage` already has the container's rotation applied, so a portrait clip
            // arrives portrait and the whole pipeline works in the upright frame — the same space
            // the detectors reported their boxes in.
            let timeUS = request.compositionTime.microseconds ?? 0
            var image = request.sourceImage
            if let mosaic { image = mosaic.apply(to: image, at: timeUS) }
            if let subtitles { image = subtitles.apply(to: image, at: timeUS) }
            // Başlık altyazının üstünde, filigranın altında.
            if let title, !title.inFrame { image = title.apply(to: image, at: timeUS) }
            // Filigran en üstte: bir altyazı onu örtmesin.
            if let mark { image = mark.apply(to: image, at: timeUS) }
            // 9:16 çerçeve videoya basılanlardan SONRA: mozaik, altyazı ve filigran videonun kendi
            // karesinde, oynatıcıda görüldüğü gibi; çerçeve yalnızca dolgu ekliyor.
            if let vertical { image = vertical.apply(to: image) }
            // Videonun üstünde bant kalıyorsa başlık çerçeveden de SONRA, o banda basılıyor (sahibi
            // 9:16'yı açınca başlığın siyah alana gelmesini istedi; bkz. TitleLayout.autoTop).
            if let title, title.inFrame { image = title.apply(to: image, at: timeUS) }
            request.finish(with: image, context: nil)
        }
        if let vertical { composition.renderSize = vertical.renderSize }

        // The kernel is plain SDR maths and cannot read HDR input meaningfully. Pinning the
        // working space to Rec. 709 tone-maps anything wider on the way in, which is a no-op for
        // the SDR videos Instagram actually delivers.
        composition.colorPrimaries = AVVideoColorPrimaries_ITU_R_709_2
        composition.colorTransferFunction = AVVideoTransferFunction_ITU_R_709_2
        composition.colorYCbCrMatrix = AVVideoYCbCrMatrix_ITU_R_709_2
        return composition
    }

    /// A composition for playback whose watermark can be switched on and off without rebuilding
    /// it. See ``WatermarkSwitch`` for why that matters.
    static func previewComposition(
        for asset: AVAsset,
        watermark: WatermarkSwitch
    ) async throws -> AVMutableVideoComposition {
        // One path per video. The switch keeps a single watermark across videos, so without this
        // every video in the feed would start the label in the same place.
        let path = WanderPath()
        let composition = try await AVMutableVideoComposition.videoComposition(
            with: asset
        ) { request in
            guard let mark = watermark.overlay() else {
                request.finish(with: request.sourceImage, context: nil)
                return
            }
            let timeUS = request.compositionTime.microseconds ?? 0
            request.finish(
                with: mark.apply(to: request.sourceImage, at: timeUS, along: path),
                context: nil
            )
        }
        composition.colorPrimaries = AVVideoColorPrimaries_ITU_R_709_2
        composition.colorTransferFunction = AVVideoTransferFunction_ITU_R_709_2
        composition.colorYCbCrMatrix = AVVideoYCbCrMatrix_ITU_R_709_2
        return composition
    }
}
