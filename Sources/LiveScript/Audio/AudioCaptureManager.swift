import Foundation
import AVFoundation
import ScreenCaptureKit
import CoreMedia

/// Target application for audio stream filtering
public struct TargetAudioApp: Identifiable, Hashable, Sendable {
    public let id: String
    public let applicationName: String
    public let processID: pid_t
    public let bundleIdentifier: String

    public init(processID: pid_t, applicationName: String, bundleIdentifier: String) {
        self.id = bundleIdentifier
        self.processID = processID
        self.applicationName = applicationName
        self.bundleIdentifier = bundleIdentifier
    }
}

/// Supported audio input modes
public enum AudioInputSource: String, CaseIterable, Identifiable, Sendable {
    case adaptive = "Adaptive (Auto-Detect)"
    case microphone = "Microphone (Your Voice)"
    case systemAudio = "System Audio (Meetings / Apps)"
    case combined = "Both (Mic + System Audio)"

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .adaptive: return "waveform"
        case .microphone: return "mic.fill"
        case .systemAudio: return "speaker.wave.2.fill"
        case .combined: return "waveform.badge.plus"
        }
    }
}

import Observation

/// Unified audio capture manager combining AVAudioEngine (Microphone) and ScreenCaptureKit (System Audio)
/// with intelligent, automatic audio adaptation.
@Observable
public final class AudioCaptureManager: NSObject, @unchecked Sendable {
    // MARK: - Engines
    @ObservationIgnored private var audioEngine: AVAudioEngine?
    @ObservationIgnored private var scStream: SCStream?
    @ObservationIgnored private let scOutputQueue = DispatchQueue(label: "com.antigravity.scOutputQueue", qos: .userInitiated)

    // MARK: - Observable State
    public private(set) var activeSource: AudioInputSource = .adaptive
    public private(set) var activeTargetAppName: String? = nil
    public private(set) var isCapturing = false
    public private(set) var inputDeviceName: String = "Built-in Microphone"
    public private(set) var sampleRateString: String = "48.0 kHz"
    public private(set) var channelCount: Int = 1
    public private(set) var audioLevel: Float = 0.0
    public private(set) var audioDbLevel: Float = -60.0

    @ObservationIgnored private var lastMicSpeechTimestamp: Double = 0
    @ObservationIgnored private var lastSystemAudioTimestamp: Double = 0
    @ObservationIgnored private var lastLevelEmittedTime: Double = 0

    public var currentInputDescription: String {
        switch activeSource {
        case .adaptive:
            let now = CACurrentMediaTime()
            if now - lastMicSpeechTimestamp < 0.9 {
                return "\(inputDeviceName) (Voice)"
            } else if now - lastSystemAudioTimestamp < 1.0 {
                return "System Audio (Active)"
            } else {
                return "Adaptive Audio (Auto)"
            }
        case .microphone:
            return "\(inputDeviceName) • \(sampleRateString)"
        case .systemAudio:
            return activeTargetAppName.map { "App: \($0) • \(sampleRateString)" } ?? "System Audio • \(sampleRateString)"
        case .combined:
            return activeTargetAppName.map { "\(inputDeviceName) + \($0)" } ?? "\(inputDeviceName) + System Audio"
        }
    }

    // MARK: - Callbacks
    public var onPCMBuffer: (@Sendable (AVAudioPCMBuffer) -> Void)?
    public var onSampleBuffer: (@Sendable (CMSampleBuffer) -> Void)?
    public var onAudioLevelUpdate: (@Sendable (Float) -> Void)?
    public var onError: (@Sendable (String) -> Void)?

    public override init() {
        super.init()
    }

    /// Fetches all running applications that can provide audio streams.
    public func getAvailableApplications() async throws -> [TargetAudioApp] {
        let content = try await SCShareableContent.current
        return content.applications
            .filter { app in
                let bundleId = app.bundleIdentifier
                return !bundleId.isEmpty &&
                       bundleId != (Bundle.main.bundleIdentifier ?? "") &&
                       !app.applicationName.isEmpty
            }
            .map {
                TargetAudioApp(
                    processID: $0.processID,
                    applicationName: $0.applicationName,
                    bundleIdentifier: $0.bundleIdentifier
                )
            }
            .sorted { $0.applicationName.localizedCaseInsensitiveCompare($1.applicationName) == .orderedAscending }
    }

