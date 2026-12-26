@preconcurrency import AVFoundation
import Foundation
import Observation
import os

private let voiceLogger = Logger(subsystem: "com.useshoal.demo", category: "CartesiaVoice")

// MARK: - URL Builder

enum CartesiaVoiceURLBuilder {
    static func agentSessionWebSocketURL(session: RemoteVoiceSession) -> URL? {
        guard var components = URLComponents(string: session.url) else {
            return nil
        }
        var items = components.queryItems ?? []
        if !items.contains(where: { $0.name == "cartesia_version" }) {
            items.append(URLQueryItem(name: "cartesia_version", value: session.version))
        }
        items.removeAll { $0.name == "access_token" }
        items.append(URLQueryItem(name: "access_token", value: session.token))
        components.queryItems = items
        return components.url
    }

    static func ttsWebSocketURL(token: RemoteVoiceToken) -> URL? {
        var components = URLComponents()
        components.scheme = "wss"
        components.host = "api.cartesia.ai"
        components.path = "/tts/websocket"
        components.queryItems = [
            URLQueryItem(name: "cartesia_version", value: token.version),
            URLQueryItem(name: "access_token", value: token.token)
        ]
        return components.url
    }

    static func sttTurnsWebSocketURL(
        token: RemoteVoiceToken,
        languageHint: String? = "en"
    ) -> URL? {
        var components = URLComponents()
        components.scheme = "wss"
        components.host = "api.cartesia.ai"
        components.path = "/stt/turns/websocket"
        let model = token.resolvedSTTTurnsModel
        var items = [
            URLQueryItem(name: "model", value: model),
            URLQueryItem(name: "encoding", value: "pcm_s16le"),
            URLQueryItem(name: "sample_rate", value: String(token.sttSampleRate))
        ]
        if let hint = languageHint, !hint.isEmpty, model != "ink-2" {
            items.append(URLQueryItem(name: "language_hint", value: hint))
        }
        items.append(URLQueryItem(name: "cartesia_version", value: token.version))
        items.append(URLQueryItem(name: "access_token", value: token.token))
        components.queryItems = items
        return components.url
    }

    static func sttWebSocketURL(
        token: RemoteVoiceToken,
        language: String = "en",
        minVolume: Double = 0.02,
        maxSilenceDurationSecs: Double = 0.75
    ) -> URL? {
        var components = URLComponents()
        components.scheme = "wss"
        components.host = "api.cartesia.ai"
        components.path = "/stt/websocket"
        components.queryItems = [
            URLQueryItem(name: "model", value: token.sttModel),
            URLQueryItem(name: "cartesia_version", value: token.version),
            URLQueryItem(name: "access_token", value: token.token),
            URLQueryItem(name: "encoding", value: "pcm_s16le"),
            URLQueryItem(name: "sample_rate", value: String(token.sttSampleRate)),
            URLQueryItem(name: "language", value: language),
            URLQueryItem(name: "min_volume", value: String(minVolume)),
            URLQueryItem(name: "max_silence_duration_secs", value: String(maxSilenceDurationSecs))
        ]
        return components.url
    }
}

// MARK: - Cartesia Managed Agent Wire Protocol (Port of packages/agents-web/src/protocol.ts)

struct CartesiaAgentToolCall: Equatable, Sendable {
    let toolCallId: String
    let toolName: String
    let parameters: [String: String]
    let rawParametersJSON: String
    let expectsResponse: Bool
}

struct CartesiaAgentToolResult: Equatable, Sendable {
    let result: String
    var isError: Bool = false
    var errorType: String? = nil
}

enum CartesiaAgentServerEvent: Equatable, Sendable {
    case sessionReady(callId: String, agentId: String, inputFormat: String?)
    case audioOutput(pcmData: Data)
    case audioOutputClear
    case turnStarted(turn: Int, role: String)
    case turnOutputTextDelta(turn: Int, text: String)
    case turnEnded(turn: Int, role: String, text: String, interrupted: Bool)
    case clientToolCall(CartesiaAgentToolCall)
    case error(code: String, message: String, fatal: Bool)

    static func parse(text: String) -> CartesiaAgentServerEvent? {
        guard let data = text.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = json["type"] as? String else {
            return nil
        }
        switch type {
        case "session_ready":
            let callId = (json["call_id"] as? String) ?? ""
            let agentId = (json["agent_id"] as? String) ?? ""
            let audio = json["audio"] as? [String: Any]
            let inputFormat = audio?["input_format"] as? String
            return .sessionReady(callId: callId, agentId: agentId, inputFormat: inputFormat)
        case "audio_output":
            guard let base64 = json["audio"] as? String,
                  let pcm = Data(base64Encoded: base64),
                  !pcm.isEmpty else {
                return nil
            }
            return .audioOutput(pcmData: pcm)
        case "audio_output_clear":
            return .audioOutputClear
        case "turn_started":
            let turn = (json["turn"] as? Int) ?? 0
            let role = (json["role"] as? String) ?? "assistant"
            return .turnStarted(turn: turn, role: role)
        case "turn_output_text_delta":
            let turn = (json["turn"] as? Int) ?? 0
            let delta = (json["text"] as? String) ?? ""
            return .turnOutputTextDelta(turn: turn, text: delta)
        case "turn_ended":
            let turn = (json["turn"] as? Int) ?? 0
            let role = (json["role"] as? String) ?? "assistant"
            let text = (json["text"] as? String) ?? ""
            let interrupted = (json["interrupted"] as? Bool) ?? false
            return .turnEnded(turn: turn, role: role, text: text, interrupted: interrupted)
        case "client_tool_call":
            let toolCallId = (json["tool_call_id"] as? String) ?? ""
            let toolName = (json["tool_name"] as? String) ?? ""
            let expectsResponse = (json["expects_response"] as? Bool) ?? true
            let rawParams = (json["parameters"] as? [String: Any]) ?? [:]
            var stringParams: [String: String] = [:]
            for (k, v) in rawParams {
                if let s = v as? String {
                    stringParams[k] = s
                } else if let n = v as? NSNumber {
                    stringParams[k] = n.stringValue
                } else if let b = v as? Bool {
                    stringParams[k] = b ? "true" : "false"
                }
            }
            let rawJSON: String
            if JSONSerialization.isValidJSONObject(rawParams),
               let encoded = try? JSONSerialization.data(withJSONObject: rawParams),
               let str = String(data: encoded, encoding: .utf8) {
                rawJSON = str
            } else {
                rawJSON = "{}"
            }
            return .clientToolCall(
                CartesiaAgentToolCall(
                    toolCallId: toolCallId,
                    toolName: toolName,
                    parameters: stringParams,
                    rawParametersJSON: rawJSON,
                    expectsResponse: expectsResponse
                )
            )
        case "error":
            let code = (json["code"] as? String) ?? "server_error"
            let message = (json["message"] as? String) ?? "Voice session error."
            let fatal = (json["fatal"] as? Bool) ?? false
            return .error(code: code, message: message, fatal: fatal)
        default:
            return nil
        }
    }
}

enum CartesiaAgentClientFrame {
    static let maxToolResultBytes = 4096
    static let maxErrorTypeBytes = 256

    static func truncateUTF8(_ string: String, maxBytes: Int) -> String {
        let utf8 = Array(string.utf8)
        if utf8.count <= maxBytes { return string }
        var end = maxBytes
        while end > 0 && (utf8[end] & 0xC0) == 0x80 {
            end -= 1
        }
        return String(decoding: utf8[..<end], as: UTF8.self)
    }

    static func sessionCreate(inputFormat: String, outputDelivery: String = "as_available") -> String? {
        encode([
            "type": "session_create",
            "audio": [
                "input_format": inputFormat,
                "output_delivery": outputDelivery
            ]
        ])
    }

    static func audioInput(pcmData: Data) -> String? {
        encode([
            "type": "audio_input",
            "audio": pcmData.base64EncodedString()
        ])
    }

    static func clientToolResult(toolCallId: String, result: CartesiaAgentToolResult) -> String? {
        var payload: [String: Any] = [
            "type": "client_tool_result",
            "tool_call_id": toolCallId,
            "result": truncateUTF8(result.result, maxBytes: maxToolResultBytes)
        ]
        if result.isError {
            payload["is_error"] = true
            if let errorType = result.errorType, !errorType.isEmpty {
                payload["error_type"] = truncateUTF8(errorType, maxBytes: maxErrorTypeBytes)
            }
        }
        return encode(payload)
    }

    private static func encode(_ object: [String: Any]) -> String? {
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object) else {
            return nil
        }
        return String(data: data, encoding: .utf8)
    }
}

// MARK: - Wire Protocol Parsers

enum CartesiaSTTEvent: Equatable, Sendable {
    // ink-2 /stt/turns/websocket events
    case connected(requestId: String?)
    case turnStart(turnId: String?)
    case turnUpdate(turnId: String?, transcript: String)
    case turnEagerEnd(turnId: String?, transcript: String)
    case turnResume(turnId: String?)
    case turnEnd(turnId: String?, transcript: String)

