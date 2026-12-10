import Foundation

/// Turns raw microphone loudness into the 0…1 level that drives the listening animation.
/// Pure math, so the mapping and its smoothing are unit-tested without any audio hardware.
public enum AudioLevel {

    /// Loudness at or below this reads as silence: room tone and the hiss of an open mic.
    public static let silenceDB: Double = -58
    /// Loudness at or above this fills the meter. Set a little below an ordinary speaking voice at
    /// a laptop mic, so normal dictation reaches the top of the animation with room to spare.
    public static let fullDB: Double = -40

    /// Maps the RMS of a buffer of samples (0…1 of full scale) onto 0…1, in decibels so that a
    /// quiet voice still moves the meter visibly. Digital silence and invalid input map to 0.
    public static func normalized(rms: Float) -> Double {
        guard rms.isFinite, rms > 0 else { return 0 }
        let decibels = 20 * log10(Double(rms))
        return min(1, max(0, (decibels - silenceDB) / (fullDB - silenceDB)))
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
        public static let release: Double = 0.26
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
