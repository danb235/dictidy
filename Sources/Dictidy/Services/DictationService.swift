import Accelerate
import AVFoundation

/// Captures microphone audio and converts it to the 16 kHz mono Float32 stream whisper.cpp needs.
/// Tap-to-toggle: `start()` records, `stopAndCollect()` returns the accumulated samples. The audio
/// tap runs on a realtime thread, so captured samples are guarded by a lock and no main-actor state
/// is touched from the tap. Audio lives only in memory. It is never written to disk.
///
/// Each recording builds a fresh `AVAudioEngine` and reads the input hardware format immediately
/// before installing the tap. A long-lived engine caches the format of the device it first saw, so
/// after the input changes (AirPods switching between 24 kHz call mode and 48 kHz, a USB mic being
/// plugged in) `installTap` raises an Objective-C "Format mismatch" exception. AppKit swallows that
/// exception, which left every later dictation silently doing nothing until the app was relaunched.
final class DictationService {
    static let shared = DictationService()
    private init() {}

    enum CaptureError: LocalizedError {
        case noInputDevice
        case converterUnavailable
        var errorDescription: String? {
            switch self {
            case .noInputDevice:
                return "No microphone is available. Connect or select an input device in System Settings → Sound, then try again."
            case .converterUnavailable:
                return "Couldn't set up audio capture."
            }
        }
    }