    // ink-whisper /stt/websocket events (dictation)
    case transcript(text: String, isFinal: Bool)
    case flushDone
    case done
    case error(String)

    static func parse(text: String) -> CartesiaSTTEvent? {
        guard let data = text.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = json["type"] as? String else {
            return nil
        }
        let turnId = json["turn_id"] as? String
        switch type {
        case "connected":
            return .connected(requestId: json["request_id"] as? String)
        case "turn.start":
            return .turnStart(turnId: turnId)
        case "turn.update":
            return .turnUpdate(turnId: turnId, transcript: (json["transcript"] as? String) ?? "")
        case "turn.eager_end":
            return .turnEagerEnd(turnId: turnId, transcript: (json["transcript"] as? String) ?? "")
        case "turn.resume":
            return .turnResume(turnId: turnId)
        case "turn.end":
            return .turnEnd(turnId: turnId, transcript: (json["transcript"] as? String) ?? "")
        case "transcript":
            let transcript = (json["text"] as? String) ?? ""
            let isFinal = (json["is_final"] as? Bool) ?? false
            return .transcript(text: transcript, isFinal: isFinal)
        case "flush_done":
            return .flushDone
        case "done":
            return .done
        case "error":
            let message = (json["message"] as? String)
                ?? (json["error"] as? String)
                ?? "Speech-to-text error."
            return .error(message)
        default:
            return nil
        }
    }
}

enum CartesiaTTSEvent: Equatable, Sendable {
    case chunk(contextId: String?, pcmData: Data)
    case done(contextId: String?)
    case error(String)

    static func parse(text: String) -> CartesiaTTSEvent? {
        guard let data = text.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = json["type"] as? String else {
            return nil
        }
        let contextId = json["context_id"] as? String
        switch type {
        case "chunk":
            guard let base64 = json["data"] as? String,
                  let pcm = Data(base64Encoded: base64),
                  !pcm.isEmpty else {
                return nil
            }
            return .chunk(contextId: contextId, pcmData: pcm)
        case "done":
            return .done(contextId: contextId)
        case "error":
            let message = (json["error"] as? String)
                ?? (json["message"] as? String)
                ?? "Text-to-speech error."
            return .error(message)
        default:
            return nil
        }
    }
}

// MARK: - Speech Text Sanitizer & Streaming Chunker

enum VoiceTextSanitizer {
    static func sanitizeForSpeech(_ raw: String) -> String {
        var text = raw

        // Replace fenced code blocks with a brief pause
        text = text.replacingOccurrences(
            of: #"```[\s\S]*?```"#,
            with: " ",
            options: .regularExpression
        )
        // Markdown links [label](url) -> label
        text = text.replacingOccurrences(
            of: #"\[([^\]]+)\]\([^)]+\)"#,
            with: "$1",
            options: .regularExpression
        )
        // Bare URLs
        text = text.replacingOccurrences(
            of: #"https?://\S+"#,
            with: "",
            options: .regularExpression
        )
        // Inline backticks and formatting tokens
        text = text.replacingOccurrences(of: "`", with: "")
        text = text.replacingOccurrences(of: "**", with: "")
        text = text.replacingOccurrences(of: "__", with: "")
        text = text.replacingOccurrences(
            of: #"(?m)^\s{0,3}#{1,6}\s+"#,
            with: "",
            options: .regularExpression
        )
        text = text.replacingOccurrences(
            of: #"(?m)^\s*[-*•>]\s+"#,
            with: "",
            options: .regularExpression
        )
        text = text.replacingOccurrences(of: "*", with: "")
        text = text.replacingOccurrences(
            of: #"\s+"#,
            with: " ",
            options: .regularExpression
        )
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - Semantic Echo Filter (Full-Duplex Hands-Free)

enum VoiceEchoFilter {
    private static let interruptCueWords: Set<String> = [
        "stop", "wait", "hold", "hey", "no", "cancel", "pause", "actually", "excuse"
    ]

    static func normalizeTokens(_ text: String) -> [String] {
        let lower = text.lowercased()
            .replacingOccurrences(of: "’", with: "")
            .replacingOccurrences(of: "'", with: "")
        let cleaned = lower.unicodeScalars.map { scalar -> Character in
            CharacterSet.alphanumerics.contains(scalar) ? Character(scalar) : " "
        }
        return String(cleaned)
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)
    }

    static func isLikelyEcho(transcript: String, recentSpokenText: String) -> Bool {
        let heard = normalizeTokens(transcript)
        let spoken = normalizeTokens(recentSpokenText)
        guard !heard.isEmpty, !spoken.isEmpty else { return false }

        let heardJoined = heard.joined(separator: " ")
        let spokenJoined = spoken.joined(separator: " ")
        if spokenJoined.contains(heardJoined) {
            return true
        }

        let spokenSet = Set(spoken)
        let overlapCount = heard.reduce(0) { $0 + (spokenSet.contains($1) ? 1 : 0) }
        let overlapRatio = Double(overlapCount) / Double(heard.count)
        return overlapRatio >= 0.65
    }

    static func shouldTriggerBargeIn(
        transcript: String,
        isFinal: Bool,
        recentSpokenText: String
    ) -> Bool {
        if isLikelyEcho(transcript: transcript, recentSpokenText: recentSpokenText) {
            return false
        }
        let tokens = normalizeTokens(transcript)
        guard !tokens.isEmpty else { return false }
        if isFinal || tokens.count >= 2 {
            return true
        }
        return interruptCueWords.contains(tokens[0])
    }
}

struct VoiceSpeechChunker: Sendable {
    private var buffer = ""
    private let softClauseThreshold = 70

    mutating func append(_ delta: String) -> [String] {
        guard !delta.isEmpty else { return [] }
        buffer += delta

        var chunks: [String] = []
        while let splitIdx = findSplitIndex(in: buffer) {
            let head = String(buffer[..<splitIdx])
            let tail = String(buffer[splitIdx...])
            let cleaned = VoiceTextSanitizer.sanitizeForSpeech(head)
            if !cleaned.isEmpty {
                chunks.append(cleaned)
            }
            buffer = tail.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return chunks
    }

    mutating func flush() -> String? {
        defer { buffer = "" }
        let cleaned = VoiceTextSanitizer.sanitizeForSpeech(buffer)
        return cleaned.isEmpty ? nil : cleaned
    }

    mutating func reset() {
        buffer = ""
    }

    private func findSplitIndex(in text: String) -> String.Index? {
        // Don't split while inside an unclosed fenced code block
        let fenceCount = text.components(separatedBy: "```").count - 1
        if fenceCount % 2 == 1 {
            return nil
        }

        // 1. Prefer sentence boundary followed by whitespace or newline
        var idx = text.startIndex
        while idx < text.endIndex {
            let ch = text[idx]
            let next = text.index(after: idx)
            if (ch == "." || ch == "!" || ch == "?" || ch == "\n"),
               next < text.endIndex,
               text[next].isWhitespace {
                let prefixLen = text.distance(from: text.startIndex, to: next)
                if ch == "\n" || prefixLen >= 12 {
                    return next
                }
            }
            idx = next
        }

        // 2. Fallback: split at clause punctuation once buffer gets long
        if text.count >= softClauseThreshold {
            var lastClause: String.Index?
            var cursor = text.startIndex
            while cursor < text.endIndex {
                let ch = text[cursor]
                let next = text.index(after: cursor)
                if (ch == "," || ch == ";" || ch == ":" || ch == "—"),
                   next < text.endIndex,
                   text[next].isWhitespace {
                    lastClause = next
                }
                cursor = next
            }
            if let lastClause {
                return lastClause
            }
        }

        return nil
    }
}

// MARK: - Pure-Swift Cartesia Web PCM Pipeline (Port of packages/agents-web/src/audio/pcm.ts)

struct CartesiaPCMResampler: Sendable {
    let inRate: Double
    let outRate: Double
    private let ratio: Double
    private var buf: [Float] = []
    private var pos: Double = 0

    init(inRate: Double, outRate: Double) {
        let safeIn = inRate > 0 ? inRate : outRate
        let safeOut = outRate > 0 ? outRate : 16_000
        self.inRate = safeIn
        self.outRate = safeOut
        self.ratio = safeIn / safeOut
    }

    mutating func process(_ input: [Float]) -> [Float] {
        guard !input.isEmpty else { return [] }
        if inRate == outRate { return input }

        buf.append(contentsOf: input)
        var out: [Float] = []
        let eps = 1e-9

        if ratio > 1.0 {
            out.reserveCapacity(Int(Double(buf.count) / ratio) + 1)
            while pos + ratio <= Double(buf.count) + eps {
                let start = pos
                let end = start + ratio
                var sum: Double = 0
                var weight: Double = 0
                let kStart = max(0, Int(floor(start)))
                let kEnd = min(buf.count, Int(ceil(end - eps)))
                if kStart < kEnd {
                    for k in kStart..<kEnd {
                        let w = min(Double(k + 1), end) - max(Double(k), start)
                        if w <= 0 { continue }
                        sum += Double(buf[k]) * w
                        weight += w
                    }
                }
                out.append(weight > 0 ? Float(sum / weight) : 0)
                pos = end
            }
        } else {
            out.reserveCapacity(Int(Double(buf.count) / ratio) + 1)
            while Int(floor(pos)) + 1 < buf.count {
                let i = Int(floor(pos))
                let frac = Float(pos - Double(i))
                out.append(buf[i] * (1 - frac) + buf[i + 1] * frac)
                pos += ratio
            }
        }

        let drop = Int(floor(pos + eps))
        if drop > 0 {
            if drop >= buf.count {
                buf.removeAll(keepingCapacity: true)
            } else {
                buf.removeFirst(drop)
            }
            pos -= Double(drop)
        }
        return out
    }