    /// Starts capturing audio based on the chosen input source. Defaults to intelligent adaptive mode.
    public func startCapture(source: AudioInputSource = .adaptive, targetApp: TargetAudioApp? = nil) {
        stopCapture()
        self.activeSource = source
        self.activeTargetAppName = targetApp?.applicationName

        switch source {
        case .adaptive, .combined:
            startMicrophoneCapture()
            startSystemAudioCapture(targetApp: targetApp)
        case .microphone:
            startMicrophoneCapture()
        case .systemAudio:
            startSystemAudioCapture(targetApp: targetApp)
        }
    }

    // MARK: - Native Microphone Ingestion (AVAudioEngine)
    private func startMicrophoneCapture() {
        let engine = AVAudioEngine()
        let inputNode = engine.inputNode
        var format = inputNode.outputFormat(forBus: 0)
        if format.sampleRate == 0 || format.channelCount == 0 {
            format = inputNode.inputFormat(forBus: 0)
        }

        guard format.sampleRate > 0 && format.channelCount > 0 else {
            onError?("Invalid microphone hardware format")
            return
        }

        if let micDevice = AVCaptureDevice.default(for: .audio) {
            self.inputDeviceName = micDevice.localizedName
        } else {
            self.inputDeviceName = "MacBook Microphone"
        }
        self.sampleRateString = String(format: "%.1f kHz", format.sampleRate / 1000.0)
        self.channelCount = Int(format.channelCount)

        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            guard let self = self else { return }

            // 1. Calculate live RMS audio amplitude for visualizer
            let micLevel = self.calculateRMS(from: buffer)

            // In adaptive mode: if system audio was recently playing active sound and mic is just room silence,
            // don't send room background noise to recognizer, allowing system audio to be recognized cleanly!
            if self.activeSource == .adaptive {
                let now = CACurrentMediaTime()
                let isSystemAudioActive = (now - self.lastSystemAudioTimestamp < 0.8)
                let isMicSpeech = (micLevel > 0.035)

                if isMicSpeech {
                    self.lastMicSpeechTimestamp = now
                    self.onPCMBuffer?(buffer)
                } else if !isSystemAudioActive {
                    // System audio is quiet, so route mic buffer normally
                    self.onPCMBuffer?(buffer)
                }
            } else {
                self.onPCMBuffer?(buffer)
            }
        }

