import Foundation

/// Turns raw microphone loudness into the 0…1 level that drives the listening animation.
/// Pure math, so the mapping and its smoothing are unit-tested without any audio hardware.
public enum AudioLevel {

    /// Loudness at or below this reads as silence: room tone and the hiss of an open mic.
    public static let silenceDB: Double = -50
    /// Loudness at or above this fills the meter: a clear speaking voice close to the mic.
    public static let fullDB: Double = -20

    /// Maps the RMS of a buffer of samples (0…1 of full scale) onto 0…1, in decibels so that a
    /// quiet voice still moves the meter visibly. Digital silence and invalid input map to 0.
    public static func normalized(rms: Float) -> Double {
        guard rms.isFinite, rms > 0 else { return 0 }
        let decibels = 20 * log10(Double(rms))
        return min(1, max(0, (decibels - silenceDB) / (fullDB - silenceDB)))
    }

    /// One animation step from `previous` toward `target`: quick to rise so the meter jumps with a
    /// syllable, slower to fall so it settles instead of flickering between words.
    public static func smoothed(previous: Double, target: Double) -> Double {
        let rate = target > previous ? 0.65 : 0.22
        let next = previous + (target - previous) * rate
        return abs(target - next) < 0.005 ? target : next
    }

    /// Height of an animated bar: `resting` in silence, the full `animated` height at full level.
    public static func barScale(animated: Double, level: Double, resting: Double = 0.16) -> Double {
        let clamped = min(1, max(0, level))
        return resting + (animated - resting) * clamped
    }
}