    mutating func reset() {
        buf.removeAll(keepingCapacity: true)
        pos = 0
    }

    static func floatToInt16(_ samples: [Float]) -> [Int16] {
        var out = [Int16](repeating: 0, count: samples.count)
        for i in 0..<samples.count {
            var s = samples[i]
            if s.isNaN { s = 0 }
            if s > 1 { s = 1 } else if s < -1 { s = -1 }
            let scaled = s < 0 ? (Double(s) * 32768.0).rounded() : (Double(s) * 32767.0).rounded()
            out[i] = Int16(max(Double(Int16.min), min(Double(Int16.max), scaled)))
        }
        return out
    }

    static func int16ToLittleEndianData(_ samples: [Int16]) -> Data {
        guard !samples.isEmpty else { return Data() }
        var data = Data(capacity: samples.count * 2)
        for sample in samples {
            var le = sample.littleEndian
            withUnsafeBytes(of: &le) { data.append(contentsOf: $0) }
        }
        return data
    }
}

struct CartesiaPCMChunker: Sendable {
    let bytesPerChunk: Int
    private var pending = Data()

    init(sampleRate: Int, chunkMs: Int = 40) {
        let clampedMs = max(20, min(100, chunkMs))
        let samples = max(1, Int((Double(sampleRate) * Double(clampedMs) / 1000.0).rounded()))
        self.bytesPerChunk = samples * 2
    }

    mutating func push(_ pcmData: Data) -> [Data] {
        guard !pcmData.isEmpty else { return [] }
        pending.append(pcmData)
        var chunks: [Data] = []
        while pending.count >= bytesPerChunk {
            chunks.append(Data(pending.prefix(bytesPerChunk)))
            pending.removeFirst(bytesPerChunk)
        }
        return chunks
    }

    mutating func flush() -> Data? {
        guard !pending.isEmpty else { return nil }
        let rest = pending
        pending.removeAll(keepingCapacity: false)
        return rest
    }

    mutating func reset() {
        pending.removeAll(keepingCapacity: true)
    }
}

struct CartesiaPCMCarryDecoder: Sendable {
    private var carry: UInt8?

    mutating func decode(_ incoming: Data) -> Data {
        guard !incoming.isEmpty else { return Data() }
        var bytes: Data
        if let carry {
            bytes = Data(capacity: incoming.count + 1)
            bytes.append(carry)
            bytes.append(incoming)
            self.carry = nil
        } else {
            bytes = incoming
        }
        if bytes.count % 2 == 1 {
            self.carry = bytes.last
            bytes.removeLast()
        }
        return bytes
    }

    mutating func reset() {
        carry = nil
    }
}

// MARK: - PCM Conversion Helpers

enum CartesiaPCMConverter {
    static func normalizedRMS(pcm16Data data: Data) -> Double {
        let sampleCount = data.count / 2
        guard sampleCount > 0 else { return 0 }
        var sumSquares: Double = 0
        data.withUnsafeBytes { raw in
            guard let ptr = raw.bindMemory(to: Int16.self).baseAddress else { return }
            for i in 0..<sampleCount {
                let sample = Double(Int16(littleEndian: ptr[i])) / Double(Int16.max)
                sumSquares += sample * sample
            }
        }
        let rms = sqrt(sumSquares / Double(sampleCount))
        // Scale conversational speech RMS (~0.01 - 0.18) smoothly into 0...1
        return min(1.0, max(0.0, rms * 6.5))
    }

    static func pcm16DataToFloatBuffer(_ data: Data, sampleRate: Double = 24_000) -> AVAudioPCMBuffer? {
        let frameCount = AVAudioFrameCount(data.count / 2)
        guard frameCount > 0,
              let format = AVAudioFormat(
                  commonFormat: .pcmFormatFloat32,
                  sampleRate: sampleRate,
                  channels: 1,
                  interleaved: false
              ),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
              let channel = buffer.floatChannelData?[0] else {
            return nil
        }

        buffer.frameLength = frameCount
        let scale = 1.0 / 32768.0
        data.withUnsafeBytes { raw in
            guard let ptr = raw.bindMemory(to: Int16.self).baseAddress else { return }
            for i in 0..<Int(frameCount) {
                channel[i] = Float(Double(Int16(littleEndian: ptr[i])) * scale)
            }
        }
        return buffer
    }
}

// MARK: - Thread-Safe Audio Tap State (Channel-0 Extraction, Zero AVAudioConverter)

final class MicTapState: @unchecked Sendable {
    private struct PipelineState {
        var isMuted = false
        var currentInRate: Double = 0
        var resampler: CartesiaPCMResampler
        var chunker: CartesiaPCMChunker
    }

    let targetSampleRate: Double
    let chunkMs: Int
    private let lock: OSAllocatedUnfairLock<PipelineState>

    init(targetSampleRate: Double = 16_000, chunkMs: Int = 40) {
        self.targetSampleRate = targetSampleRate
        self.chunkMs = chunkMs
        self.lock = OSAllocatedUnfairLock(
            initialState: PipelineState(
                isMuted: false,
                currentInRate: targetSampleRate,
                resampler: CartesiaPCMResampler(inRate: targetSampleRate, outRate: targetSampleRate),
                chunker: CartesiaPCMChunker(sampleRate: Int(targetSampleRate), chunkMs: chunkMs)
            )
        )
    }

    func setMuted(_ muted: Bool) {
        lock.withLock { state in
            let wasMuted = state.isMuted
            state.isMuted = muted
            if muted && !wasMuted {
                state.resampler.reset()
                state.chunker.reset()
            }
        }
    }

    var isMuted: Bool {
        lock.withLock { $0.isMuted }
    }

    func clearBufferedAudio() {
        lock.withLock { state in
            state.resampler.reset()
            state.chunker.reset()
        }
    }

    func process(
        buffer: AVAudioPCMBuffer,
        onPCMChunk: @Sendable (Data) -> Void,
        onLevel: @Sendable (Double) -> Void
    ) {
        let frameCount = Int(buffer.frameLength)
        guard frameCount > 0 else { return }

        let inRate = buffer.format.sampleRate > 0 ? buffer.format.sampleRate : targetSampleRate
        let muted = isMuted

        // Extract mono channel 0 regardless of hardware VPIO channel count (1ch, 2ch, 3ch, 9ch, ...)
        let monoSamples: [Float]
        if muted {
            monoSamples = [Float](repeating: 0, count: frameCount)
        } else if let floatPtr = buffer.floatChannelData?[0] {
            if buffer.format.isInterleaved && buffer.format.channelCount > 1 {
                let stride = Int(buffer.format.channelCount)
                var out = [Float](repeating: 0, count: frameCount)
                for i in 0..<frameCount {
                    out[i] = floatPtr[i * stride]
                }
                monoSamples = out
            } else {
                monoSamples = Array(UnsafeBufferPointer(start: floatPtr, count: frameCount))
            }
        } else if let int16Ptr = buffer.int16ChannelData?[0] {
            let stride = buffer.format.isInterleaved ? max(1, Int(buffer.format.channelCount)) : 1
            var out = [Float](repeating: 0, count: frameCount)
            for i in 0..<frameCount {
                out[i] = Float(int16Ptr[i * stride]) / 32768.0
            }
            monoSamples = out
        } else {
            return
        }

        let (chunks, level): ([Data], Double) = lock.withLock { state in
            if state.currentInRate != inRate {
                state.currentInRate = inRate
                state.resampler = CartesiaPCMResampler(inRate: inRate, outRate: targetSampleRate)
            }
            let resampled = state.resampler.process(monoSamples)
            guard !resampled.isEmpty else { return ([], 0) }
            let int16 = CartesiaPCMResampler.floatToInt16(resampled)
            let pcmData = CartesiaPCMResampler.int16ToLittleEndianData(int16)
            let rms = muted ? 0.0 : CartesiaPCMConverter.normalizedRMS(pcm16Data: pcmData)
            let outChunks = state.chunker.push(pcmData)
            return (outChunks, rms)
        }

        onLevel(level)
        for chunk in chunks {
            onPCMChunk(chunk)
        }
    }

