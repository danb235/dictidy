import SwiftUI
import DictidyKit

/// Dictidy menu-bar glyph — the **Equalizer** waveform family.
///
/// A monochrome, template-style mark: it draws in the foreground color, so it adapts
/// automatically to light and dark menu bars. Every state is a variation of the same
/// five-bar waveform, so the icon always reads as "the same app, doing something".
///
/// All motion is driven by a `frame` counter. Reuse the frame counters the app
/// already publishes: `AppState.recordingFrame` while listening and `AppState.spinnerFrame`
/// while working. No macOS-14-only `symbolEffect` is required, so it runs on the macOS 13 target.
///
/// Usage (in the `MenuBarExtra` label — see `MenuBarExtra+Icon.swift`):
///     WaveformIcon(mode: .recording, frame: state.recordingFrame, level: state.recordingLevel)
///         .frame(width: 18, height: 18)
struct WaveformIcon: View {

    enum Mode { case idle, recording, processing, cancelled, error, setup }

    var mode: Mode
    /// Steps once per animation tick. Ignored by `.idle`, `.cancelled`, and `.error`; drives the pulse
    /// for `.setup` and the motion for `.recording` / `.processing`.
    var frame: Double = 0
    /// Microphone level, 0…1, used only by `.recording`. At 1 the bars play the full equalizer
    /// animation; at 0 they lie nearly flat, which is what a mic that hears nothing looks like.
    var level: Double = 1

    /// The resting waveform silhouette — symmetric half-heights (0…1 of the drawable height).
    private static let profile: [CGFloat] = [0.42, 0.68, 1.0, 0.68, 0.42]

    // Geometry as fractions of the icon side.
    private let barWidthRatio: CGFloat = 0.13
    private let spacingRatio:  CGFloat = 0.075
    private let maxHeightRatio: CGFloat = 0.82

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            content(side: side, barW: side * barWidthRatio)
                .frame(width: geo.size.width, height: geo.size.height)
        }
        .foregroundStyle(.primary)   // template: inherits the menu-bar's label color
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func content(side: CGFloat, barW: CGFloat) -> some View {
        switch mode {
        case .idle, .recording, .processing:
            // Each bar is drawn as a path at its exact fractional size. Laying bars out as framed
            // views snaps them to whole pixels, which makes a slowly changing height tick and wobble.
            ZStack {
                ForEach(0..<5, id: \.self) { i in
                    Bar(index: i, width: barW, spacing: side * spacingRatio, height: barHeight(i, side: side))
                        .opacity(barOpacity(i))
                }
            }
            .frame(width: side, height: side)
        case .cancelled:
            // A compact X acknowledges Escape without opening a window or playing an error sound.
            ZStack {
                Capsule()
                    .frame(width: barW, height: side * 0.64)
                    .rotationEffect(.degrees(45))
                Capsule()
                    .frame(width: barW, height: side * 0.64)
                    .rotationEffect(.degrees(-45))
            }
        case .error:
            // Silence — every bar collapses to a flat, round-capped dot on the mid-line.
            HStack(spacing: side * spacingRatio) {
                ForEach(0..<5, id: \.self) { _ in
                    Capsule().frame(width: barW, height: barW)
                }
            }
        case .setup:
            // The center bar becomes an exclamation mark.
            VStack(spacing: side * 0.10) {
                Capsule().frame(width: barW, height: side * 0.44)
                Circle().frame(width: barW * 1.2, height: barW * 1.2)
            }
            .opacity(setupPulse)
        }
    }

    // MARK: - Per-bar animation

    private func barHeight(_ i: Int, side: CGFloat) -> CGFloat {
        let maxH = side * maxHeightRatio
        let base = WaveformIcon.profile[i]
        switch mode {
        case .recording:
            // Gentle, staggered equalizer (a calm 0.35…1.0 scale, offset per bar), scaled by how
            // loud the voice is. The bar never gets shorter than a round dot.
            // The wave eases through its peaks rather than bouncing off them.
            let animated = 0.35 + 0.65 * AudioLevel.wave(frame / 16 + Double(i) * 0.13)
            let scale = CGFloat(AudioLevel.barScale(animated: animated, level: level))
            return max(side * barWidthRatio, maxH * base * scale)
        default:
            return maxH * base       // idle & processing keep the resting silhouette
        }
    }

    private func barOpacity(_ i: Int) -> Double {
        switch mode {
        case .processing:
            // Soft left-to-right shimmer — opacity travels across the bars.
            return 0.28 + 0.72 * Double(tri(period: 22, offset: Double(i) * 0.12))
        default:
            return 1
        }
    }

    /// Slow attention pulse for the setup state (needs a running `frame` to move; otherwise static).
    private var setupPulse: Double { 0.5 + 0.5 * Double(tri(period: 26)) }

    /// Triangle wave 0 → 1 → 0 derived from the integer frame counter.
    private func tri(period: Double, offset: Double = 0) -> CGFloat {
        let raw = (frame / period + offset).truncatingRemainder(dividingBy: 1)
        let p = raw < 0 ? raw + 1 : raw
        return CGFloat(1 - abs(2 * p - 1))
    }
}

/// One of the five waveform bars: a capsule centered vertically, at its sub-pixel position and height.
private struct Bar: Shape {
    var index: Int
    var width: CGFloat
    var spacing: CGFloat
    var height: CGFloat

    func path(in rect: CGRect) -> Path {
        let total = width * 5 + spacing * 4
        let x = rect.midX - total / 2 + CGFloat(index) * (width + spacing)
        let bar = CGRect(x: x, y: rect.midY - height / 2, width: width, height: height)
        return Path(roundedRect: bar, cornerRadius: width / 2)
    }
}

#if DEBUG
struct WaveformIcon_Previews: PreviewProvider {
    static var previews: some View {
        HStack(spacing: 22) {
            ForEach([WaveformIcon.Mode.idle, .recording, .processing, .cancelled, .error, .setup], id: \.self) { m in
                WaveformIcon(mode: m, frame: 6).frame(width: 32, height: 32)
            }
        }
        .padding(28)
        .background(Color.black)
        .previewLayout(.sizeThatFits)
    }
}
extension WaveformIcon.Mode: Hashable {}
#endif
