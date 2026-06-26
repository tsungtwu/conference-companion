import Foundation
import AVFoundation
import Observation

/// Records mic audio to an .m4a file and exposes a live level + rolling waveform.
@MainActor
@Observable
final class AudioRecorder: NSObject {
    private(set) var isRecording = false
    private(set) var isPaused = false
    private(set) var elapsed: TimeInterval = 0
    /// Normalized current input level 0...1 (for the big meter).
    private(set) var level: Float = 0
    /// Rolling buffer of recent normalized levels (for the scrolling waveform).
    private(set) var waveform: [Float] = Array(repeating: 0, count: AudioRecorder.waveformCount)
    private(set) var currentFileURL: URL?
    /// True when input has been near-silent for several seconds (likely wrong mic / muted).
    private(set) var lowSignal = false

    static let waveformCount = 90

    private var recorder: AVAudioRecorder?
    private var meterTimer: Timer?
    private var accumulated: TimeInterval = 0      // elapsed before the current resume
    private var segmentStart: Date?
    private var silentAccum: TimeInterval = 0
    private var sleepToken: NSObjectProtocol?
    private var previousDefaultInput: AudioDeviceID?

    // MARK: Permission

    func requestMicAccess() async -> Bool {
        await withCheckedContinuation { cont in
            AVCaptureDevice.requestAccess(for: .audio) { granted in
                cont.resume(returning: granted)
            }
        }
    }

    // MARK: Lifecycle

    func start(fileURL: URL, inputUID: String? = nil) throws {
        applyInputDevice(inputUID)
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44_100,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
        ]
        let rec: AVAudioRecorder
        do {
            rec = try AVAudioRecorder(url: fileURL, settings: settings)
        } catch {
            restoreInputDevice()
            throw error
        }
        rec.isMeteringEnabled = true
        rec.delegate = self
        guard rec.record() else { restoreInputDevice(); throw RecorderError.couldNotStart }

        recorder = rec
        currentFileURL = fileURL
        isRecording = true
        isPaused = false
        accumulated = 0
        segmentStart = Date()
        silentAccum = 0
        lowSignal = false
        waveform = Array(repeating: 0, count: Self.waveformCount)
        // Keep the Mac awake so a long talk isn't cut off by idle sleep.
        sleepToken = ProcessInfo.processInfo.beginActivity(
            options: [.idleSystemSleepDisabled, .idleDisplaySleepDisabled],
            reason: "錄製會議音訊")
        startMeterTimer()
    }

    private func applyInputDevice(_ uid: String?) {
        previousDefaultInput = nil
        guard let uid, !uid.isEmpty, let target = AudioInput.deviceID(forUID: uid) else { return }
        let current = AudioInput.defaultInputDevice()
        if current != target {
            previousDefaultInput = current
            AudioInput.setDefaultInputDevice(target)
        }
    }

    private func restoreInputDevice() {
        if let prev = previousDefaultInput {
            AudioInput.setDefaultInputDevice(prev)
            previousDefaultInput = nil
        }
    }

    func pause() {
        guard isRecording, !isPaused else { return }
        recorder?.pause()
        if let segmentStart { accumulated += Date().timeIntervalSince(segmentStart) }
        segmentStart = nil
        isPaused = true
        meterTimer?.invalidate()
        level = 0
        lowSignal = false
    }

    func resume() {
        guard isRecording, isPaused else { return }
        recorder?.record()
        segmentStart = Date()
        isPaused = false
        silentAccum = 0
        lowSignal = false
        startMeterTimer()
    }

    /// Stops recording and returns the final duration.
    @discardableResult
    func stop() -> TimeInterval {
        meterTimer?.invalidate()
        meterTimer = nil
        if let segmentStart { accumulated += Date().timeIntervalSince(segmentStart) }
        segmentStart = nil
        recorder?.stop()
        recorder = nil
        if let token = sleepToken { ProcessInfo.processInfo.endActivity(token); sleepToken = nil }
        restoreInputDevice()
        let final = accumulated
        elapsed = final
        isRecording = false
        isPaused = false
        level = 0
        lowSignal = false
        return final
    }

    // MARK: Metering

    private func startMeterTimer() {
        meterTimer?.invalidate()
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        RunLoop.main.add(timer, forMode: .common)
        meterTimer = timer
    }

    private func tick() {
        guard let recorder, isRecording, !isPaused else { return }
        recorder.updateMeters()
        let db = recorder.averagePower(forChannel: 0)        // -160 ... 0 dBFS
        let normalized = Self.normalize(db)
        level = normalized
        if normalized < 0.02 { silentAccum += 0.05 } else { silentAccum = 0 }
        lowSignal = silentAccum > 6
        waveform.removeFirst()
        waveform.append(normalized)
        if let segmentStart {
            elapsed = accumulated + Date().timeIntervalSince(segmentStart)
        }
    }

    /// Map dBFS to a perceptually reasonable 0...1.
    private static func normalize(_ db: Float) -> Float {
        let floor: Float = -55
        guard db > floor else { return 0 }
        let v = (db - floor) / (0 - floor)        // 0...1
        return min(1, max(0, powf(v, 1.5)))
    }

    enum RecorderError: LocalizedError {
        case couldNotStart
        var errorDescription: String? { String(localized: "無法開始錄音，請確認麥克風權限與裝置。") }
    }
}

extension AudioRecorder: AVAudioRecorderDelegate {}