    func flushRemaining() -> Data? {
        lock.withLock { state in
            state.chunker.flush()
        }
    }
}

// MARK: - Nonisolated Audio Bridge (Prevents Swift 6 @MainActor Traps on CoreAudio Threads)

enum CartesiaAudioBridge {
    static func installMicTap(
        on inputNode: AVAudioInputNode,
        format: AVAudioFormat?,
        tapState: MicTapState,
        onPCMChunk: @escaping @Sendable (Data) -> Void,
        onLevel: @escaping @Sendable (Double) -> Void
    ) {
        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            tapState.process(
                buffer: buffer,
                onPCMChunk: onPCMChunk,
                onLevel: onLevel
            )
        }
    }

    static func schedulePlaybackBuffer(
        _ buffer: AVAudioPCMBuffer,
        on playerNode: AVAudioPlayerNode,
        onCompleted: @escaping @Sendable () -> Void
    ) {
        playerNode.scheduleBuffer(buffer) {
            onCompleted()
        }
    }

    static func makeSendableChunkHandler(
        manager: CartesiaVoiceManager,
        generation: UInt64
    ) -> @Sendable (Data) -> Void {
        { [weak manager] chunk in
            Task { @MainActor in
                manager?.handleMicPCMChunk(chunk, generation: generation)
            }
        }
    }

    static func makeSendableLevelHandler(
        manager: CartesiaVoiceManager,
        generation: UInt64
    ) -> @Sendable (Double) -> Void {
        { [weak manager] level in
            Task { @MainActor in
                manager?.handleMicLevel(level, generation: generation)
            }
        }
    }

    static func makeSendablePlaybackDoneHandler(
        manager: CartesiaVoiceManager,
        sessionGeneration: UInt64,
        playbackGeneration: UInt64
    ) -> @Sendable () -> Void {
        { [weak manager] in
            Task { @MainActor in
                manager?.handlePlaybackBufferCompleted(
                    sessionGeneration: sessionGeneration,
                    playbackGeneration: playbackGeneration
                )
            }
        }
    }
}

// MARK: - Live Cartesia Voice Manager (ink-2 Turns STT + Sonic TTS + Dictation ink-whisper)

@Observable
@MainActor
final class CartesiaVoiceManager {
    private(set) var isListening = false
    private(set) var isSpeaking = false
    private(set) var isAgentSessionReady = false
    private(set) var activeSpeaker: String = "none"
    private(set) var micLevel: Double = 0
    private(set) var liveTranscript = ""
    private(set) var lastError: String?

    @ObservationIgnored var onFinalUtterance: ((String) -> Void)?
    @ObservationIgnored var onInterimTranscript: ((String) -> Void)?
    @ObservationIgnored var onBargeIn: (() -> Void)?
    @ObservationIgnored var onClientToolCall: ((CartesiaAgentToolCall) async -> CartesiaAgentToolResult)?
    @ObservationIgnored var onSessionEnded: (() -> Void)?

    @ObservationIgnored private var currentToken: RemoteVoiceToken?
    @ObservationIgnored private var currentAgentSession: RemoteVoiceSession?
    @ObservationIgnored private var isAgentMode = false
    @ObservationIgnored private var agentTask: URLSessionWebSocketTask?
    @ObservationIgnored private var agentReceiveTask: Task<Void, Never>?
    @ObservationIgnored private var agentReadyContinuation: CheckedContinuation<Void, Error>?
    @ObservationIgnored private var answeredToolCallIds: Set<String> = []
    @ObservationIgnored private var assistantCaptionBuffer = ""
    @ObservationIgnored private var activeUserTurns: Set<Int> = []
    @ObservationIgnored private var tokenProvider: (@Sendable () async throws -> RemoteVoiceToken)?
    @ObservationIgnored private var tokenFetchedAt: Date = .distantPast
    @ObservationIgnored private var audioEngine: AVAudioEngine?
    @ObservationIgnored private var playerNode: AVAudioPlayerNode?
    @ObservationIgnored private var micTapState: MicTapState?
    @ObservationIgnored private var sttTask: URLSessionWebSocketTask?
    @ObservationIgnored private var ttsTask: URLSessionWebSocketTask?
    @ObservationIgnored private var sttReceiveTask: Task<Void, Never>?
    @ObservationIgnored private var ttsReceiveTask: Task<Void, Never>?
    @ObservationIgnored private var sttReconnectTask: Task<Void, Never>?
    @ObservationIgnored private var ttsReconnectTask: Task<Void, Never>?
    @ObservationIgnored private var routeObserver: NSObjectProtocol?
    @ObservationIgnored private var interruptionObserver: NSObjectProtocol?

    @ObservationIgnored private var activeSpeechContextId: String?
    @ObservationIgnored private var hasOpenedActiveContext = false
    @ObservationIgnored private var activeContextServerDone = false
    @ObservationIgnored private var cancelledContextIds: Set<String> = []
    @ObservationIgnored private var cancelledContextOrder: [String] = []
    @ObservationIgnored private var pcmCarryDecoder = CartesiaPCMCarryDecoder()
    @ObservationIgnored private var speechChunker = VoiceSpeechChunker()
    @ObservationIgnored private var pendingAudioBuffers = 0
    @ObservationIgnored private var playbackGeneration: UInt64 = 0
    @ObservationIgnored private var isAssistantResponding = false

    @ObservationIgnored private var activeUserTurnId: String?
    @ObservationIgnored private var bargeInTriggeredForTurnId: String?

    @ObservationIgnored private var echoWindowUntil: Date = .distantPast
    @ObservationIgnored private var recentSpokenText = ""
    @ObservationIgnored private let maxRecentSpokenChars = 800
    @ObservationIgnored private let echoTailWindow: TimeInterval = 1.4
    @ObservationIgnored private let interruptTailWindow: TimeInterval = 1.0

    @ObservationIgnored private var isMuted = false
    @ObservationIgnored private var isCallMode = false
    @ObservationIgnored private var sessionGeneration: UInt64 = 0
    @ObservationIgnored private var sttReconnectAttempt = 0
    @ObservationIgnored private var ttsReconnectAttempt = 0
    @ObservationIgnored private let reconnectBackoffsMs: [Int] = [350, 800, 1500, 2500, 4000]
    @ObservationIgnored private let transientReconnectMessage = "Reconnecting voice…"

    @ObservationIgnored private var pendingDictationFinalContinuation: CheckedContinuation<String, Never>?
    @ObservationIgnored private var accumulatedDictation = ""
    @ObservationIgnored private let urlSession: URLSession

    nonisolated static func isBenignTTSError(_ message: String) -> Bool {
        let lower = message.lowercased()
        return lower.contains("context id does not exist")
            || lower.contains("context not found")
            || lower.contains("context already closed")
    }

    nonisolated static func shouldIgnoreCallTranscript(
        isSpeaking: Bool,
        now: Date,
        echoGuardUntil: Date
    ) -> Bool {
        isSpeaking || now < echoGuardUntil
    }

    init(session: URLSession? = nil) {
        if let session {
            self.urlSession = session
        } else {
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 20
            self.urlSession = URLSession(configuration: config)
        }
    }

    // MARK: - Public Lifecycle

    func startAgentCall(session: RemoteVoiceSession) async throws {
        stopAll()
        isCallMode = true
        isAgentMode = true
        currentAgentSession = session
        lastError = nil
        liveTranscript = ""
        assistantCaptionBuffer = ""
        activeSpeaker = "none"

        let granted = await requestMicrophonePermission()
        guard granted else {
            let msg = "Microphone access is required for voice calls. Enable it in Settings."
            lastError = msg
            throw NSError(domain: "CartesiaVoice", code: 1, userInfo: [NSLocalizedDescriptionKey: msg])
        }

        let gen = sessionGeneration
        try configureAudioSession(forCall: true)
        installAudioSessionObservers(generation: gen)
        try startAudioEngine(
            enablePlayback: true,
            inputSampleRate: Double(session.sampleRate),
            outputSampleRate: Double(session.sampleRate),
            chunkMs: 40,
            generation: gen
        )
        try await openAgentSocket(session: session, generation: gen)
        isListening = true
    }

    func startCall(token: RemoteVoiceToken) async throws {
        try await startCall(tokenProvider: { token })
    }

    func startCall(tokenProvider: @escaping @Sendable () async throws -> RemoteVoiceToken) async throws {
        stopAll()
        isCallMode = true
        self.tokenProvider = tokenProvider
        lastError = nil
        liveTranscript = ""

        let granted = await requestMicrophonePermission()
        guard granted else {
            let msg = "Microphone access is required for voice calls. Enable it in Settings."
            lastError = msg
            throw NSError(domain: "CartesiaVoice", code: 1, userInfo: [NSLocalizedDescriptionKey: msg])
        }

        let token = try await tokenProvider()
        currentToken = token
        tokenFetchedAt = Date()

        let gen = sessionGeneration
        try configureAudioSession(forCall: true)
        installAudioSessionObservers(generation: gen)
        try startAudioEngine(
            enablePlayback: true,
            inputSampleRate: Double(token.sttSampleRate),
            outputSampleRate: Double(token.ttsSampleRate),
            chunkMs: 40,
            generation: gen
        )
        try openSTTTurnsSocket(token: token, generation: gen)
        try openTTSSocket(token: token, generation: gen)
        isListening = true
    }

