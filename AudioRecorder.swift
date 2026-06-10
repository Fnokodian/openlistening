import Foundation
import AVFoundation
import Combine

enum RecorderState {
    case idle, recording, stopped
}

@MainActor
class AudioRecorder: NSObject, ObservableObject {
    @Published var state: RecorderState = .idle
    @Published var currentTime: TimeInterval = 0
    @Published var audioLevel: Float = 0  // 0..1 for waveform

    private var recorder: AVAudioRecorder?
    private var timer: Timer?
    private var levelTimer: Timer?
    private(set) var recordingURL: URL?
    private(set) var recordingDuration: TimeInterval = 0

    // Returns temp file URL for the recording
    func start() async throws {
        let session = AVAudioSession.sharedInstance()
        try await session.setCategory(.record, mode: .default)
        try await session.setActive(true)

        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("m4a")

        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 16000,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
        ]

        recorder = try AVAudioRecorder(url: url, settings: settings)
        recorder?.delegate = self
        recorder?.isMeteringEnabled = true
        recorder?.record()

        recordingURL = url
        currentTime = 0
        state = .recording

        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.currentTime += 1
            }
        }
        levelTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.recorder?.updateMeters()
                let power = self?.recorder?.averagePower(forChannel: 0) ?? -60
                // Convert dB (-60..0) to 0..1
                let normalized = max(0, (power + 60) / 60)
                self?.audioLevel = normalized
            }
        }
    }

    func stop() {
        recorder?.stop()
        timer?.invalidate()
        levelTimer?.invalidate()
        timer = nil
        levelTimer = nil
        recordingDuration = currentTime
        state = .stopped

        Task {
            try? await AVAudioSession.sharedInstance().setActive(false)
        }
    }

    func reset() {
        recorder = nil
        recordingURL = nil
        currentTime = 0
        recordingDuration = 0
        audioLevel = 0
        state = .idle
    }
}

extension AudioRecorder: AVAudioRecorderDelegate {
    nonisolated func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        Task { @MainActor in
            self.state = .stopped
        }
    }
}
