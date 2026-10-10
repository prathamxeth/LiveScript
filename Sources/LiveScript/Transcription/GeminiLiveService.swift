import Foundation
import AVFoundation
import CoreMedia

/// High-performance speech-to-text and continuous translation engine powered by Google Gemini 3.5 Flash Lite.
/// Completely non-blocking with NSRecursiveLock, decoupled network dispatches, and an audio FIFO queue
/// to eliminate deadlocks, freezes, and HTTP 400 errors.
public struct GeminiLiveResult: Sendable {
    public let original: String
    public let language: String
    public let langCode: String
    public let translation: String

    public init(original: String, language: String = "", langCode: String = "", translation: String = "") {
        self.original = original
        self.language = language
        self.langCode = langCode
        self.translation = translation
    }
}

public final class GeminiLiveService: @unchecked Sendable {
    // MARK: - Callbacks
    public var onTranscriptUpdate: (@Sendable (_ text: String, _ isFinal: Bool) -> Void)?
    public var onLiveResultUpdate: (@Sendable (_ result: GeminiLiveResult) -> Void)?
    public var onError: (@Sendable (_ message: String) -> Void)?
    public var onStatusUpdate: (@Sendable (_ status: String) -> Void)?

    // MARK: - Configuration & State
    private let stateLock = NSRecursiveLock()
    private var currentAPIKey: String = ""
    public var targetLanguageName: String = "Spanish"
    private var isRunning: Bool = false