    func startDictation(token: RemoteVoiceToken) async throws {
        stopAll()
        isCallMode = false
        currentToken = token
        tokenFetchedAt = Date()
        lastError = nil
        liveTranscript = ""
        accumulatedDictation = ""

        let granted = await requestMicrophonePermission()
        guard granted else {
            let msg = "Microphone access is required for voice dictation."
            lastError = msg
            throw NSError(domain: "CartesiaVoice", code: 1, userInfo: [NSLocalizedDescriptionKey: msg])
        }

        let gen = sessionGeneration
        try configureAudioSession(forCall: false)
        try startAudioEngine(
            enablePlayback: false,
            inputSampleRate: Double(token.sttSampleRate),
            outputSampleRate: Double(token.ttsSampleRate),
            chunkMs: 40,
            generation: gen
        )
        try openSTTSocket(token: token, generation: gen)
        isListening = true
    }

    func finishDictation() async -> String {
        guard isListening, !isCallMode else {
            stopAll()
            return ""
        }
        if let remaining = micTapState?.flushRemaining(), let sttTask {
            sttTask.send(.data(remaining)) { _ in }
        }
        removeMicTap()
        isListening = false
        micLevel = 0

        if let sttTask {
            sttTask.send(.string("finalize")) { _ in }
            sttTask.send(.string("done")) { _ in }
            let finalText = await withCheckedContinuation { (continuation: CheckedContinuation<String, Never>) in
                self.pendingDictationFinalContinuation = continuation
                Task { @MainActor [weak self] in
                    try? await Task.sleep(for: .milliseconds(1600))
                    guard let self, let cont = self.pendingDictationFinalContinuation else { return }
                    self.pendingDictationFinalContinuation = nil
                    cont.resume(returning: self.accumulatedDictation.trimmingCharacters(in: .whitespacesAndNewlines))
                }
            }
            stopAll()
            return finalText
        }

        let text = accumulatedDictation.trimmingCharacters(in: .whitespacesAndNewlines)
        stopAll()
        return text
    }

    func setMuted(_ muted: Bool) {
        isMuted = muted
        micTapState?.setMuted(muted)
        if muted {
            micLevel = 0
        }
    }

    func setAssistantResponding(_ responding: Bool) {
        isAssistantResponding = responding
    }

    // MARK: - Streaming Speech Output (Sonic TTS)

    func acceptTTSChunk(contextId: String?, pcmData: Data) -> Bool {
        guard !pcmData.isEmpty else { return false }
        guard let active = activeSpeechContextId else { return false }
        if let contextId {
            if cancelledContextIds.contains(contextId) || contextId != active {
                return false
            }
        }
        return true
    }

    func beginSpeechTurn() {
        guard isCallMode, currentToken != nil else { return }
        interruptSpeech(preserveEchoTail: false)
        speechChunker.reset()
        pcmCarryDecoder.reset()
        liveTranscript = ""
        echoWindowUntil = Date().addingTimeInterval(echoTailWindow)
        activeSpeechContextId = UUID().uuidString
        hasOpenedActiveContext = false
        activeContextServerDone = false
        if ttsTask == nil {
            scheduleTTSReconnect(generation: sessionGeneration)
        }
    }

    func speakDelta(_ delta: String) {
        guard isCallMode, !delta.isEmpty else { return }
        if activeSpeechContextId == nil {
            activeSpeechContextId = UUID().uuidString
            hasOpenedActiveContext = false
            activeContextServerDone = false
        }
        let chunks = speechChunker.append(delta)
        for chunk in chunks {
            sendTTSChunk(chunk, isFinal: false)
        }
    }

    func finishSpeechTurn() {
        guard isCallMode else { return }
        guard let contextId = activeSpeechContextId else { return }
        if let tail = speechChunker.flush() {
            sendTTSChunk(tail, isFinal: false)
        }
        guard hasOpenedActiveContext && !activeContextServerDone else { return }
        sendTTSJSON([
            "model_id": currentToken?.ttsModel ?? "sonic-3",
            "transcript": "",
            "voice": ["mode": "id", "id": currentToken?.defaultVoiceId ?? "47c38ca4-5f35-497b-b1a3-415245fb35e1"],
            "language": "en",
            "context_id": contextId,
            "output_format": [
                "container": "raw",
                "encoding": "pcm_s16le",
                "sample_rate": currentToken?.ttsSampleRate ?? 24_000
            ],
            "continue": false
        ])
    }

    func speakCompleteText(_ text: String) {
        guard isCallMode else { return }
        let cleaned = VoiceTextSanitizer.sanitizeForSpeech(text)
        guard !cleaned.isEmpty else { return }
        beginSpeechTurn()
        sendTTSChunk(cleaned, isFinal: true)
    }

    func interruptSpeech(preserveEchoTail: Bool = true) {
        if isAgentMode {
            clearAgentPlayback()
            return
        }
        playbackGeneration &+= 1
        pcmCarryDecoder.reset()
        speechChunker.reset()

        if preserveEchoTail && !recentSpokenText.isEmpty {
            echoWindowUntil = Date().addingTimeInterval(interruptTailWindow)
        } else {
            echoWindowUntil = .distantPast
            recentSpokenText = ""
        }

        if let contextId = activeSpeechContextId {
            let shouldCancelServer = hasOpenedActiveContext && !activeContextServerDone
            activeSpeechContextId = nil
            hasOpenedActiveContext = false
            activeContextServerDone = false
            markContextCancelled(contextId)
            if shouldCancelServer {
                sendTTSJSON([
                    "context_id": contextId,
                    "cancel": true
                ])
            }
        }

        pendingAudioBuffers = 0
        isSpeaking = false
        if let playerNode {
            playerNode.stop()
            if audioEngine?.isRunning == true {
                playerNode.play()
            }
        }
    }

    func clearAgentPlayback() {
        playbackGeneration &+= 1
        pcmCarryDecoder.reset()
        pendingAudioBuffers = 0
        isSpeaking = false
        assistantCaptionBuffer = ""
        if isAgentMode {
            liveTranscript = ""
        }
        if let playerNode {
            playerNode.stop()
            if audioEngine?.isRunning == true {
                playerNode.play()
            }
        }
        updateActiveSpeaker()
    }

    private func updateActiveSpeaker() {
        let who: String
        if !activeUserTurns.isEmpty {
            who = "user"
        } else if isSpeaking {
            who = "agent"
        } else {
            who = "none"
        }
        if activeSpeaker != who {
            activeSpeaker = who
        }
    }

