import Foundation
@preconcurrency import AVFoundation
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

/// Robust, fault-tolerant Audio Capture Manager that captures both microphone audio (even when in use by Zoom,
/// Teams, WhatsApp, FaceTime, Discord, etc.) and ScreenCaptureKit system audio with zero-latency 48kHz canonical conversion.
@Observable
public final class AudioCaptureManager: NSObject, @unchecked Sendable {
    // MARK: - Canonical Audio Format (48.0 kHz Mono Float32 Non-Interleaved)
    public static let canonicalFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 48000, channels: 1, interleaved: false)!

    // MARK: - Capture Engines
    @ObservationIgnored private var audioEngine: AVAudioEngine?
    @ObservationIgnored private var captureSession: AVCaptureSession?
    @ObservationIgnored private let micQueue = DispatchQueue(label: "com.livescript.micCaptureQueue", qos: .userInitiated)

    @ObservationIgnored private var scStream: SCStream?
    @ObservationIgnored private let scOutputQueue = DispatchQueue(label: "com.livescript.scOutputQueue", qos: .userInitiated)

    // MARK: - Combined Synchronized Audio Mixer
    @ObservationIgnored private let mixerLock = NSLock()
    @ObservationIgnored private var sysAudioRingBuffer: [Float] = []
    @ObservationIgnored private let maxRingBufferSize = 48000
    @ObservationIgnored private var lastMicBufferTime: Double = 0

    // MARK: - Format Converters (Protected by locks)
    @ObservationIgnored private let micConverterLock = NSLock()
    @ObservationIgnored private var micConverter: AVAudioConverter?

    @ObservationIgnored private let sysConverterLock = NSLock()
    @ObservationIgnored private var sysConverter: AVAudioConverter?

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
    @ObservationIgnored private var sysRMSLevel: Float = 0.0
    @ObservationIgnored private var lastLevelEmittedTime: Double = 0
    @ObservationIgnored private var isReconnectingSCStream = false

    public var currentInputDescription: String {
        switch activeSource {
        case .adaptive, .combined:
            let now = CACurrentMediaTime()
            if now - lastMicSpeechTimestamp < 1.0 && now - lastSystemAudioTimestamp < 1.0 {
                return "Active: Both (Mic + Meeting)"
            } else if now - lastSystemAudioTimestamp < 1.0 {
                return "Active: Meeting / App Audio"
            } else if now - lastMicSpeechTimestamp < 1.0 {
                return "\(inputDeviceName) (Voice)"
            } else {
                return "\(inputDeviceName) + System Audio"
            }
        case .microphone:
            return "\(inputDeviceName) • \(sampleRateString)"
        case .systemAudio:
            return activeTargetAppName.map { "App: \($0) • \(sampleRateString)" } ?? "System Audio • \(sampleRateString)"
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
        setupDeviceNotifications()
    }

    private func setupDeviceNotifications() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleAudioConfigurationChange),
            name: .AVAudioEngineConfigurationChange,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleDeviceConnectionChange),
            name: AVCaptureDevice.wasConnectedNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleDeviceConnectionChange),
            name: AVCaptureDevice.wasDisconnectedNotification,
            object: nil
        )
    }

    @objc private func handleAudioConfigurationChange(_ notification: Notification) {
        print("[LiveScript Audio] Audio hardware configuration changed (call active or device switched). Re-syncing capture...")
        if isCapturing && (activeSource == .combined || activeSource == .microphone || activeSource == .adaptive) {
            restartMicrophoneCapture()
        }
    }

    @objc private func handleDeviceConnectionChange(_ notification: Notification) {
        print("[LiveScript Audio] Audio device connected or disconnected. Re-syncing microphone...")
        if isCapturing && (activeSource == .combined || activeSource == .microphone || activeSource == .adaptive) {
            restartMicrophoneCapture()
        }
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

    // MARK: - Ultra-Low Latency Streaming Microphone Pipeline (AVAudioEngine Primary)
    private func startMicrophoneCapture(retryCount: Int = 0) {
        stopMicrophoneCapture()

        if let micDevice = AVCaptureDevice.default(for: .audio) {
            self.inputDeviceName = micDevice.localizedName
        } else {
            self.inputDeviceName = "MacBook Microphone"
        }
        self.sampleRateString = "48.0 kHz"
        self.channelCount = 1

        let engine = AVAudioEngine()
        let inputNode = engine.inputNode

        var format = inputNode.outputFormat(forBus: 0)
        if format.sampleRate <= 0 || format.channelCount <= 0 {
            format = inputNode.inputFormat(forBus: 0)
        }

        guard format.sampleRate > 0 && format.channelCount > 0 else {
            print("[LiveScript Audio] Invalid AVAudioEngine hardware format (\(format)), falling back to AVCaptureSession")
            startFallbackCaptureSession()
            return
        }

        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] rawBuffer, _ in
            guard let self = self else { return }
            self.processMicrophonePCMBuffer(rawBuffer)
        }

        do {
            engine.prepare()
            try engine.start()
            self.audioEngine = engine
            self.isCapturing = true
            print("[LiveScript Audio] Ultra-low latency microphone engine running (buffer 1024, \(format.sampleRate)Hz, bus 0)")
        } catch {
            print("[LiveScript Audio] AVAudioEngine start error: \(error.localizedDescription) (retry \(retryCount))")
            if retryCount < 2 {
                micQueue.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                    self?.startMicrophoneCapture(retryCount: retryCount + 1)
                }
            } else {
                print("[LiveScript Audio] Falling back to AVCaptureSession for shared microphone stream")
                startFallbackCaptureSession()
            }
        }
    }

    private func restartMicrophoneCapture() {
        micQueue.async { [weak self] in
            guard let self = self else { return }
            self.stopMicrophoneCapture()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                guard self.isCapturing else { return }
                self.startMicrophoneCapture()
            }
        }
    }

    private func stopMicrophoneCapture() {
        if let engine = audioEngine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
            self.audioEngine = nil
        }
        if let session = captureSession {
            if session.isRunning {
                session.stopRunning()
            }
            self.captureSession = nil
        }
    }

    // MARK: - Resilient AVCaptureSession Fallback (Multi-App Multi-Client)
    private func startFallbackCaptureSession() {
        guard let micDevice = AVCaptureDevice.default(for: .audio) else { return }
        let session = AVCaptureSession()
        session.beginConfiguration()
        do {
            let input = try AVCaptureDeviceInput(device: micDevice)
            if session.canAddInput(input) { session.addInput(input) }
            let output = AVCaptureAudioDataOutput()
            output.setSampleBufferDelegate(self, queue: micQueue)
            if session.canAddOutput(output) { session.addOutput(output) }
            session.commitConfiguration()
            micQueue.async { session.startRunning() }
            self.captureSession = session
            self.isCapturing = true
            print("[LiveScript Audio] AVCaptureSession fallback running for \(micDevice.localizedName)")
        } catch {
            print("[LiveScript Audio] AVCaptureSession fallback error: \(error.localizedDescription)")
            onError?("Microphone capture error: \(error.localizedDescription)")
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
                try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: scOutputQueue)
                try stream.addStreamOutput(self, type: .screen, sampleHandlerQueue: scOutputQueue)
                try await stream.startCapture()

                self.scStream = stream
                self.isCapturing = true
                print("[LiveScript Audio] ScreenCaptureKit system audio capture active (dual output pumped)")
            } catch {
                print("[LiveScript Audio] ScreenCaptureKit startCapture notice: \(error.localizedDescription)")
                self.scStream = nil
                Task { @MainActor in
                    self.onError?("System Audio requires Screen Recording permission. Enable LiveScript in System Settings -> Privacy & Security -> Screen & System Audio Recording.")
                }
            }
        }
    }

    /// Stops all running audio engines
    public func stopCapture() {
        stopMicrophoneCapture()

        if let stream = scStream {
            stream.stopCapture { _ in }
            self.scStream = nil
        }

        mixerLock.lock()
        sysAudioRingBuffer.removeAll()
        mixerLock.unlock()

        isCapturing = false
        onAudioLevelUpdate?(0.0)
    }

    // MARK: - Core Audio Processing Pipeline (Microphone)

    private func processMicrophoneSampleBuffer(_ sampleBuffer: CMSampleBuffer) {
        micConverterLock.lock()
        let canonical = convertSampleBufferToCanonicalPCM(sampleBuffer, converter: &micConverter)
        micConverterLock.unlock()

        guard let canonicalMic = canonical else { return }
        processMicrophonePCMBuffer(canonicalMic)
    }

    private func processMicrophonePCMBuffer(_ rawBuffer: AVAudioPCMBuffer) {
        micConverterLock.lock()
        let canonical = convertPCMBufferToCanonical(rawBuffer, converter: &micConverter)
        micConverterLock.unlock()

        guard let canonicalMic = canonical else { return }
        guard let micChannel = canonicalMic.floatChannelData?[0] else { return }
        let micFrames = Int(canonicalMic.frameLength)
        guard micFrames > 0 else { return }

        let now = CACurrentMediaTime()
        lastMicBufferTime = now
        let micRMS = calculateRMS(channelData: micChannel, frameLength: micFrames)
        if micRMS > 0.015 {
            lastMicSpeechTimestamp = now
        }

        if activeSource == .microphone {
            emitAudioLevel(micRMS)
            onPCMBuffer?(canonicalMic)
            return
        }

        // Combined / Adaptive Mode: Synchronized mixing with System Audio (video calls & music)
        mixerLock.lock()
        let availableSys = sysAudioRingBuffer.count
        let isSystemActive = (availableSys > 0) || (now - lastSystemAudioTimestamp < 0.30)
        let isMicSpeaking = (now - lastMicSpeechTimestamp < 0.40)

        if availableSys > 0 {
            let framesToMix = min(micFrames, availableSys)
            guard let mixedBuffer = AVAudioPCMBuffer(pcmFormat: Self.canonicalFormat, frameCapacity: AVAudioFrameCount(micFrames)),
                  let mixChannel = mixedBuffer.floatChannelData?[0] else {
                mixerLock.unlock()
                emitAudioLevel(micRMS)
                onPCMBuffer?(canonicalMic)
                return
            }
            mixedBuffer.frameLength = AVAudioFrameCount(micFrames)

            // When user on mic is quiet, suppress ambient room hiss (0.05 gain) so the call / song is 100% clean
            let micGain: Float = isMicSpeaking ? 1.0 : 0.05
            var sysGain: Float = 1.0
            if sysRMSLevel < 0.08 && sysRMSLevel > 0.002 {
                sysGain = min(2.0, 0.08 / max(sysRMSLevel, 0.01))
            }

            for i in 0..<framesToMix {
                let micSample = micChannel[i] * micGain
                let sysSample = sysAudioRingBuffer[i] * sysGain
                let mixed = micSample + sysSample
                mixChannel[i] = max(-1.0, min(1.0, mixed))
            }
            sysAudioRingBuffer.removeFirst(framesToMix)

            for i in framesToMix..<micFrames {
                mixChannel[i] = micChannel[i] * micGain
            }
            mixerLock.unlock()

            let mixRMS = calculateRMS(channelData: mixChannel, frameLength: micFrames)
            emitAudioLevel(mixRMS)
            onPCMBuffer?(mixedBuffer)
        } else {
            mixerLock.unlock()
            // If system audio was active very recently but ring buffer is empty for a few ms,
            // don't send room noise alone if user is silent to avoid chopping words
            if isSystemActive && !isMicSpeaking {
                return
            }
            emitAudioLevel(micRMS)
            onPCMBuffer?(canonicalMic)
        }
    }

    // MARK: - Core Audio Processing Pipeline (System Audio / Meeting Audio)

    private func processSystemAudioBuffer(_ sampleBuffer: CMSampleBuffer) {
        sysConverterLock.lock()
        let canonical = convertSampleBufferToCanonicalPCM(sampleBuffer, converter: &sysConverter)
        sysConverterLock.unlock()

        guard let canonicalSys = canonical else { return }
        guard let sysChannel = canonicalSys.floatChannelData?[0] else { return }
        let sysFrames = Int(canonicalSys.frameLength)
        guard sysFrames > 0 else { return }

        let sysRMS = calculateRMS(channelData: sysChannel, frameLength: sysFrames)
        let now = CACurrentMediaTime()
        if sysRMS > 0.002 {
            lastSystemAudioTimestamp = now
            sysRMSLevel = sysRMS
        }

        let micIsActive = (now - lastMicBufferTime < 0.25)

        if activeSource == .systemAudio || !micIsActive {
            // Standalone system audio mode OR fallback if mic engine is inactive
            emitAudioLevel(sysRMS)
            onPCMBuffer?(canonicalSys)
            return
        }

        // In combined mode: queue into ring buffer for synchronized mixing with microphone frames
        mixerLock.lock()
        for i in 0..<sysFrames {
            sysAudioRingBuffer.append(sysChannel[i])
        }
        // Limit to max ~250ms (12,000 samples at 48kHz) to eliminate any lag accumulation
        if sysAudioRingBuffer.count > 12000 {
            sysAudioRingBuffer.removeFirst(sysAudioRingBuffer.count - 12000)
        }
        mixerLock.unlock()
    }

    // MARK: - Universal Canonical Converter (Any CMSampleBuffer -> 48kHz Mono Float32)
    public func convertSampleBufferToCanonicalPCM(_ sampleBuffer: CMSampleBuffer, converter: inout AVAudioConverter?) -> AVAudioPCMBuffer? {
        guard let formatDesc = CMSampleBufferGetFormatDescription(sampleBuffer),
              var asbd = CMAudioFormatDescriptionGetStreamBasicDescription(formatDesc)?.pointee,
              let inFormat = AVAudioFormat(streamDescription: &asbd) else {
            return nil
        }

        let numSamples = CMSampleBufferGetNumSamples(sampleBuffer)
        guard numSamples > 0 else { return nil }

        guard let tempPCM = AVAudioPCMBuffer(pcmFormat: inFormat, frameCapacity: AVAudioFrameCount(numSamples)) else {
            return nil
        }
        tempPCM.frameLength = AVAudioFrameCount(numSamples)

        let status = CMSampleBufferCopyPCMDataIntoAudioBufferList(
            sampleBuffer,
            at: 0,
            frameCount: Int32(numSamples),
            into: tempPCM.mutableAudioBufferList
        )
        guard status == noErr else {
            return nil
        }

        // Fast-path: 48kHz Float32 stereo or mono downmix directly into canonical 48kHz Mono Float32
        if inFormat.sampleRate == 48000 && inFormat.commonFormat == .pcmFormatFloat32 {
            guard let canonical = AVAudioPCMBuffer(pcmFormat: Self.canonicalFormat, frameCapacity: AVAudioFrameCount(numSamples)) else {
                return nil
            }
            canonical.frameLength = AVAudioFrameCount(numSamples)
            guard let outPtr = canonical.floatChannelData?[0] else { return nil }

            if inFormat.channelCount >= 2,
               let inL = tempPCM.floatChannelData?[0],
               let inR = tempPCM.floatChannelData?[1] {
                for i in 0..<Int(numSamples) {
                    outPtr[i] = (inL[i] + inR[i]) * 0.5
                }
                return canonical
            } else if let in0 = tempPCM.floatChannelData?[0] {
                outPtr.initialize(from: in0, count: Int(numSamples))
                return canonical
            }
        }

        if inFormat == Self.canonicalFormat {
            return tempPCM
        }

        return convertPCMBufferToCanonical(tempPCM, converter: &converter)
    }

    // MARK: - Direct Static Helper for CMSampleBuffer -> Canonical PCM
    private static let staticConverterLock = NSLock()
    nonisolated(unsafe) private static var staticConverter: AVAudioConverter?
    private static let staticManager = AudioCaptureManager()

    public static func sampleBufferToCanonicalPCMBuffer(_ sampleBuffer: CMSampleBuffer) -> AVAudioPCMBuffer? {
        staticConverterLock.lock()
        defer { staticConverterLock.unlock() }
        return staticManager.convertSampleBufferToCanonicalPCM(sampleBuffer, converter: &staticConverter)
    }

    public static func sampleBufferToPCMBuffer(_ sampleBuffer: CMSampleBuffer) -> AVAudioPCMBuffer? {
        return sampleBufferToCanonicalPCMBuffer(sampleBuffer)
    }

    // MARK: - Universal PCM to Canonical 48kHz Mono Float32 Converter
    public func convertPCMBufferToCanonical(_ buffer: AVAudioPCMBuffer, converter: inout AVAudioConverter?) -> AVAudioPCMBuffer? {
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
        if error != nil {
            return nil
        }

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
        NotificationCenter.default.removeObserver(self)
        stopCapture()
    }
}

// MARK: - AVCaptureAudioDataOutputSampleBufferDelegate (Shared Microphone Stream)
extension AudioCaptureManager: AVCaptureAudioDataOutputSampleBufferDelegate {
    public func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        processMicrophoneSampleBuffer(sampleBuffer)
    }
}

// MARK: - SCStreamDelegate & SCStreamOutput (System Audio Stream)
extension AudioCaptureManager: SCStreamDelegate, SCStreamOutput {
    public func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        if type == .screen { return } // Discard video frames; screen output ensures active display clock
        guard type == .audio, sampleBuffer.isValid else { return }
        processSystemAudioBuffer(sampleBuffer)
    }

    public func stream(_ stream: SCStream, didStopWithError error: Error) {
        print("[LiveScript Audio] SCStream stopped with notice: \(error.localizedDescription). Reconnecting...")
        guard isCapturing, !isReconnectingSCStream else { return }
        isReconnectingSCStream = true
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard let self = self, self.isCapturing else { return }
            self.isReconnectingSCStream = false
            if self.activeSource == .combined || self.activeSource == .systemAudio || self.activeSource == .adaptive {
                self.startSystemAudioCapture()
            }
        }
    }
}
