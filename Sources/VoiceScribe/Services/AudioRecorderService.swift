import Foundation
import AVFoundation

/// Records microphone audio to a temp .wav file optimised for Whisper.
/// Provides real-time audio level and silence-based auto-stop.
class AudioRecorderService: NSObject {

    // Callbacks
    var onAudioLevel: ((Float) -> Void)?
    var onFinished: ((URL) -> Void)?
    var onError: ((Error) -> Void)?

    private var recorder: AVAudioRecorder?
    private var levelTimer: Timer?
    private var silenceTimer: Timer?
    private var outputURL: URL?

    private let silenceThreshold: Float = -40.0   // dB — below this = silence
    /// Seconds of silence before auto-stop. Set by the coordinator from
    /// AppState before each recording starts.
    var silenceDuration: TimeInterval = 3.0

    /// Number of 0.1s level samples that exceeded the silence threshold during
    /// the current recording. Used to detect "the user didn't actually say
    /// anything" and skip the Whisper call to avoid its silence hallucinations
    /// ("Thank you", "You", etc.).
    private(set) var voicedSampleCount: Int = 0

    // MARK: - Start

    func startRecording() throws {
        let tempDir = FileManager.default.temporaryDirectory
        let url = tempDir.appendingPathComponent("voicescribe_\(UUID().uuidString).wav")
        outputURL = url
        voicedSampleCount = 0

        // 16kHz mono PCM — optimal format for Whisper
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatLinearPCM),
            AVSampleRateKey: 16000,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false
        ]

        recorder = try AVAudioRecorder(url: url, settings: settings)
        recorder?.delegate = self
        recorder?.isMeteringEnabled = true
        recorder?.record()

        startLevelTimer()
    }

    // MARK: - Stop

    func stopRecording() {
        stopTimers()
        recorder?.stop()
        // Delegate fires audioRecorderDidFinishRecording
    }

    func cancelRecording() {
        stopTimers()
        recorder?.stop()
        recorder?.deleteRecording()
        recorder = nil
        outputURL = nil
    }

    // MARK: - Level Monitoring & Silence Detection

    private func startLevelTimer() {
        levelTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            self?.updateLevel()
        }
    }

    private func updateLevel() {
        guard let recorder else { return }
        recorder.updateMeters()

        let power = recorder.averagePower(forChannel: 0)
        // Normalise -60dB..0dB → 0..1
        let normalised = max(0, min(1, (power + 60) / 60))
        onAudioLevel?(normalised)

        // Silence detection
        if power < silenceThreshold {
            if silenceTimer == nil {
                silenceTimer = Timer.scheduledTimer(withTimeInterval: silenceDuration, repeats: false) { [weak self] _ in
                    self?.stopRecording()
                }
            }
        } else {
            voicedSampleCount += 1
            silenceTimer?.invalidate()
            silenceTimer = nil
        }
    }

    private func stopTimers() {
        levelTimer?.invalidate()
        levelTimer = nil
        silenceTimer?.invalidate()
        silenceTimer = nil
    }
}

// MARK: - AVAudioRecorderDelegate

extension AudioRecorderService: AVAudioRecorderDelegate {
    func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        if flag, let url = outputURL {
            onFinished?(url)
        } else {
            onError?(AudioRecorderError.recordingFailed)
        }
        self.recorder = nil
    }

    func audioRecorderEncodeErrorDidOccur(_ recorder: AVAudioRecorder, error: Error?) {
        stopTimers()
        onError?(error ?? AudioRecorderError.recordingFailed)
    }
}

// MARK: - Errors

enum AudioRecorderError: LocalizedError {
    case recordingFailed

    var errorDescription: String? {
        "Audio recording failed. Check microphone permissions."
    }
}