    func stopAll() {
        let wasCallMode = isCallMode
        let wasAgentMode = isAgentMode
        sessionGeneration &+= 1
        playbackGeneration &+= 1
        echoWindowUntil = .distantPast
        recentSpokenText = ""
        isCallMode = false
        isAgentMode = false
        isAgentSessionReady = false
        isListening = false
        isSpeaking = false
        isAssistantResponding = false
        activeSpeaker = "none"
        micLevel = 0
        liveTranscript = ""
        assistantCaptionBuffer = ""
        activeUserTurns.removeAll()
        answeredToolCallIds.removeAll()
        pendingAudioBuffers = 0
        activeSpeechContextId = nil
        hasOpenedActiveContext = false
        activeContextServerDone = false
        activeUserTurnId = nil
        bargeInTriggeredForTurnId = nil
        cancelledContextIds.removeAll()
        cancelledContextOrder.removeAll()
        pcmCarryDecoder.reset()
        speechChunker.reset()
        currentToken = nil
        currentAgentSession = nil
        tokenProvider = nil
        sttReconnectAttempt = 0
        ttsReconnectAttempt = 0

        removeAudioSessionObservers()

        if let cont = agentReadyContinuation {
            agentReadyContinuation = nil
            cont.resume(throwing: CancellationError())
        }

        if let cont = pendingDictationFinalContinuation {
            pendingDictationFinalContinuation = nil
            cont.resume(returning: accumulatedDictation.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        agentReceiveTask?.cancel()
        agentReceiveTask = nil
        if let agentTask {
            self.agentTask = nil
            agentTask.cancel(with: .normalClosure, reason: nil)
        }

        sttReconnectTask?.cancel()
        sttReconnectTask = nil
        ttsReconnectTask?.cancel()
        ttsReconnectTask = nil
        sttReceiveTask?.cancel()
        sttReceiveTask = nil
        ttsReceiveTask?.cancel()
        ttsReceiveTask = nil

        if let sttTask {
            self.sttTask = nil
            let closeFrame = (wasCallMode && !wasAgentMode) ? #"{"type":"close"}"# : "done"
            sttTask.send(.string(closeFrame)) { _ in }
            sttTask.cancel(with: .normalClosure, reason: nil)
        }
        if let ttsTask {
            self.ttsTask = nil
            ttsTask.cancel(with: .normalClosure, reason: nil)
        }

        removeMicTap()
        playerNode?.stop()
        audioEngine?.stop()
        playerNode = nil
        audioEngine = nil
        micTapState = nil

        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: - Testing / State Helpers

    func handleAgentEventForTesting(_ event: CartesiaAgentServerEvent, sampleRate: Double = 24_000) {
        isAgentMode = true
        isCallMode = true
        handleAgentEvent(event, sampleRate: sampleRate, generation: sessionGeneration)
    }

    func handleSTTEventForTesting(_ event: CartesiaSTTEvent) {
        handleSTTEvent(event)
    }

    func handleTTSEventForTesting(_ event: CartesiaTTSEvent) {
        handleTTSEvent(event, sampleRate: Double(currentToken?.ttsSampleRate ?? 24_000), generation: sessionGeneration)
    }

    func prepareSpeechContextForTesting(
        _ contextId: String,
        recentText: String = "",
        opened: Bool = true,
        serverDone: Bool = false
    ) {
        isCallMode = true
        activeSpeechContextId = contextId
        hasOpenedActiveContext = opened
        activeContextServerDone = serverDone
        if !recentText.isEmpty {
            recordRecentSpokenText(recentText)
        }
        isSpeaking = true
        pendingAudioBuffers = 1
    }

    var shouldSendCancelForActiveContext: Bool {
        activeSpeechContextId != nil && hasOpenedActiveContext && !activeContextServerDone
    }

    var currentPlaybackGeneration: UInt64 { playbackGeneration }
    var currentPendingAudioBuffers: Int { pendingAudioBuffers }
    var currentActiveSpeechContextId: String? { activeSpeechContextId }

    private func markContextCancelled(_ contextId: String) {
        if cancelledContextIds.insert(contextId).inserted {
            cancelledContextOrder.append(contextId)
            if cancelledContextOrder.count > 32 {
                let evicted = cancelledContextOrder.removeFirst()
                cancelledContextIds.remove(evicted)
            }
        }
    }

    // MARK: - Audio Setup & Recovery

    private func requestMicrophonePermission() async -> Bool {
        if #available(iOS 17.0, *) {
            return await AVAudioApplication.requestRecordPermission()
        } else {
            return await withCheckedContinuation { continuation in
                AVAudioSession.sharedInstance().requestRecordPermission { granted in
                    continuation.resume(returning: granted)
                }
            }
        }
    }

    private func configureAudioSession(forCall: Bool) throws {
        let session = AVAudioSession.sharedInstance()
        if forCall {
            try session.setCategory(
                .playAndRecord,
                mode: .voiceChat,
                options: [.defaultToSpeaker, .allowBluetoothHFP]
            )
            try? session.setPreferredIOBufferDuration(0.02)
        } else {
            try session.setCategory(
                .record,
                mode: .measurement,
                options: [.allowBluetoothHFP]
            )
        }
        try session.setActive(true)
    }

    private func ensureSpeakerOutputIfNeeded() {
        let session = AVAudioSession.sharedInstance()
        let outputs = session.currentRoute.outputs
        let hasExternalOutput = outputs.contains { desc in
            switch desc.portType {
            case .bluetoothHFP, .bluetoothA2DP, .bluetoothLE, .headphones, .usbAudio, .airPlay:
                return true
            default:
                return false
            }
        }
        let isReceiver = outputs.contains { $0.portType == .builtInReceiver }
        if isReceiver && !hasExternalOutput {
            try? session.overrideOutputAudioPort(.speaker)
        }
    }

    private func startAudioEngine(
        enablePlayback: Bool,
        inputSampleRate: Double,
        outputSampleRate: Double,
        chunkMs: Int,
        generation: UInt64
    ) throws {
        let engine = AVAudioEngine()
        let inputNode = engine.inputNode
        let outputNode = engine.outputNode

        if enablePlayback {
            let player = AVAudioPlayerNode()
            engine.attach(player)
            if let playbackFormat = AVAudioFormat(
                commonFormat: .pcmFormatFloat32,
                sampleRate: outputSampleRate,
                channels: 1,
                interleaved: false
            ) {
                engine.connect(player, to: engine.mainMixerNode, format: playbackFormat)
            }
            engine.connect(engine.mainMixerNode, to: outputNode, format: nil)
            self.playerNode = player

            // Enable symmetric hardware Acoustic Echo Cancellation (VoiceProcessingIO) while stopped
            try? inputNode.setVoiceProcessingEnabled(true)
            inputNode.isVoiceProcessingBypassed = false
            inputNode.isVoiceProcessingAGCEnabled = true
            try? outputNode.setVoiceProcessingEnabled(true)
            engine.mainMixerNode.outputVolume = 0.85
        }

        let inputFormat = inputNode.outputFormat(forBus: 0)
        voiceLogger.info("Audio input format: sampleRate=\(inputFormat.sampleRate, privacy: .public) channels=\(inputFormat.channelCount, privacy: .public) interleaved=\(inputFormat.isInterleaved, privacy: .public)")

        guard inputFormat.sampleRate > 0 else {
            let msg = "No active microphone input is available on this device."
            lastError = msg
            throw NSError(domain: "CartesiaVoice", code: 2, userInfo: [NSLocalizedDescriptionKey: msg])
        }

        let tapState = MicTapState(
            targetSampleRate: inputSampleRate,
            chunkMs: chunkMs
        )
        tapState.setMuted(isMuted)
        self.micTapState = tapState

        let onPCMChunk = CartesiaAudioBridge.makeSendableChunkHandler(manager: self, generation: generation)
        let onLevel = CartesiaAudioBridge.makeSendableLevelHandler(manager: self, generation: generation)

        // Passing format: nil lets AVAudioEngine supply its native post-VPIO format cleanly;
        // MicTapState extracts channel 0 and resamples in pure Swift.
        CartesiaAudioBridge.installMicTap(
            on: inputNode,
            format: nil,
            tapState: tapState,
            onPCMChunk: onPCMChunk,
            onLevel: onLevel
        )

        engine.prepare()
        try engine.start()
        playerNode?.play()
        self.audioEngine = engine

        if enablePlayback {
            ensureSpeakerOutputIfNeeded()
        }
    }

    private func restartAudioEngineIfStopped() {
        guard isCallMode, let engine = audioEngine, !engine.isRunning else { return }
        do {
            try AVAudioSession.sharedInstance().setActive(true)
            engine.prepare()
            try engine.start()
            playerNode?.play()
            ensureSpeakerOutputIfNeeded()
        } catch {
            voiceLogger.error("Failed to restart audio engine: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func installAudioSessionObservers(generation: UInt64) {
        removeAudioSessionObservers()
        routeObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.sessionGeneration == generation, self.isCallMode else { return }
                self.ensureSpeakerOutputIfNeeded()
                self.restartAudioEngineIfStopped()
            }
        }

        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: AVAudioSession.sharedInstance(),
            queue: .main
        ) { [weak self] notification in
            let typeRaw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let type = typeRaw.flatMap(AVAudioSession.InterruptionType.init(rawValue:))
            Task { @MainActor in
                guard let self, self.sessionGeneration == generation, self.isCallMode else { return }
                if type == .ended {
                    self.restartAudioEngineIfStopped()
                }
            }
        }
    }

    private func removeAudioSessionObservers() {
        if let routeObserver {
            NotificationCenter.default.removeObserver(routeObserver)
            self.routeObserver = nil
        }
        if let interruptionObserver {
            NotificationCenter.default.removeObserver(interruptionObserver)
            self.interruptionObserver = nil
        }
    }

    private func removeMicTap() {
        audioEngine?.inputNode.removeTap(onBus: 0)
    }

    // MARK: - Managed Agent Session WebSocket

    private func openAgentSocket(session: RemoteVoiceSession, generation: UInt64) async throws {
        guard let url = CartesiaVoiceURLBuilder.agentSessionWebSocketURL(session: session) else {
            throw NSError(domain: "CartesiaVoice", code: 7, userInfo: [NSLocalizedDescriptionKey: "Invalid voice session URL."])
        }
        let task = urlSession.webSocketTask(with: url)
        self.agentTask = task
        task.resume()

        let sampleRate = Double(session.sampleRate)
        agentReceiveTask?.cancel()
        agentReceiveTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                do {
                    let message = try await task.receive()
                    guard self.sessionGeneration == generation else { return }
                    if case .string(let text) = message,
                       let event = CartesiaAgentServerEvent.parse(text: text) {
                        self.handleAgentEvent(event, sampleRate: sampleRate, generation: generation)
                    }
                } catch {
                    guard self.sessionGeneration == generation, self.isAgentMode else { return }
                    self.agentTask = nil
                    self.isAgentSessionReady = false
                    if let cont = self.agentReadyContinuation {
                        self.agentReadyContinuation = nil
                        cont.resume(throwing: error)
                    } else {
                        self.onSessionEnded?()
                    }
                    return
                }
            }
        }