        do {
            engine.prepare()
            try engine.start()
            self.audioEngine = engine
            self.isCapturing = true
        } catch {
            onError?("Microphone engine error: \(error.localizedDescription)")
        }
    }

    // MARK: - ScreenCaptureKit System Audio Ingestion
    private func startSystemAudioCapture(targetApp: TargetAudioApp? = nil) {
        self.sampleRateString = "48.0 kHz"
        self.channelCount = 1
        Task {
            do {
                let content = try await SCShareableContent.current
                guard let display = content.displays.first else { return }

                let filter: SCContentFilter
                if let targetApp = targetApp,
                   let scApp = content.applications.first(where: { $0.processID == targetApp.processID }) {
                    filter = SCContentFilter(display: display, including: [scApp], exceptingWindows: [])
                } else {
                    let ownApp = content.applications.filter { $0.bundleIdentifier == (Bundle.main.bundleIdentifier ?? "") }
                    filter = SCContentFilter(display: display, excludingApplications: ownApp, exceptingWindows: [])
                }

                let config = SCStreamConfiguration()
                config.capturesAudio = true
                config.excludesCurrentProcessAudio = true
                config.sampleRate = 48000
                config.channelCount = 1
                config.width = 2
                config.height = 2
                config.minimumFrameInterval = CMTime(value: 1, timescale: 1)

                let stream = SCStream(filter: filter, configuration: config, delegate: self)
                try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: scOutputQueue)
                try await stream.startCapture()

                self.scStream = stream
                self.isCapturing = true
            } catch {
                // Silently fallback without breaking mic capture
                self.scStream = nil
            }
        }
    }

    /// Stops all running audio engines
    public func stopCapture() {
        if let engine = audioEngine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
            self.audioEngine = nil
        }

        if let stream = scStream {
            stream.stopCapture { _ in }
            self.scStream = nil
        }

        isCapturing = false
        onAudioLevelUpdate?(0.0)
    }

    // MARK: - RMS Amplitude Calculation for 5-Bar Equalizer
    @discardableResult
    private func calculateRMS(from buffer: AVAudioPCMBuffer) -> Float {
        guard let channelData = buffer.floatChannelData?[0] else { return 0 }
        let frameLength = Int(buffer.frameLength)
        guard frameLength > 0 else { return 0 }

        var sum: Float = 0
        for i in 0..<frameLength {
            let sample = channelData[i]
            sum += sample * sample
        }

        let rms = sqrt(sum / Float(frameLength))
        // High sensitivity: boost whispers and normal speaking levels
        let normalizedLevel = min(max(rms * 9.0, 0.0), 1.0)
        let db = max(20 * log10(max(rms, 0.0001)), -60.0)
        let now = CACurrentMediaTime()
        if normalizedLevel > 0.035 {
            self.lastMicSpeechTimestamp = now
        }
        if now - lastLevelEmittedTime >= 0.033 {
            lastLevelEmittedTime = now
            Task { @MainActor in
                self.audioLevel = normalizedLevel
                self.audioDbLevel = db
            }
            onAudioLevelUpdate?(normalizedLevel)
        }
        return normalizedLevel
    }

    @discardableResult
    private func calculateRMS(from sampleBuffer: CMSampleBuffer) -> Float {
        guard let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else { return 0 }
        var length = 0
        var dataPointer: UnsafeMutablePointer<Int8>?
        let status = CMBlockBufferGetDataPointer(
            blockBuffer,
            atOffset: 0,
            lengthAtOffsetOut: nil,
            totalLengthOut: &length,
            dataPointerOut: &dataPointer
        )
        guard status == kCMBlockBufferNoErr, let dataPointer = dataPointer, length > 0 else { return 0 }

        let sampleCount = length / MemoryLayout<Float32>.size
        guard sampleCount > 0 else { return 0 }
        let floatPointer = UnsafeRawPointer(dataPointer).bindMemory(to: Float32.self, capacity: sampleCount)

        var sum: Float = 0
        for i in 0..<sampleCount {
            let sample = floatPointer[i]
            sum += sample * sample
        }
        let rms = sqrt(sum / Float(sampleCount))
        let normalizedLevel = min(max(rms * 9.0, 0.0), 1.0)
        let db = max(20 * log10(max(rms, 0.0001)), -60.0)
        let now = CACurrentMediaTime()
        if normalizedLevel > 0.015 {
            self.lastSystemAudioTimestamp = now
        }
        if now - lastMicSpeechTimestamp >= 0.8 && now - lastLevelEmittedTime >= 0.033 {
            lastLevelEmittedTime = now
            Task { @MainActor in
                self.audioLevel = normalizedLevel
                self.audioDbLevel = db
            }
            onAudioLevelUpdate?(normalizedLevel)
        }
        return normalizedLevel
    }

    deinit {
        stopCapture()
    }
}

// MARK: - SCStreamDelegate & SCStreamOutput
extension AudioCaptureManager: SCStreamDelegate, SCStreamOutput {
    public func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio, sampleBuffer.isValid else { return }
        let sysLevel = calculateRMS(from: sampleBuffer)
        let now = CACurrentMediaTime()
        if sysLevel > 0.015 {
            self.lastSystemAudioTimestamp = now
        }

        // If in adaptive or combined mode, prioritize microphone when user is actively speaking
        if activeSource == .adaptive || activeSource == .combined {
            if now - lastMicSpeechTimestamp < 0.8 {
                return
            }
        }
        onSampleBuffer?(sampleBuffer)
    }

    public func stream(_ stream: SCStream, didStopWithError error: Error) {
        // SCStream stopped or suspended
    }
}

