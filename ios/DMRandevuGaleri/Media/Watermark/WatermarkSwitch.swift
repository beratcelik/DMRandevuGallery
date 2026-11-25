import Foundation

/// The watermark the player should be drawing right now.
///
/// Held apart from the video composition on purpose. Replacing an `AVPlayerItem`'s
/// `videoComposition` makes AVFoundation rebuild its render pipeline, which the operator sees as
/// the video stopping and picking up again — switching the watermark on and off looked exactly
/// like it was pausing the video. Installing the composition once and letting it read this switch
/// on every frame means a toggle, or a new colour or place picked in Settings, costs nothing at all.
///
/// Read from the composition's render threads and written from the main actor, so it locks.
final class WatermarkSwitch: @unchecked Sendable {

    private let lock = NSLock()
    private var watermark: Watermark?

    /// Rebuilt only when the watermark changes: the label is drawn once and reused per frame.
    private var current: WatermarkOverlay?

    var isOn: Bool {
        lock.lock()
        defer { lock.unlock() }
        return watermark != nil
    }

    func set(_ watermark: Watermark?) {
        lock.lock()
        defer { lock.unlock() }
        guard watermark != self.watermark else { return }
        self.watermark = watermark
        current = watermark.map { WatermarkOverlay(watermark: $0) }
    }

    /// What to draw this frame, or nil while the watermark is off.
    func overlay() -> WatermarkOverlay? {
        lock.lock()
        defer { lock.unlock() }
        return current
    }
}