        if let createFrame = CartesiaAgentClientFrame.sessionCreate(
            inputFormat: session.inputFormat,
            outputDelivery: "as_available"
        ) {
            try await task.send(.string(createFrame))
        }

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            self.agentReadyContinuation = continuation
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .seconds(15))
                guard let self, self.sessionGeneration == generation, let cont = self.agentReadyContinuation else { return }
                self.agentReadyContinuation = nil
                cont.resume(
                    throwing: NSError(
                        domain: "CartesiaVoice",
                        code: 8,
                        userInfo: [NSLocalizedDescriptionKey: "Voice companion timed out connecting."]
                    )
                )
            }
        }
    }

    private func handleAgentEvent(_ event: CartesiaAgentServerEvent, sampleRate: Double, generation: UInt64) {
        switch event {
        case .sessionReady:
            isAgentSessionReady = true
            if lastError != nil {
                lastError = nil
            }
            if let cont = agentReadyContinuation {
                agentReadyContinuation = nil
                cont.resume(returning: ())
            }

        case .audioOutput(let pcmData):
            if lastError != nil {
                lastError = nil
            }
            scheduleAudioChunk(pcmData, sampleRate: sampleRate, generation: generation)
            updateActiveSpeaker()

        case .audioOutputClear:
            clearAgentPlayback()

        case .turnStarted(let turn, let role):
            if role == "user" {
                activeUserTurns.insert(turn)
                assistantCaptionBuffer = ""
            } else {
                assistantCaptionBuffer = ""
            }
            updateActiveSpeaker()

        case .turnOutputTextDelta(_, let text):
            guard !text.isEmpty else { return }
            assistantCaptionBuffer += text
            liveTranscript = assistantCaptionBuffer.trimmingCharacters(in: .whitespacesAndNewlines)

        case .turnEnded(let turn, let role, _, _):
            if role == "user" {
                activeUserTurns.remove(turn)
            } else if !isSpeaking {
                assistantCaptionBuffer = ""
                liveTranscript = ""
            }
            updateActiveSpeaker()

        case .clientToolCall(let call):
            guard !call.toolCallId.isEmpty,
                  answeredToolCallIds.insert(call.toolCallId).inserted else {
                return
            }
            Task { @MainActor [weak self] in
                guard let self, self.sessionGeneration == generation, self.isAgentMode else { return }
                let handler = self.onClientToolCall
                let result: CartesiaAgentToolResult
                if let handler {
                    result = await handler(call)
                } else {
                    result = CartesiaAgentToolResult(
                        result: #"{"error":"handler_unavailable"}"#,
                        isError: true,
                        errorType: "HandlerUnavailable"
                    )
                }
                guard call.expectsResponse,
                      self.sessionGeneration == generation,
                      self.isAgentMode,
                      let frame = CartesiaAgentClientFrame.clientToolResult(
                          toolCallId: call.toolCallId,
                          result: result
                      ) else {
                    return
                }
                self.agentTask?.send(.string(frame)) { _ in }
            }

        case .error(_, let message, let fatal):
            if fatal, let cont = agentReadyContinuation {
                agentReadyContinuation = nil
                cont.resume(
                    throwing: NSError(
                        domain: "CartesiaVoice",
                        code: 9,
                        userInfo: [NSLocalizedDescriptionKey: message]
                    )
                )
            }
            lastError = message
            if fatal {
                onSessionEnded?()
            }
        }
    }

    // MARK: - Token Refresh & Cartesia WebSockets

    private func resolveFreshToken(forceRefresh: Bool = false) async throws -> RemoteVoiceToken {
        if !forceRefresh, let current = currentToken {
            let maxAge = Double(max(60, current.expiresIn - 45))
            if Date().timeIntervalSince(tokenFetchedAt) < maxAge {
                return current
            }
        }
        guard let provider = tokenProvider else {
            if let current = currentToken { return current }
            throw NSError(domain: "CartesiaVoice", code: 6, userInfo: [NSLocalizedDescriptionKey: "Voice token unavailable."])
        }
        let fresh = try await provider()
        currentToken = fresh
        tokenFetchedAt = Date()
        return fresh
    }

    private func openSTTTurnsSocket(token: RemoteVoiceToken, generation: UInt64) throws {
        guard let url = CartesiaVoiceURLBuilder.sttTurnsWebSocketURL(token: token) else {
            throw NSError(domain: "CartesiaVoice", code: 4, userInfo: [NSLocalizedDescriptionKey: "Invalid STT turns socket URL."])
        }
        let task = urlSession.webSocketTask(with: url)
        self.sttTask = task
        task.resume()

        sttReceiveTask?.cancel()
        sttReceiveTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                do {
                    let message = try await task.receive()
                    guard self.sessionGeneration == generation else { return }
                    if case .string(let text) = message, let event = CartesiaSTTEvent.parse(text: text) {
                        self.handleSTTEvent(event)
                    }
                } catch {
                    guard self.sessionGeneration == generation, self.isCallMode else { return }
                    self.sttTask = nil
                    self.scheduleSTTReconnect(generation: generation)
                    return
                }
            }
        }
    }

    private func scheduleSTTReconnect(generation: UInt64) {
        guard isCallMode, sessionGeneration == generation, sttReconnectTask == nil else { return }
        sttReconnectTask = Task { [weak self] in
            guard let self else { return }
            defer { self.sttReconnectTask = nil }
            while !Task.isCancelled, self.isCallMode, self.sessionGeneration == generation {
                guard self.sttReconnectAttempt < self.reconnectBackoffsMs.count else {
                    self.lastError = "Voice connection lost. Tap phone to reconnect."
                    return
                }
                let delayMs = self.reconnectBackoffsMs[self.sttReconnectAttempt]
                self.sttReconnectAttempt += 1
                if self.lastError == nil || self.lastError == self.transientReconnectMessage {
                    self.lastError = self.transientReconnectMessage
                }
                try? await Task.sleep(for: .milliseconds(delayMs))
                guard !Task.isCancelled, self.isCallMode, self.sessionGeneration == generation else { return }
                do {
                    let fresh = try await self.resolveFreshToken(forceRefresh: self.sttReconnectAttempt > 1)
                    try self.openSTTTurnsSocket(token: fresh, generation: generation)
                    return
                } catch {
                    voiceLogger.error("STT reconnect attempt failed: \(error.localizedDescription, privacy: .public)")
                }
            }
        }
    }

    private func openSTTSocket(token: RemoteVoiceToken, generation: UInt64) throws {
        guard let url = CartesiaVoiceURLBuilder.sttWebSocketURL(token: token) else {
            throw NSError(domain: "CartesiaVoice", code: 4, userInfo: [NSLocalizedDescriptionKey: "Invalid STT socket URL."])
        }
        let task = urlSession.webSocketTask(with: url)
        self.sttTask = task
        task.resume()

        sttReceiveTask?.cancel()
        sttReceiveTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                do {
                    let message = try await task.receive()
                    guard self.sessionGeneration == generation else { return }
                    if case .string(let text) = message, let event = CartesiaSTTEvent.parse(text: text) {
                        self.handleSTTEvent(event)
                    }
                } catch {
                    guard self.sessionGeneration == generation else { return }
                    if let cont = self.pendingDictationFinalContinuation {
                        self.pendingDictationFinalContinuation = nil
                        cont.resume(returning: self.accumulatedDictation.trimmingCharacters(in: .whitespacesAndNewlines))
                    }
                    return
                }
            }
        }
    }

    private func openTTSSocket(token: RemoteVoiceToken, generation: UInt64) throws {
        guard let url = CartesiaVoiceURLBuilder.ttsWebSocketURL(token: token) else {
            throw NSError(domain: "CartesiaVoice", code: 5, userInfo: [NSLocalizedDescriptionKey: "Invalid TTS socket URL."])
        }
        let task = urlSession.webSocketTask(with: url)
        self.ttsTask = task
        self.ttsReconnectAttempt = 0
        task.resume()

        ttsReceiveTask?.cancel()
        ttsReceiveTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                do {
                    let message = try await task.receive()
                    guard self.sessionGeneration == generation else { return }
                    switch message {
                    case .string(let text):
                        if let event = CartesiaTTSEvent.parse(text: text) {
                            self.handleTTSEvent(event, sampleRate: Double(token.ttsSampleRate), generation: generation)
                        }
                    case .data(let pcm):
                        if self.activeSpeechContextId != nil {
                            self.scheduleAudioChunk(pcm, sampleRate: Double(token.ttsSampleRate), generation: generation)
                        }
                    @unknown default:
                        break
                    }
                } catch {
                    guard self.sessionGeneration == generation, self.isCallMode else { return }
                    self.ttsTask = nil
                    self.scheduleTTSReconnect(generation: generation)
                    return
                }
            }
        }
    }

    private func scheduleTTSReconnect(generation: UInt64) {
        guard isCallMode, sessionGeneration == generation, ttsReconnectTask == nil else { return }
        ttsReconnectTask = Task { [weak self] in
            guard let self else { return }
            defer { self.ttsReconnectTask = nil }
            while !Task.isCancelled, self.isCallMode, self.sessionGeneration == generation {
                guard self.ttsReconnectAttempt < self.reconnectBackoffsMs.count else {
                    self.lastError = "Voice playback disconnected. Tap phone to reconnect."
                    return
                }
                let delayMs = self.reconnectBackoffsMs[self.ttsReconnectAttempt]
                self.ttsReconnectAttempt += 1
                try? await Task.sleep(for: .milliseconds(delayMs))
                guard !Task.isCancelled, self.isCallMode, self.sessionGeneration == generation else { return }
                do {
                    let fresh = try await self.resolveFreshToken(forceRefresh: self.ttsReconnectAttempt > 1)
                    try self.openTTSSocket(token: fresh, generation: generation)
                    return
                } catch {
                    voiceLogger.error("TTS reconnect attempt failed: \(error.localizedDescription, privacy: .public)")
                }
            }
        }
    }

    // MARK: - Event Handling

    private func handleSTTEvent(_ event: CartesiaSTTEvent) {
        switch event {
        case .connected:
            sttReconnectAttempt = 0
            if lastError == transientReconnectMessage {
                lastError = nil
            }

        case .turnStart(let turnId):
            activeUserTurnId = turnId

        case .turnUpdate(let turnId, let transcript),
             .turnEagerEnd(let turnId, let transcript):
            guard isCallMode else { return }
            guard !isMuted else {
                liveTranscript = ""
                return
            }
            let trimmed = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return }

            let inEchoWindow = isSpeaking || Date() < echoWindowUntil
            if inEchoWindow && VoiceEchoFilter.isLikelyEcho(
                transcript: trimmed,
                recentSpokenText: recentSpokenText
            ) {
                return
            }

            let turnKey = turnId ?? activeUserTurnId ?? "__anon__"
            if isSpeaking
                && !isMuted
                && bargeInTriggeredForTurnId != turnKey
                && VoiceEchoFilter.shouldTriggerBargeIn(
                    transcript: trimmed,
                    isFinal: false,
                    recentSpokenText: recentSpokenText
                ) {
                bargeInTriggeredForTurnId = turnKey
                interruptSpeech(preserveEchoTail: true)
                onBargeIn?()
            }

            if lastError != nil {
                lastError = nil
            }
            liveTranscript = trimmed
            onInterimTranscript?(trimmed)

        case .turnResume:
            break

        case .turnEnd(_, let transcript):
            guard isCallMode else { return }
            defer {
                bargeInTriggeredForTurnId = nil
                activeUserTurnId = nil
            }
            guard !isMuted else {
                liveTranscript = ""
                return
            }
            let trimmed = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                liveTranscript = ""
                return
            }

            let inEchoWindow = isSpeaking || Date() < echoWindowUntil
            if inEchoWindow && VoiceEchoFilter.isLikelyEcho(
                transcript: trimmed,
                recentSpokenText: recentSpokenText
            ) {
                liveTranscript = ""
                return
            }

            if isSpeaking
                && !isMuted
                && VoiceEchoFilter.shouldTriggerBargeIn(
                    transcript: trimmed,
                    isFinal: true,
                    recentSpokenText: recentSpokenText
                ) {
                interruptSpeech(preserveEchoTail: true)
                onBargeIn?()
            }

            if lastError != nil {
                lastError = nil
            }
            liveTranscript = ""
            onFinalUtterance?(trimmed)

        case .transcript(let text, let isFinal):
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if isCallMode {
                let inEchoWindow = isSpeaking || Date() < echoWindowUntil
                if inEchoWindow && VoiceEchoFilter.isLikelyEcho(
                    transcript: trimmed,
                    recentSpokenText: recentSpokenText
                ) {
                    return
                }
                if isSpeaking && !isMuted && VoiceEchoFilter.shouldTriggerBargeIn(
                    transcript: trimmed,
                    isFinal: isFinal,
                    recentSpokenText: recentSpokenText
                ) {
                    interruptSpeech(preserveEchoTail: true)
                    onBargeIn?()
                }
                liveTranscript = trimmed
                if !trimmed.isEmpty {
                    onInterimTranscript?(trimmed)
                }
                if isFinal && !trimmed.isEmpty {
                    liveTranscript = ""
                    onFinalUtterance?(trimmed)
                }
            } else {
                if isFinal {
                    if !trimmed.isEmpty {
                        accumulatedDictation = accumulatedDictation.isEmpty
                            ? trimmed
                            : "\(accumulatedDictation) \(trimmed)"
                    }
                    liveTranscript = accumulatedDictation
                    onInterimTranscript?(accumulatedDictation)
                } else {
                    let combined = accumulatedDictation.isEmpty
                        ? trimmed
                        : (trimmed.isEmpty ? accumulatedDictation : "\(accumulatedDictation) \(trimmed)")
                    liveTranscript = combined
                    onInterimTranscript?(combined)
                }
            }

        case .flushDone, .done:
            if let cont = pendingDictationFinalContinuation {
                pendingDictationFinalContinuation = nil
                cont.resume(returning: accumulatedDictation.trimmingCharacters(in: .whitespacesAndNewlines))
            }

        case .error(let message):
            lastError = message
        }
    }

    private func handleTTSEvent(_ event: CartesiaTTSEvent, sampleRate: Double, generation: UInt64) {
        switch event {
        case .chunk(let contextId, let pcmData):
            guard acceptTTSChunk(contextId: contextId, pcmData: pcmData) else { return }
            if lastError != nil {
                lastError = nil
            }
            scheduleAudioChunk(pcmData, sampleRate: sampleRate, generation: generation)
        case .done(let contextId):
            if contextId == nil || contextId == activeSpeechContextId {
                activeContextServerDone = true
            }
        case .error(let message):
            if Self.isBenignTTSError(message) {
                return
            }
            lastError = message
        }
    }

    fileprivate func handleMicPCMChunk(_ chunk: Data, generation: UInt64) {
        guard sessionGeneration == generation else { return }
        if isAgentMode {
            guard isAgentSessionReady,
                  let frame = CartesiaAgentClientFrame.audioInput(pcmData: chunk) else {
                return
            }
            agentTask?.send(.string(frame)) { _ in }
            return
        }
        sttTask?.send(.data(chunk)) { _ in }
    }

    fileprivate func handleMicLevel(_ level: Double, generation: UInt64) {
        guard sessionGeneration == generation else { return }
        micLevel = micLevel * 0.55 + level * 0.45
    }

    func handlePlaybackBufferCompleted(sessionGeneration: UInt64, playbackGeneration: UInt64) {
        guard self.sessionGeneration == sessionGeneration,
              self.playbackGeneration == playbackGeneration else {
            return
        }
        pendingAudioBuffers = max(0, pendingAudioBuffers - 1)
        if pendingAudioBuffers == 0 {
            isSpeaking = false
            echoWindowUntil = Date().addingTimeInterval(echoTailWindow)
            if isAgentMode {
                updateActiveSpeaker()
                if activeUserTurns.isEmpty {
                    assistantCaptionBuffer = ""
                    liveTranscript = ""
                }
            }
        }
    }

    private func scheduleAudioChunk(_ pcmData: Data, sampleRate: Double, generation: UInt64) {
        let alignedPCM = pcmCarryDecoder.decode(pcmData)
        guard !alignedPCM.isEmpty,
              let playerNode,
              let buffer = CartesiaPCMConverter.pcm16DataToFloatBuffer(alignedPCM, sampleRate: sampleRate) else {
            return
        }
        echoWindowUntil = Date().addingTimeInterval(echoTailWindow)
        let pbGen = playbackGeneration
        pendingAudioBuffers += 1
        isSpeaking = true
        let onCompleted = CartesiaAudioBridge.makeSendablePlaybackDoneHandler(
            manager: self,
            sessionGeneration: generation,
            playbackGeneration: pbGen
        )
        CartesiaAudioBridge.schedulePlaybackBuffer(buffer, on: playerNode, onCompleted: onCompleted)
        if audioEngine?.isRunning == true, !playerNode.isPlaying {
            playerNode.play()
        }
    }

    private func sendTTSChunk(_ transcript: String, isFinal: Bool) {
        guard let contextId = activeSpeechContextId else { return }
        hasOpenedActiveContext = true
        activeContextServerDone = false
        recordRecentSpokenText(transcript)
        sendTTSJSON([
            "model_id": currentToken?.ttsModel ?? "sonic-3",
            "transcript": transcript,
            "voice": [
                "mode": "id",
                "id": currentToken?.defaultVoiceId ?? "47c38ca4-5f35-497b-b1a3-415245fb35e1"
            ],
            "language": "en",
            "context_id": contextId,
            "output_format": [
                "container": "raw",
                "encoding": "pcm_s16le",
                "sample_rate": currentToken?.ttsSampleRate ?? 24_000
            ],
            "continue": !isFinal
        ])
    }

    private func recordRecentSpokenText(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if recentSpokenText.isEmpty {
            recentSpokenText = trimmed
        } else {
            recentSpokenText += " " + trimmed
        }
        if recentSpokenText.count > maxRecentSpokenChars {
            recentSpokenText = String(recentSpokenText.suffix(maxRecentSpokenChars))
        }
    }

    private func sendTTSJSON(_ object: [String: Any]) {
        guard let ttsTask else {
            if isCallMode {
                scheduleTTSReconnect(generation: sessionGeneration)
            }
            return
        }
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object),
              let text = String(data: data, encoding: .utf8) else {
            return
        }
        ttsTask.send(.string(text)) { _ in }
    }
}