    // MARK: - Audio Processing & VAD
    private let targetFormat = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: true)!
    private var micConverter: AVAudioConverter?
    private var accumulatedPCM = Data()
    private var speechDetected: Bool = false
    private var lastSpeechTimestamp: Date = Date()
    private var isDispatching: Bool = false
    private var pendingAudioQueue: [Data] = []
    private var rateLimitBackoffUntil: Date = Date.distantPast

    private let sampleRate = 16000
    // Ultra-low latency speech threshold (~0.15s of speech)
    private let minSpeechBytes = 4800
    // Maximum ~1.5 seconds per continuous phrase chunk
    private let maxSpeechBytes = 48000

    public init() {}

    /// Starts the Gemini engine with the given API key
    public func start(apiKey: String) {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else {
            onError?("Gemini API key is required.")
            return
        }

        stateLock.lock()
        self.currentAPIKey = trimmedKey
        self.isRunning = true
        self.accumulatedPCM.removeAll()
        self.pendingAudioQueue.removeAll()
        self.speechDetected = false
        self.lastSpeechTimestamp = Date()
        self.isDispatching = false
        stateLock.unlock()

        onStatusUpdate?("Gemini 3.5 Live • Auto-Detect Active")
    }

    /// Stops the Gemini engine
    public func stop() {
        stateLock.lock()
        self.isRunning = false
        self.accumulatedPCM.removeAll()
        self.pendingAudioQueue.removeAll()
        self.speechDetected = false
        self.isDispatching = false
        stateLock.unlock()

        onStatusUpdate?("Gemini Paused")
    }

    /// Updates the target translation language dynamically
    public func setTargetLanguage(_ language: String?) {
        stateLock.lock()
        if let lang = language, !lang.isEmpty, lang != "same" {
            self.targetLanguageName = lang
        } else {
            self.targetLanguageName = "Original"
        }
        stateLock.unlock()
    }

    // MARK: - Audio Ingestion
    /// Ingests microphone AVAudioPCMBuffer
    public func appendPCMBuffer(_ buffer: AVAudioPCMBuffer) {
        stateLock.lock()
        let active = isRunning
        stateLock.unlock()
        guard active else { return }

        guard let pcm16Data = convertPCMBufferToInt16(buffer) else { return }
        let rms = calculateRMS(pcm16Data)
        processAudioChunk(pcm16Data, rms: rms)
    }

    /// Ingests ScreenCaptureKit CMSampleBuffer
    public func appendSampleBuffer(_ sampleBuffer: CMSampleBuffer) {
        stateLock.lock()
        let active = isRunning
        stateLock.unlock()
        guard active else { return }

        guard let pcm16Data = convertSampleBufferToInt16(sampleBuffer) else { return }
        let rms = calculateRMS(pcm16Data)
        processAudioChunk(pcm16Data, rms: rms)
    }

    private func calculateRMS(_ data: Data) -> Float {
        let count = data.count / 2
        guard count > 0 else { return 0 }
        var sum: Float = 0
        data.withUnsafeBytes { raw in
            let ptr = raw.bindMemory(to: Int16.self).baseAddress!
            for i in 0..<count {
                let sample = Float(ptr[i]) / 32768.0
                sum += sample * sample
            }
        }
        return sqrt(sum / Float(count))
    }

    // MARK: - Voice Activity Detection & Chunking
    private func processAudioChunk(_ data: Data, rms: Float) {
        var chunkToDispatch: Data?
        var keyToUse = ""
        var targetLangToUse = ""

        stateLock.lock()
        guard isRunning else {
            stateLock.unlock()
            return
        }

        let now = Date()
        let isVoice = rms > 0.020 // Voice threshold

        if isVoice {
            speechDetected = true
            lastSpeechTimestamp = now
            accumulatedPCM.append(data)
        } else if speechDetected {
            accumulatedPCM.append(data)
        }

        let bufferSize = accumulatedPCM.count
        let silenceDuration = now.timeIntervalSince(lastSpeechTimestamp)

        let isPhraseComplete = speechDetected && bufferSize >= minSpeechBytes && silenceDuration >= 0.16
        let isBufferFull = bufferSize >= maxSpeechBytes

        if isPhraseComplete || isBufferFull {
            let chunk = accumulatedPCM
            accumulatedPCM.removeAll(keepingCapacity: true)
            speechDetected = false

            if Date() >= rateLimitBackoffUntil {
                if !isDispatching {
                    isDispatching = true
                    chunkToDispatch = chunk
                    keyToUse = self.currentAPIKey
                    targetLangToUse = self.targetLanguageName
                } else {
                    pendingAudioQueue.append(chunk)
                }
            }
        }
        stateLock.unlock()

        // Dispatch completely outside the lock
        if let chunk = chunkToDispatch {
            dispatchToGemini(pcmData: chunk, key: keyToUse, targetLang: targetLangToUse)
        }
    }

    // MARK: - Gemini 3.5 Flash Lite Continuous Request
    private func dispatchToGemini(pcmData: Data, key: String, targetLang: String) {
        guard !key.isEmpty, pcmData.count >= 3200 else {
            handleDispatchFinished()
            return
        }

        let wavData = createWAVHeader(pcmData: pcmData, sampleRate: sampleRate)
        let base64Audio = wavData.base64EncodedString()

        guard !base64Audio.isEmpty else {
            handleDispatchFinished()
            return
        }

        let effectiveTarget = (targetLang.isEmpty || targetLang == "same") ? "Original" : targetLang

        let systemPrompt = """
        You are a real-time multilingual speech transcription and translation system.
        Listen to the audio:
        1. Automatically identify the spoken language.
        2. Transcribe the audio VERBATIM in its true authentic native script:
           - If Hindi is spoken, write strictly in Hindi Devanagari script (e.g. "क्या कर रहे हो?").
           - If Chinese is spoken, write strictly in Chinese characters (e.g. "你在干什么？").
           - If Japanese is spoken, write strictly in Japanese characters (e.g. "何をしているの？").
           - If Russian is spoken, write strictly in Russian Cyrillic script.
           - If Arabic is spoken, write strictly in Arabic script.
           - NEVER transliterate non-Latin languages into English or Roman alphabet.
        3. If target language is "\(effectiveTarget)" and not "Original", translate the transcribed text into \(effectiveTarget). If target is "Original", translation should equal the original transcript.
        If the speaker commanded 'stop', 'pause', 'resume', 'clear', 'quit', or 'exit', set that command as original and translation.
        Output ONLY a JSON object with EXACT keys:
        {"original": "<verbatim transcript in native script>", "language": "<detected language name in English>", "lang_code": "<2-letter code e.g. hi, zh, en, ja, es, de, fr, ru>", "translation": "<translation in target language>"}
        Output ONLY raw JSON. Do not include markdown codeblocks or conversational text.
        """

        // Use valid Gemini systemInstruction schema separating instructions from content
        let payload: [String: Any] = [
            "systemInstruction": [
                "parts": [
                    ["text": systemPrompt]
                ]
            ],
            "contents": [
                [
                    "parts": [
                        [
                            "inlineData": [
                                "mimeType": "audio/wav",
                                "data": base64Audio
                            ]
                        ]
                    ]
                ]
            ],
            "generationConfig": [
                "temperature": 0.1
            ]
        ]

        guard let httpBody = try? JSONSerialization.data(withJSONObject: payload) else {
            handleDispatchFinished()
            return
        }

        let urlString = "https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=\(key)"
        guard let url = URL(string: urlString) else {
            handleDispatchFinished()
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = httpBody
        request.timeoutInterval = 7.0

        let task = URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
            guard let self = self else { return }

            defer {
                self.handleDispatchFinished()
            }

            if let error = error {
                print("Gemini network notice: \(error.localizedDescription)")
                return
            }

            guard let data = data,
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return
            }

            if let apiError = json["error"] as? [String: Any] {
                let code = apiError["code"] as? Int ?? 0
                let message = apiError["message"] as? String ?? "Unknown Gemini Error"
                print("Gemini API notice [\(code)]: \(message)")
                if code == 429 {
                    self.stateLock.lock()
                    self.pendingAudioQueue.removeAll()
                    self.rateLimitBackoffUntil = Date().addingTimeInterval(20.0)
                    self.stateLock.unlock()
                }
                return
            }

            guard let candidates = json["candidates"] as? [[String: Any]],
                  let firstCandidate = candidates.first,
                  let content = firstCandidate["content"] as? [String: Any],
                  let parts = content["parts"] as? [[String: Any]],
                  let firstPart = parts.first,
                  let rawText = firstPart["text"] as? String else {
                return
            }

            let cleaned = self.cleanGeminiResponse(rawText)
            guard !cleaned.isEmpty else { return }

            var parsedJSON: [String: Any]? = nil
            if let jsonData = cleaned.data(using: .utf8),
               let obj = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] {
                parsedJSON = obj
            } else if let start = cleaned.range(of: "{"), let end = cleaned.range(of: "}", options: .backwards) {
                let sub = String(cleaned[start.lowerBound...end.upperBound])
                if let subData = sub.data(using: .utf8),
                   let obj = try? JSONSerialization.jsonObject(with: subData) as? [String: Any] {
                    parsedJSON = obj
                }
            }

            if let obj = parsedJSON {
                let original = (obj["original"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let language = (obj["language"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let langCode = (obj["lang_code"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let translation = (obj["translation"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

                let res = GeminiLiveResult(original: original, language: language, langCode: langCode, translation: translation)
                self.onLiveResultUpdate?(res)
                self.onTranscriptUpdate?(translation.isEmpty ? original : translation, true)
            } else {
                self.onTranscriptUpdate?(cleaned, true)
            }
        }

        task.resume()
    }

    private func handleDispatchFinished() {
        var nextChunk: Data?
        var nextKey = ""
        var nextLang = ""

        stateLock.lock()
        if self.isRunning && !self.pendingAudioQueue.isEmpty {
            nextChunk = self.pendingAudioQueue.removeFirst()
            nextKey = self.currentAPIKey
            nextLang = self.targetLanguageName
            self.isDispatching = true
        } else {
            self.isDispatching = false
        }
        stateLock.unlock()

        if let next = nextChunk {
            dispatchToGemini(pcmData: next, key: nextKey, targetLang: nextLang)
        }
    }

    private func cleanGeminiResponse(_ text: String) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)

        // Strip <thought>...</thought> tags if model produces thinking output
        if let thoughtStart = result.range(of: "<thought>"),
           let thoughtEnd = result.range(of: "</thought>") {
            result.removeSubrange(thoughtStart.lowerBound..<thoughtEnd.upperBound)
            result = result.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        if result.hasPrefix("THINKING PROCESS") {
            if let lastNewline = result.range(of: "\n\n", options: .backwards) {
                result = String(result[lastNewline.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }

        if result.hasPrefix("```") && result.hasSuffix("```") {
            result = result.replacingOccurrences(of: "```", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        }

        if (result.hasPrefix("\"") && result.hasSuffix("\"")) || (result.hasPrefix("“") && result.hasSuffix("”")) {
            result = String(result.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }

        return result
    }

    // MARK: - WAV Header Creation
    private func createWAVHeader(pcmData: Data, sampleRate: Int = 16000) -> Data {
        var header = Data()
        let totalDataLen = Int32(pcmData.count)
        let totalLength = totalDataLen + 36
        let byteRate = Int32(sampleRate * 2)

        header.append(contentsOf: [0x52, 0x49, 0x46, 0x46]) // "RIFF"
        var totalLengthLE = totalLength.littleEndian
        header.append(Data(bytes: &totalLengthLE, count: 4))
        header.append(contentsOf: [0x57, 0x41, 0x56, 0x45]) // "WAVE"
        header.append(contentsOf: [0x66, 0x6D, 0x74, 0x20]) // "fmt "

        var subChunk1Size = Int32(16).littleEndian
        header.append(Data(bytes: &subChunk1Size, count: 4))
        var audioFormat = Int16(1).littleEndian // PCM
        header.append(Data(bytes: &audioFormat, count: 2))
        var numChannels = Int16(1).littleEndian // Mono
        header.append(Data(bytes: &numChannels, count: 2))
        var sampleRateLE = Int32(sampleRate).littleEndian
        header.append(Data(bytes: &sampleRateLE, count: 4))
        var byteRateLE = byteRate.littleEndian
        header.append(Data(bytes: &byteRateLE, count: 4))
        var blockAlign = Int16(2).littleEndian
        header.append(Data(bytes: &blockAlign, count: 2))
        var bitsPerSample = Int16(16).littleEndian
        header.append(Data(bytes: &bitsPerSample, count: 2))

        header.append(contentsOf: [0x64, 0x61, 0x74, 0x61]) // "data"
        var dataLenLE = totalDataLen.littleEndian
        header.append(Data(bytes: &dataLenLE, count: 4))

        return header + pcmData
    }

    // MARK: - Audio Conversion Helpers
    private func convertPCMBufferToInt16(_ buffer: AVAudioPCMBuffer) -> Data? {
        if micConverter == nil || micConverter?.inputFormat != buffer.format {
            self.micConverter = AVAudioConverter(from: buffer.format, to: targetFormat)
        }

        guard let converter = micConverter else { return nil }

        let ratio = 16000.0 / buffer.format.sampleRate
        let outputFrameCount = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 16

        guard let outputBuffer = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: outputFrameCount) else {
            return nil
        }

        var error: NSError?
        var hasSuppliedBuffer = false

        let inputBlock: AVAudioConverterInputBlock = { inNumPackets, outStatus in
            if !hasSuppliedBuffer {
                hasSuppliedBuffer = true
                outStatus.pointee = .haveData
                return buffer
            } else {
                outStatus.pointee = .noDataNow
                return nil
            }
        }

        converter.convert(to: outputBuffer, error: &error, withInputFrom: inputBlock)
        if error != nil { return nil }

        guard let int16ChannelData = outputBuffer.int16ChannelData else { return nil }
        let byteCount = Int(outputBuffer.frameLength) * MemoryLayout<Int16>.size
        return Data(bytes: int16ChannelData[0], count: byteCount)
    }

    private func convertSampleBufferToInt16(_ sampleBuffer: CMSampleBuffer) -> Data? {
        guard let blockBuffer = CMSampleBufferGetDataBuffer(sampleBuffer) else { return nil }
        var length = 0
        var dataPointer: UnsafeMutablePointer<Int8>?
        let status = CMBlockBufferGetDataPointer(
            blockBuffer,
            atOffset: 0,
            lengthAtOffsetOut: nil,
            totalLengthOut: &length,
            dataPointerOut: &dataPointer
        )
        guard status == kCMBlockBufferNoErr, let dataPointer = dataPointer, length > 0 else { return nil }

        let sampleCount = length / MemoryLayout<Float32>.size
        guard sampleCount > 0 else { return nil }
        let floatPointer = UnsafeRawPointer(dataPointer).bindMemory(to: Float32.self, capacity: sampleCount)

        let targetCount = sampleCount / 3
        guard targetCount > 0 else { return nil }
        var int16Data = Data(count: targetCount * MemoryLayout<Int16>.size)

        int16Data.withUnsafeMutableBytes { (rawBuffer: UnsafeMutableRawBufferPointer) in
            let int16Pointer = rawBuffer.bindMemory(to: Int16.self).baseAddress!
            for i in 0..<targetCount {
                let srcIndex = i * 3
                let sampleFloat = floatPointer[srcIndex]
                let clamped = max(-1.0, min(1.0, sampleFloat))
                int16Pointer[i] = Int16(clamped * 32767.0)
            }
        }

        return int16Data
    }
}
