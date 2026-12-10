import Foundation

/// Turns raw microphone loudness into the 0…1 level that drives the listening animation.
/// Pure math, so the mapping and its smoothing are unit-tested without any audio hardware.
public enum AudioLevel {

    /// Loudness of a buffer in decibels relative to full scale, from its RMS (0…1). Digital silence
    /// and invalid input are reported as `quietestDB`.
    public static func decibels(rms: Float) -> Double {
        guard rms.isFinite, rms > 0 else { return quietestDB }
        return max(quietestDB, 20 * log10(Double(rms)))
    }

    /// Stands in for "nothing at all": a muted input, or a Bluetooth link that is still connecting.
    public static let quietestDB: Double = -100

    /// Fits the meter to the microphone and the voice in front of it.
    ///
    /// Microphones differ by tens of decibels (a laptop mic across a desk, AirPods, a USB mic with the
    /// gain up), so no fixed scale suits them all: one that is right for a quiet setup pins a loud one
    /// at full, and the animation stops reacting. Instead this learns two marks as the recording runs.
    /// The noise floor is the quietest the room gets. The peak is how loud this voice gets. The level
    /// is where the current loudness falls between them, so pauses drop the bars and stressed
    /// syllables take them to the top, whatever the mic.
    public struct AutoRange: Equatable {
        /// Starting guesses, replaced within the first second or two of sound.
        public private(set) var floorDB: Double = -55
        public private(set) var peakDB: Double = -32

        /// The floor is never trusted below or above these, so one odd buffer cannot wreck the scale.
        static let floorRange: ClosedRange<Double> = -75 ... -35
        /// Loudness must clear the floor by this much before the bars move, so steady room noise
        /// and mic hiss stay flat.
        static let noiseMargin: Double = 5
        /// The peak always sits at least this far above the floor. Without it, a silent room would
        /// shrink the scale until its own hiss filled the meter.
        static let minimumSpan: Double = 18
        /// Decibels per second: how fast the floor creeps up to a noisier room, and how fast the peak
        /// relaxes when the speaker gets quieter or moves away.
        static let floorRise: Double = 1
        static let peakFall: Double = 3

        public init() {}

        /// Feeds one loudness reading taken `dt` seconds after the previous one. Returns 0…1.
        public mutating func level(decibels: Double, dt: Double) -> Double {
            let elapsed = min(0.25, max(0, dt))
            // Pure digital silence carries no information about the room, so it teaches nothing.
            guard decibels > AudioLevel.quietestDB else { return 0 }

            if decibels < floorDB {
                floorDB += (decibels - floorDB) * (1 - exp(-elapsed / 0.3))
            } else {
                floorDB += Self.floorRise * elapsed
            }
            floorDB = min(Self.floorRange.upperBound, max(Self.floorRange.lowerBound, floorDB))

            if decibels > peakDB {
                peakDB += (decibels - peakDB) * (1 - exp(-elapsed / 0.08))
            } else {
                peakDB -= Self.peakFall * elapsed
            }
            peakDB = max(peakDB, floorDB + Self.minimumSpan)

            let bottom = floorDB + Self.noiseMargin
            return min(1, max(0, (decibels - bottom) / (peakDB - bottom)))
        }
    }

    /// Eases the meter toward what the microphone hears, so the bars glide instead of twitching.
    ///
    /// Two stages, both measured in real elapsed time so an uneven frame rate cannot make the motion
    /// uneven. An envelope follower rises quickly and falls slowly, which holds the level up across
    /// the gaps between syllables. A second low-pass then rounds off the corners, so the bars never
    /// change direction abruptly.
    public struct Smoother: Equatable {
        /// Seconds for the envelope to cover most of a rise, and of a fall.
        public static let attack: Double = 0.045
        public static let release: Double = 0.15
        /// Seconds of extra easing applied on top of the envelope.
        public static let glide: Double = 0.06

        private var envelope: Double = 0
        public private(set) var value: Double = 0

        public init() {}

        /// Advances by `dt` seconds toward `target` (0…1) and returns the new level.
        @discardableResult
        public mutating func step(toward target: Double, dt: Double) -> Double {
            let goal = min(1, max(0, target))
            let elapsed = min(0.25, max(0, dt))
            let envelopeTime = goal > envelope ? Self.attack : Self.release
            envelope += (goal - envelope) * (1 - exp(-elapsed / envelopeTime))
            value += (envelope - value) * (1 - exp(-elapsed / Self.glide))
            if goal == 0, value < 0.002 { envelope = 0; value = 0 }
            return value
        }
    }

    /// A smooth 0 → 1 → 0 wave over one unit of `phase`. Same span and timing as a triangle wave,
    /// but it eases through its peaks instead of bouncing off them.
    public static func wave(_ phase: Double) -> Double {
        0.5 - 0.5 * cos(2 * .pi * phase)
    }

    /// Height of an animated bar: `resting` in silence, the full `animated` height at full level.
    public static func barScale(animated: Double, level: Double, resting: Double = 0.16) -> Double {
        let clamped = min(1, max(0, level))
        return resting + (animated - resting) * clamped
    }
}