    private var engine: AVAudioEngine?
    private var configurationObserver: NSObjectProtocol?
    private let targetFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                             sampleRate: 16_000, channels: 1, interleaved: false)!
    /// Read on the realtime tap thread and replaced on the main thread, so it is guarded by `lock`.
    private var converter: AVAudioConverter?
    private var samples: [Float] = []
    private let lock = NSLock()
    private(set) var isRunning = false

    /// Called once per recording, on the main queue, when the microphone is really live: the first
    /// buffer that carries actual sound. Opening an AirPods mic switches the headset into call mode,
    /// and until that Bluetooth link is up the engine delivers buffers of pure digital silence, so the
    /// first buffer alone is too early (a tone played then is lost). `liveFallbackDelay` after capture
    /// starts, it fires anyway, so a very quiet room or heavy noise suppression can't suppress it.
    var onCaptureStarted: (() -> Void)?
    /// Whether `onCaptureStarted` has fired for the current recording. Guarded by `lock`.
    private var captureStartSignalled = false
    /// Identifies the current recording, so a fallback scheduled for an earlier one is ignored.
    private var recordingID = UUID()
    private static let liveFallbackDelay: TimeInterval = 1.2
    /// Loudest buffer (RMS, 0…1 of full scale) since the level was last read, or nil when no buffer
    /// has arrived since then. Guarded by `lock`.
    private var loudestRMS: Float?
    /// RMS of the most recent buffer, and when it arrived. Guarded by `lock`.
    private var latestRMS: Float = 0
    private var latestBufferTime: TimeInterval = 0
    /// Small tap buffers (about 20 ms at 48 kHz) so the level meter follows speech closely.
    private static let tapBufferSize: AVAudioFrameCount = 1_024

    /// The loudest the microphone has been since the previous call, as buffer RMS, so a meter never
    /// misses a peak between polls. A meter polling faster than buffers arrive gets the most recent
    /// buffer again rather than a false zero. Zero while the mic delivers silence or has stopped
    /// delivering at all, which is exactly what a dead or muted input looks like.
    func takeLevel() -> Float {
        lock.lock(); defer { lock.unlock() }
        if let level = loudestRMS {
            loudestRMS = nil
            return level
        }
        return ProcessInfo.processInfo.systemUptime - latestBufferTime < 0.25 ? latestRMS : 0
    }

    func start() throws {
        teardownEngine()
        let id = UUID()
        lock.lock()
        samples.removeAll(keepingCapacity: true)
        captureStartSignalled = false
        loudestRMS = nil
        latestRMS = 0
        recordingID = id
        lock.unlock()
        try startEngine()
        isRunning = true
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.liveFallbackDelay) { [weak self] in
            self?.signalCaptureStarted(ifRecording: id)
        }
    }

    /// Stops recording and returns the captured 16 kHz mono samples.
    func stopAndCollect() -> [Float] {
        guard isRunning else { return [] }
        teardownEngine()
        isRunning = false
        lock.lock(); let out = samples; samples.removeAll(); lock.unlock()
        return out
    }

    /// Stops and discards (e.g. when the app quits or a recording is abandoned).
    func cancel() {
        teardownEngine()
        isRunning = false
        lock.lock(); samples.removeAll(); lock.unlock()
    }

    // MARK: - Engine lifecycle

    /// Builds a new engine bound to the current default input and starts capturing from it.
    private func startEngine() throws {
        let engine = AVAudioEngine()
        let input = engine.inputNode
        // The hardware format as it is right now. A zero rate or channel count means there is no
        // usable input device, and installing a tap with it would raise an uncatchable exception.
        let inputFormat = input.inputFormat(forBus: 0)
        guard inputFormat.sampleRate > 0, inputFormat.channelCount > 0 else {
            throw CaptureError.noInputDevice
        }
        guard let converter = AVAudioConverter(from: inputFormat, to: targetFormat) else {
            throw CaptureError.converterUnavailable
        }
        lock.lock(); self.converter = converter; lock.unlock()

        input.installTap(onBus: 0, bufferSize: Self.tapBufferSize, format: inputFormat) { [weak self] buffer, _ in
            self?.append(buffer)
        }
        engine.prepare()
        do {
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            lock.lock(); self.converter = nil; lock.unlock()
            throw error
        }
        self.engine = engine

        // The engine stops itself when the input device or its format changes mid-recording.
        // Rebuild on the new device so the dictation continues, keeping the samples captured so far.
        configurationObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            self?.handleConfigurationChange()
        }
    }

    private func handleConfigurationChange() {
        guard isRunning else { return }
        teardownEngine()
        do {
            try startEngine()
        } catch {
            // No usable input remains. Keep what was captured; stopAndCollect() still returns it.
            teardownEngine()
        }
    }

    private func teardownEngine() {
        if let configurationObserver {
            NotificationCenter.default.removeObserver(configurationObserver)
        }
        configurationObserver = nil
        if let engine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
        engine = nil
        lock.lock(); converter = nil; loudestRMS = nil; latestRMS = 0; lock.unlock()
    }

    // MARK: - Audio thread

    private func append(_ buffer: AVAudioPCMBuffer) {
        lock.lock(); let converter = self.converter; lock.unlock()
        guard let converter, buffer.format.sampleRate > 0 else { return }
        let ratio = targetFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 1_024
        guard let out = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: capacity) else { return }

        var consumed = false
        var error: NSError?
        let status = converter.convert(to: out, error: &error) { _, inputStatus in
            if consumed { inputStatus.pointee = .noDataNow; return nil }
            consumed = true
            inputStatus.pointee = .haveData
            return buffer
        }
        guard status != .error, let channel = out.floatChannelData else { return }

        let count = Int(out.frameLength)
        guard count > 0 else { return }
        // Any non-zero sample means real sound is arriving, not the silence padding of a
        // Bluetooth link that is still connecting.
        var peak: Float = 0
        vDSP_maxmgv(channel[0], 1, &peak, vDSP_Length(count))
        var rms: Float = 0
        vDSP_rmsqv(channel[0], 1, &rms, vDSP_Length(count))

        lock.lock()
        samples.append(contentsOf: UnsafeBufferPointer(start: channel[0], count: count))
        loudestRMS = max(loudestRMS ?? 0, rms)
        latestRMS = rms
        latestBufferTime = ProcessInfo.processInfo.systemUptime
        let id = recordingID
        let shouldSignal = peak > 0 && !captureStartSignalled
        lock.unlock()

        if shouldSignal {
            DispatchQueue.main.async { [weak self] in self?.signalCaptureStarted(ifRecording: id) }
        }
    }

    /// Fires `onCaptureStarted` at most once per recording, from the first live buffer or the fallback.
    private func signalCaptureStarted(ifRecording id: UUID) {
        lock.lock()
        let fire = isRunning && recordingID == id && !captureStartSignalled
        if fire { captureStartSignalled = true }
        lock.unlock()
        if fire { onCaptureStarted?() }
    }
}
