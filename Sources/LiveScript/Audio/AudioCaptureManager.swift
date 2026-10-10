import Foundation
import AVFoundation
import ScreenCaptureKit
import CoreMedia
import Observation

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

/// Unified audio capture manager combining AVAudioEngine (Microphone) and ScreenCaptureKit (System Audio)
/// with real-time zero-latency audio mixing and 48kHz canonical sample synchronization.
@Observable
public final class AudioCaptureManager: NSObject, @unchecked Sendable {
    // MARK: - Canonical Audio Format (48.0 kHz Mono Float32)
    public static let canonicalFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48000, channels: 1, interleaved: false)!

    // MARK: - Engines
    @ObservationIgnored private var audioEngine: AVAudioEngine?
    @ObservationIgnored private var scStream: SCStream?
    @ObservationIgnored private let scOutputQueue = DispatchQueue(label: "com.livescript.scOutputQueue", qos: .userInitiated)

    // MARK: - Format Converters
    @ObservationIgnored private var micConverter: AVAudioConverter?
    @ObservationIgnored private var sysConverter: AVAudioConverter?

    // MARK: - Real-Time Audio Mixer State
    @ObservationIgnored private let mixerLock = NSLock()
    @ObservationIgnored private var sysAudioRingBuffer: [Float] = []
    @ObservationIgnored private var lastMicBufferTime: Double = 0

    // MARK: - Observable State
    public private(set) var activeSource: AudioInputSource = .combined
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
            if now - lastMicSpeechTimestamp < 0.9 && now - lastSystemAudioTimestamp < 0.9 {
                return "Both (Mic + Meeting Active)"
            } else if now - lastMicSpeechTimestamp < 0.9 {
                return "\(inputDeviceName) (Voice)"
            } else if now - lastSystemAudioTimestamp < 1.0 {
                return "System Audio (Active)"
            } else {
                return "Adaptive (Mic + System)"
            }
        case .microphone:
            return "\(inputDeviceName) • \(sampleRateString)"
        case .systemAudio:
            return activeTargetAppName.map { "App: \($0) • \(sampleRateString)" } ?? "System Audio • \(sampleRateString)"
        case .combined:
            return activeTargetAppName.map { "\(inputDeviceName) + \($0)" } ?? "Both: Mic + System Audio"
        }
    }

    // MARK: - Callbacks
    public var onPCMBuffer: (@Sendable (AVAudioPCMBuffer) -> Void)?
    public var onSampleBuffer: (@Sendable (CMSampleBuffer) -> Void)?
    public var onAudioLevelUpdate: (@Sendable (Float) -> Void)?
    public var onSourceChanged: (@Sendable (AudioInputSource) -> Void)?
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

    /// Starts capturing audio based on the chosen input source. Defaults to combined mode for meeting & call capture.
    public func startCapture(source: AudioInputSource = .combined, targetApp: TargetAudioApp? = nil) {
        stopCapture()
        self.activeSource = source
        self.activeTargetAppName = targetApp?.applicationName

        mixerLock.lock()
        sysAudioRingBuffer.removeAll()
        lastMicBufferTime = 0
        mixerLock.unlock()

        switch source {
        case .adaptive, .combined:
            startMicrophoneCapture()
            startSystemAudioCapture(targetApp: targetApp)
        case .microphone:
            startMicrophoneCapture()
        case .systemAudio:
            startSystemAudioCapture(targetApp: targetApp)
        }

        onSourceChanged?(source)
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
        self.sampleRateString = "48.0 kHz"
        self.channelCount = 1

        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] rawBuffer, _ in
            guard let self = self else { return }
            self.processMicrophoneBuffer(rawBuffer)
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
                let mainDisplayID = CGMainDisplayID()
                guard let display = content.displays.first(where: { $0.displayID == mainDisplayID }) ?? content.displays.first else {
                    print("[LiveScript Audio] No active display available for ScreenCaptureKit")
                    return
                }

                let filter: SCContentFilter
                if let targetApp = targetApp,
                   let scApp = content.applications.first(where: { $0.processID == targetApp.processID }) {
                    filter = SCContentFilter(display: display, including: [scApp], exceptingWindows: [])
                } else {
                    let ownBundleID = Bundle.main.bundleIdentifier ?? "com.antigravity.LiveScript"
                    let ownApps = content.applications.filter { $0.bundleIdentifier == ownBundleID }
                    filter = SCContentFilter(display: display, excludingApplications: ownApps, exceptingWindows: [])
                }

                let config = SCStreamConfiguration()
                config.capturesAudio = true
                config.excludesCurrentProcessAudio = true
                config.sampleRate = 48000
                config.channelCount = 2
                config.width = 128
                config.height = 128
                config.minimumFrameInterval = CMTime(value: 1, timescale: 15)

                let stream = SCStream(filter: filter, configuration: config, delegate: self)
                // Register both audio and screen output to guarantee continuous capture clock on macOS Sonoma & Sequoia
                try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: scOutputQueue)
                try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: scOutputQueue)
                try await stream.startCapture()

                self.scStream = stream
                self.isCapturing = true
                print("[LiveScript Audio] ScreenCaptureKit system audio capture active (dual output pumped)")
            } catch {
                print("[LiveScript Audio] ScreenCaptureKit startCapture error: \(error.localizedDescription)")
                self.scStream = nil
                Task { @MainActor in
                    self.onError?("System Audio requires Screen Recording permission. Enable LiveScript in System Settings -> Privacy & Security -> Screen & System Audio Recording.")
                }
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

        mixerLock.lock()
        sysAudioRingBuffer.removeAll()
        lastMicBufferTime = 0
        mixerLock.unlock()

        isCapturing = false
        onAudioLevelUpdate?(0.0)
    }

    // MARK: - Core Audio Processing & Mixing Pipeline

    private func processMicrophoneBuffer(_ rawBuffer: AVAudioPCMBuffer) {
        guard let canonicalMic = convertToCanonical(rawBuffer, converter: &micConverter) else { return }
        guard let micChannel = canonicalMic.floatChannelData?[0] else { return }
        let micFrames = Int(canonicalMic.frameLength)
        guard micFrames > 0 else { return }

        let now = CACurrentMediaTime()
        lastMicBufferTime = now
        let micRMS = calculateRMS(channelData: micChannel, frameLength: micFrames)
        if micRMS > 0.020 {
            lastMicSpeechTimestamp = now
        }

        if activeSource == .microphone {
            emitAudioLevel(micRMS)
            onPCMBuffer?(canonicalMic)
            return
        }

        // Combined / Adaptive Mode: Mix with queued System Audio frames
        mixerLock.lock()
        let availableSys = sysAudioRingBuffer.count
        let framesToMix = min(micFrames, availableSys)

        guard let mixedBuffer = AVAudioPCMBuffer(pcmFormat: Self.canonicalFormat, frameCapacity: AVAudioFrameCount(micFrames)),
              let mixChannel = mixedBuffer.floatChannelData?[0] else {
            mixerLock.unlock()
            emitAudioLevel(micRMS)
            onPCMBuffer?(canonicalMic)
            return
        }
        mixedBuffer.frameLength = AVAudioFrameCount(micFrames)

        if framesToMix > 0 {
            for i in 0..<framesToMix {
                let micSample = micChannel[i]
                let sysSample = sysAudioRingBuffer[i]
                // Soft saturation clamp to prevent clipping while preserving full crisp fidelity
                let mixed = micSample + sysSample
                mixChannel[i] = max(-1.0, min(1.0, mixed))
            }
            sysAudioRingBuffer.removeFirst(framesToMix)

            for i in framesToMix..<micFrames {
                mixChannel[i] = micChannel[i]
            }
        } else {
            for i in 0..<micFrames {
                mixChannel[i] = micChannel[i]
            }
        }
        mixerLock.unlock()

        let mixRMS = calculateRMS(channelData: mixChannel, frameLength: micFrames)
        emitAudioLevel(mixRMS)
        onPCMBuffer?(mixedBuffer)
    }

    private func processSystemAudioBuffer(_ sampleBuffer: CMSampleBuffer) {
        guard let canonicalSys = Self.sampleBufferToCanonicalPCMBuffer(sampleBuffer) else { return }
        guard let sysChannel = canonicalSys.floatChannelData?[0] else { return }
        let sysFrames = Int(canonicalSys.frameLength)
        guard sysFrames > 0 else { return }

        let sysRMS = calculateRMS(channelData: sysChannel, frameLength: sysFrames)
        let now = CACurrentMediaTime()
        if sysRMS > 0.008 {
            lastSystemAudioTimestamp = now
        }

        mixerLock.lock()
        let micIsActive = (now - lastMicBufferTime < 0.20)
        let micIsSpeaking = (now - lastMicSpeechTimestamp < 0.35)

        if activeSource == .systemAudio {
            mixerLock.unlock()
            emitAudioLevel(sysRMS)
            onPCMBuffer?(canonicalSys)
            return
        }

        // Combined / Adaptive Mode (BOTH):
        if !micIsActive || !micIsSpeaking {
            // When user on mic is quiet or muted (e.g. during a WhatsApp/Zoom/Teams/Discord call),
            // deliver caller's spoken audio directly with zero latency so real-time translation is instantaneous!
            mixerLock.unlock()
            emitAudioLevel(sysRMS)
            onPCMBuffer?(canonicalSys)
        } else {
            // Both user and caller are speaking simultaneously: queue system frames for real-time mixing
            for i in 0..<sysFrames {
                sysAudioRingBuffer.append(sysChannel[i])
            }
            if sysAudioRingBuffer.count > 48000 {
                sysAudioRingBuffer.removeFirst(sysAudioRingBuffer.count - 48000)
            }
            mixerLock.unlock()
        }
    }

    // MARK: - Direct ScreenCaptureKit to Canonical PCM Conversion
    public static func sampleBufferToCanonicalPCMBuffer(_ sampleBuffer: CMSampleBuffer) -> AVAudioPCMBuffer? {
        guard let formatDesc = CMSampleBufferGetFormatDescription(sampleBuffer),
              var asbd = CMAudioFormatDescriptionGetStreamBasicDescription(formatDesc)?.pointee,
              let avFormat = AVAudioFormat(streamDescription: &asbd) else {
            return nil
        }

        let numSamples = CMSampleBufferGetNumSamples(sampleBuffer)
        guard numSamples > 0 else { return nil }

        guard let tempPCM = AVAudioPCMBuffer(pcmFormat: avFormat, frameCapacity: AVAudioFrameCount(numSamples)) else {
            return nil
        }
        tempPCM.frameLength = AVAudioFrameCount(numSamples)

        let status = CMSampleBufferCopyPCMDataIntoAudioBufferList(
            sampleBuffer,
            at: 0,
            frameCount: Int32(numSamples),
            into: tempPCM.mutableAudioBufferList
        )
        guard status == noErr else { return nil }

        guard let canonical = AVAudioPCMBuffer(pcmFormat: canonicalFormat, frameCapacity: AVAudioFrameCount(numSamples)) else {
            return nil
        }
        canonical.frameLength = AVAudioFrameCount(numSamples)

        guard let out = canonical.floatChannelData?[0] else { return nil }

        if avFormat.channelCount >= 2,
           let inL = tempPCM.floatChannelData?[0],
           let inR = tempPCM.floatChannelData?[1] {
            // Stereo downmixing to mono
            for i in 0..<Int(numSamples) {
                out[i] = (inL[i] + inR[i]) * 0.5
            }
        } else if let in0 = tempPCM.floatChannelData?[0] {
            out.initialize(from: in0, count: Int(numSamples))
        } else {
            return nil
        }

        return canonical
    }

    public static func sampleBufferToPCMBuffer(_ sampleBuffer: CMSampleBuffer) -> AVAudioPCMBuffer? {
        return sampleBufferToCanonicalPCMBuffer(sampleBuffer)
    }

    // MARK: - Format Conversion Helper
    private func convertToCanonical(_ buffer: AVAudioPCMBuffer, converter: inout AVAudioConverter?) -> AVAudioPCMBuffer? {
        if buffer.format == Self.canonicalFormat {
            return buffer
        }

        if converter == nil || converter?.inputFormat != buffer.format {
            converter = AVAudioConverter(from: buffer.format, to: Self.canonicalFormat)
        }

        guard let conv = converter else { return nil }

        let ratio = Self.canonicalFormat.sampleRate / buffer.format.sampleRate
        let outCapacity = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 64

        guard let outBuffer = AVAudioPCMBuffer(pcmFormat: Self.canonicalFormat, frameCapacity: outCapacity) else {
            return nil
        }

        var error: NSError?
        var hasSupplied = false

        let inputBlock: AVAudioConverterInputBlock = { _, outStatus in
            if !hasSupplied {
                hasSupplied = true
                outStatus.pointee = .haveData
                return buffer
            } else {
                outStatus.pointee = .noDataNow
                return nil
            }
        }

        conv.convert(to: outBuffer, error: &error, withInputFrom: inputBlock)
        if error != nil { return nil }
        return outBuffer
    }

    // MARK: - RMS Amplitude & Level Helpers
    private func calculateRMS(channelData: UnsafePointer<Float>, frameLength: Int) -> Float {
        guard frameLength > 0 else { return 0 }
        var sum: Float = 0
        for i in 0..<frameLength {
            let sample = channelData[i]
            sum += sample * sample
        }
        let rms = sqrt(sum / Float(frameLength))
        return min(max(rms * 9.0, 0.0), 1.0)
    }

    private func emitAudioLevel(_ normalizedLevel: Float) {
        let now = CACurrentMediaTime()
        if now - lastLevelEmittedTime >= 0.033 {
            lastLevelEmittedTime = now
            let db = max(20 * log10(max(normalizedLevel / 9.0, 0.0001)), -60.0)
            Task { @MainActor in
                self.audioLevel = normalizedLevel
                self.audioDbLevel = db
            }
            onAudioLevelUpdate?(normalizedLevel)
        }
    }

    deinit {
        stopCapture()
    }
}

// MARK: - SCStreamDelegate & SCStreamOutput
extension AudioCaptureManager: SCStreamDelegate, SCStreamOutput {
    public func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        if type == .screen { return } // Discard video frames; screen output ensures active display clock
        guard type == .audio, sampleBuffer.isValid else { return }
        processSystemAudioBuffer(sampleBuffer)
    }

    public func stream(_ stream: SCStream, didStopWithError error: Error) {
        print("[LiveScript Audio] SCStream stopped with error: \(error.localizedDescription)")
    }
}
