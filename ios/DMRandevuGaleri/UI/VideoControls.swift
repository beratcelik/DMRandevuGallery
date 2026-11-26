import SwiftUI

/// The scrubber under the video: where you are, how much is left, and a bar to move about with.
///
/// Kept out of ``VideoPageView`` because that file already carries the whole screen, and
/// this needs to know nothing about players or downloads.
struct VideoScrubber: View {

    /// The band the bar takes up above the action row. Everything that sits over the bottom of the
    /// video (the filter rail, the undo chip) sits above this band all the time, so the bar coming
    /// and going moves nothing. Thin on purpose: the system slider, thumb and all, stood well over
    /// 30 pt and pushed the rail up every time the screen was touched.
    static let bandHeight: CGFloat = 24

    let positionMS: Int64
    let durationMS: Int64
    let onScrub: (Int64) -> Void
    let onScrubFinished: () -> Void

    @State private var dragging = false

    var body: some View {
        // Until the player reports a duration there is nothing meaningful to scrub along.
        if durationMS > 0 {
            HStack(spacing: 10) {
                Text(clock(positionMS))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.white)
                    .accessibilityIdentifier("elapsed")

                GeometryReader { proxy in
                    let width = max(proxy.size.width, 1)
                    let fraction = min(max(Double(positionMS) / Double(durationMS), 0), 1)
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.3)).frame(height: Self.track)
                        Capsule().fill(.white.opacity(0.85))
                            .frame(width: CGFloat(fraction) * width, height: Self.track)
                        Circle().fill(.white)
                            .frame(width: dragging ? Self.thumb * 1.4 : Self.thumb,
                                   height: dragging ? Self.thumb * 1.4 : Self.thumb)
                            .offset(x: CGFloat(fraction) * width - (dragging ? Self.thumb * 0.7 : Self.thumb / 2))
                    }
                    .frame(maxHeight: .infinity)
                    // The whole band takes the finger, not only the 3 pt line.
                    .contentShape(.rect)
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                dragging = true
                                let x = min(max(value.location.x / width, 0), 1)
                                onScrub(Int64(x * Double(durationMS)))
                            }
                            .onEnded { _ in
                                dragging = false
                                onScrubFinished()
                            }
                    )
                }
                .accessibilityElement()
                .accessibilityLabel(Strings.playbackPosition)
                .accessibilityValue(clock(positionMS))
                .accessibilityIdentifier("scrubberTrack")

                // Counting down rather than up: how much is left is the thing worth knowing.
                Text("-" + clock(durationMS - positionMS))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.white)
            }
            .frame(height: Self.bandHeight)
            .padding(.horizontal, 16)
            // A container, not a leaf: naming the row without this collapses the times and the
            // track into one element and hides them.
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("scrubber")
        }
    }

    private static let track: CGFloat = 3
    private static let thumb: CGFloat = 10

    private func clock(_ ms: Int64) -> String {
        let seconds = (max(ms, 0) + 500) / 1000
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

/// The badge shown while the screen is held down and the video is running fast.
struct SpeedBadge: View {

    let speed: Int

    var body: some View {
        Text(Strings.playbackSpeed(speed))
            .font(.callout.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .background(.black.opacity(0.55), in: .capsule)
    }
}
