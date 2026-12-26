import AVFoundation
import XCTest
@testable import ShoalBot

final class CartesiaVoiceTests: XCTestCase {
    private let sampleToken = RemoteVoiceToken(
        token: "cart_tok_123",
        expiresIn: 300,
        version: "2026-08-14",
        ttsModel: "sonic-3",
        sttModel: "ink-whisper",
        sttTurnsModel: "ink-2",
        defaultVoiceId: "47c38ca4-5f35-497b-b1a3-415245fb35e1",
        ttsSampleRate: 24_000,
        sttSampleRate: 16_000
    )

    func testVoiceURLBuilderProducesValidCartesiaEndpoints() {
        let ttsURL = CartesiaVoiceURLBuilder.ttsWebSocketURL(token: sampleToken)
        XCTAssertNotNil(ttsURL)
        let ttsComp = URLComponents(url: ttsURL!, resolvingAgainstBaseURL: false)
        XCTAssertEqual(ttsComp?.scheme, "wss")
        XCTAssertEqual(ttsComp?.host, "api.cartesia.ai")
        XCTAssertEqual(ttsComp?.path, "/tts/websocket")
        XCTAssertEqual(ttsComp?.queryItems?.first(where: { $0.name == "cartesia_version" })?.value, "2026-08-14")
        XCTAssertEqual(ttsComp?.queryItems?.first(where: { $0.name == "access_token" })?.value, "cart_tok_123")

        let sttURL = CartesiaVoiceURLBuilder.sttWebSocketURL(token: sampleToken)
        XCTAssertNotNil(sttURL)
        let sttComp = URLComponents(url: sttURL!, resolvingAgainstBaseURL: false)
        XCTAssertEqual(sttComp?.path, "/stt/websocket")
        XCTAssertEqual(sttComp?.queryItems?.first(where: { $0.name == "model" })?.value, "ink-whisper")
        XCTAssertEqual(sttComp?.queryItems?.first(where: { $0.name == "sample_rate" })?.value, "16000")
        XCTAssertEqual(sttComp?.queryItems?.first(where: { $0.name == "encoding" })?.value, "pcm_s16le")

        let previewToken = RemoteVoiceToken(
            token: "cart_tok_123",
            expiresIn: 300,
            version: "2026-08-14",
            ttsModel: "sonic-3",
            sttModel: "ink-whisper",
            sttTurnsModel: "ink-preview",
            defaultVoiceId: "47c38ca4-5f35-497b-b1a3-415245fb35e1",
            ttsSampleRate: 24_000,
            sttSampleRate: 16_000
        )
        let previewTurnsURL = CartesiaVoiceURLBuilder.sttTurnsWebSocketURL(token: previewToken)
        XCTAssertNotNil(previewTurnsURL)
        let previewComp = URLComponents(url: previewTurnsURL!, resolvingAgainstBaseURL: false)
        XCTAssertEqual(previewComp?.scheme, "wss")
        XCTAssertEqual(previewComp?.host, "api.cartesia.ai")
        XCTAssertEqual(previewComp?.path, "/stt/turns/websocket")
        XCTAssertEqual(previewComp?.queryItems?.first(where: { $0.name == "model" })?.value, "ink-preview")
        XCTAssertEqual(previewComp?.queryItems?.first(where: { $0.name == "encoding" })?.value, "pcm_s16le")
        XCTAssertEqual(previewComp?.queryItems?.first(where: { $0.name == "sample_rate" })?.value, "16000")
        XCTAssertEqual(previewComp?.queryItems?.first(where: { $0.name == "language_hint" })?.value, "en")
        XCTAssertEqual(previewComp?.queryItems?.first(where: { $0.name == "cartesia_version" })?.value, "2026-08-14")
        XCTAssertEqual(previewComp?.queryItems?.first(where: { $0.name == "access_token" })?.value, "cart_tok_123")

        // ink-2 rejects language_hint with HTTP 400, so it must be omitted when model == "ink-2"
        let turnsURL = CartesiaVoiceURLBuilder.sttTurnsWebSocketURL(token: sampleToken)
        XCTAssertNotNil(turnsURL)
        let turnsComp = URLComponents(url: turnsURL!, resolvingAgainstBaseURL: false)
        XCTAssertEqual(turnsComp?.scheme, "wss")
        XCTAssertEqual(turnsComp?.host, "api.cartesia.ai")
        XCTAssertEqual(turnsComp?.path, "/stt/turns/websocket")
        XCTAssertEqual(turnsComp?.queryItems?.first(where: { $0.name == "model" })?.value, "ink-2")
        XCTAssertEqual(turnsComp?.queryItems?.first(where: { $0.name == "encoding" })?.value, "pcm_s16le")
        XCTAssertEqual(turnsComp?.queryItems?.first(where: { $0.name == "sample_rate" })?.value, "16000")
        XCTAssertNil(turnsComp?.queryItems?.first(where: { $0.name == "language_hint" }))
        XCTAssertEqual(turnsComp?.queryItems?.first(where: { $0.name == "cartesia_version" })?.value, "2026-08-14")
        XCTAssertEqual(turnsComp?.queryItems?.first(where: { $0.name == "access_token" })?.value, "cart_tok_123")
    }

    func testSTTandTTSEventParsingIncludingInk2Turns() {
        XCTAssertEqual(
            CartesiaSTTEvent.parse(text: #"{"type":"connected","request_id":"req_1"}"#),
            .connected(requestId: "req_1")
        )
        XCTAssertEqual(
            CartesiaSTTEvent.parse(text: #"{"type":"turn.start","turn_id":"t1"}"#),
            .turnStart(turnId: "t1")
        )
        XCTAssertEqual(
            CartesiaSTTEvent.parse(text: #"{"type":"turn.update","turn_id":"t1","transcript":"Hey Shoal"}"#),
            .turnUpdate(turnId: "t1", transcript: "Hey Shoal")
        )
        XCTAssertEqual(
            CartesiaSTTEvent.parse(text: #"{"type":"turn.eager_end","turn_id":"t1","transcript":"Hey Shoal check"}"#),
            .turnEagerEnd(turnId: "t1", transcript: "Hey Shoal check")
        )
        XCTAssertEqual(
            CartesiaSTTEvent.parse(text: #"{"type":"turn.resume","turn_id":"t1"}"#),
            .turnResume(turnId: "t1")
        )
        XCTAssertEqual(
            CartesiaSTTEvent.parse(text: #"{"type":"turn.end","turn_id":"t1","transcript":"Hey Shoal check my mail"}"#),
            .turnEnd(turnId: "t1", transcript: "Hey Shoal check my mail")
        )

        XCTAssertEqual(
            CartesiaSTTEvent.parse(text: #"{"type":"transcript","text":"Hello world","is_final":true}"#),
            .transcript(text: "Hello world", isFinal: true)
        )
        XCTAssertEqual(
            CartesiaSTTEvent.parse(text: #"{"type":"flush_done"}"#),
            .flushDone
        )
        XCTAssertEqual(
            CartesiaSTTEvent.parse(text: #"{"type":"done"}"#),
            .done
        )
        XCTAssertEqual(
            CartesiaSTTEvent.parse(text: #"{"type":"error","message":"Bad audio"}"#),
            .error("Bad audio")
        )

        let rawPCM = Data([0x01, 0x02, 0x03, 0x04])
        let b64 = rawPCM.base64EncodedString()
        XCTAssertEqual(
            CartesiaTTSEvent.parse(text: #"{"type":"chunk","context_id":"c1","data":"\#(b64)"}"#),
            .chunk(contextId: "c1", pcmData: rawPCM)
        )
        XCTAssertEqual(
            CartesiaTTSEvent.parse(text: #"{"type":"done","context_id":"c1"}"#),
            .done(contextId: "c1")
        )
        XCTAssertEqual(
            CartesiaTTSEvent.parse(text: #"{"type":"error","error":"Invalid voice"}"#),
            .error("Invalid voice")
        )
    }

    func testVoiceTextSanitizerStripsMarkdownAndLinks() {
        let input = """
        ### Summary
        Check out [Shoal Docs](https://dev.useshoal.com/docs) and `config.json`.
        ```swift
        print("secret")
        ```
        - **Ready** to launch at https://example.com/path
        """
        let cleaned = VoiceTextSanitizer.sanitizeForSpeech(input)
        XCTAssertFalse(cleaned.contains("```"))
        XCTAssertFalse(cleaned.contains("https://"))
        XCTAssertFalse(cleaned.contains("**"))
        XCTAssertFalse(cleaned.contains("`"))
        XCTAssertTrue(cleaned.contains("Shoal Docs"))
        XCTAssertTrue(cleaned.contains("Ready to launch"))
    }

    func testSpeechChunkerStreamsOnSentenceBoundaries() {
        var chunker = VoiceSpeechChunker()
        let first = chunker.append("Hi Karthik, I checked ")
        XCTAssertTrue(first.isEmpty)

        let second = chunker.append("your LinkedIn profile. Let me know ")
        XCTAssertEqual(second, ["Hi Karthik, I checked your LinkedIn profile."])

        let tail = chunker.flush()
        XCTAssertEqual(tail, "Let me know")
        XCTAssertNil(chunker.flush())
    }

    func testPCMResamplerAnd40msChunker() {
        // 48 kHz -> 16 kHz DC check (ratio 3:1)
        var resampler48 = CartesiaPCMResampler(inRate: 48_000, outRate: 16_000)
        let dcInput = [Float](repeating: 0.4, count: 4800) // 100 ms
        let dcOut = resampler48.process(dcInput)
        XCTAssertEqual(dcOut.count, 1600)
        XCTAssertEqual(dcOut[500], 0.4, accuracy: 0.001)

        // 44.1 kHz -> 16 kHz sine wave accuracy & length
        var resampler44 = CartesiaPCMResampler(inRate: 44_100, outRate: 16_000)
        let count44 = 4410 // 100 ms
        let sineInput = (0..<count44).map { i -> Float in
            Float(sin(2.0 * .pi * 440.0 * Double(i) / 44_100.0) * 0.5)
        }
        let sineOut = resampler44.process(sineInput)
        XCTAssertEqual(sineOut.count, 1600, accuracy: 2)
        let peak = sineOut.map(abs).max() ?? 0
        XCTAssertGreaterThan(peak, 0.45)

        // 40 ms chunker @ 16 kHz = 640 samples = 1280 bytes
        var chunker = CartesiaPCMChunker(sampleRate: 16_000, chunkMs: 40)
        XCTAssertEqual(chunker.bytesPerChunk, 1280)
        let int16 = CartesiaPCMResampler.floatToInt16(dcOut)
        let data = CartesiaPCMResampler.int16ToLittleEndianData(int16)
        let chunks = chunker.push(data)
        XCTAssertEqual(chunks.count, 2)
        XCTAssertTrue(chunks.allSatisfy { $0.count == 1280 })
        let tail = chunker.flush()
        XCTAssertEqual(tail?.count, 640)
    }

    func testPCMCarryDecoderHandlesOddByteBoundariesAndReset() {
        var decoder = CartesiaPCMCarryDecoder()
        let first = decoder.decode(Data([0x11, 0x22, 0x33]))
        XCTAssertEqual(first, Data([0x11, 0x22]))

        let second = decoder.decode(Data([0x44, 0x55]))
        XCTAssertEqual(second, Data([0x33, 0x44]))

        decoder.reset()
        let afterReset = decoder.decode(Data([0xAA, 0xBB]))
        XCTAssertEqual(afterReset, Data([0xAA, 0xBB]))
    }

    func testPCM16ConversionProducesValidFloatBuffer() {
        let samples: [Int16] = [0, 16384, -16384, 32767]
        let pcm = samples.withUnsafeBytes { Data($0) }

        let buffer = CartesiaPCMConverter.pcm16DataToFloatBuffer(pcm, sampleRate: 24_000)
        XCTAssertNotNil(buffer)
        XCTAssertEqual(buffer?.frameLength, 4)
        XCTAssertEqual(buffer?.floatChannelData?[0][0] ?? -1, 0.0, accuracy: 0.001)
        XCTAssertEqual(buffer?.floatChannelData?[0][1] ?? -1, 0.5, accuracy: 0.001)
        XCTAssertEqual(buffer?.floatChannelData?[0][2] ?? -1, -0.5, accuracy: 0.001)
        XCTAssertGreaterThan(CartesiaPCMConverter.normalizedRMS(pcm16Data: pcm), 0.5)
    }

    @MainActor
    func testAudioBridgeHandlersAreSafeFromBackgroundQueue() async {
        let manager = CartesiaVoiceManager()
        let onChunk = CartesiaAudioBridge.makeSendableChunkHandler(manager: manager, generation: 0)
        let onLevel = CartesiaAudioBridge.makeSendableLevelHandler(manager: manager, generation: 0)
        let onDone = CartesiaAudioBridge.makeSendablePlaybackDoneHandler(
            manager: manager,
            sessionGeneration: 0,
            playbackGeneration: 0
        )

        let finished = expectation(description: "Background callbacks execute without actor isolation trap")
        DispatchQueue.global(qos: .userInteractive).async {
            onChunk(Data([0, 0, 0, 0]))
            onLevel(0.6)
            onDone()
            finished.fulfill()
        }

        await fulfillment(of: [finished], timeout: 2.0)
        try? await Task.sleep(for: .milliseconds(50))
        XCTAssertGreaterThan(manager.micLevel, 0.0)
    }

    func testEchoGuardIgnoresTranscriptsWhileSpeakingAndDuringCooldown() {
        let now = Date()
        let activeCooldown = now.addingTimeInterval(0.55)
        let expiredCooldown = now.addingTimeInterval(-0.05)

        XCTAssertTrue(
            CartesiaVoiceManager.shouldIgnoreCallTranscript(
                isSpeaking: true,
                now: now,
                echoGuardUntil: .distantPast
            )
        )
        XCTAssertTrue(
            CartesiaVoiceManager.shouldIgnoreCallTranscript(
                isSpeaking: false,
                now: now,
                echoGuardUntil: activeCooldown
            )
        )
        XCTAssertFalse(
            CartesiaVoiceManager.shouldIgnoreCallTranscript(
                isSpeaking: false,
                now: now,
                echoGuardUntil: expiredCooldown
            )
        )
    }

    func testMicTapStateHandlesMultiChannelVPIOBuffersAndMutedSilence() throws {
        for channelCount: AVAudioChannelCount in [3, 9] {
            let layout = try XCTUnwrap(AVAudioChannelLayout(layoutTag: kAudioChannelLayoutTag_DiscreteInOrder | channelCount))
            let format = AVAudioFormat(
                commonFormat: .pcmFormatFloat32,
                sampleRate: 48_000,
                interleaved: false,
                channelLayout: layout
            )
            let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4800))
            buffer.frameLength = 4800
            // Write tone only on channel 0; leave other VPIO channels zeroed
            if let ch0 = buffer.floatChannelData?[0] {
                for i in 0..<4800 {
                    ch0[i] = Float(sin(2.0 * .pi * 440.0 * Double(i) / 48_000.0) * 0.5)
                }
            }

            let tapState = MicTapState(targetSampleRate: 16_000, chunkMs: 40)
            final class Capture: @unchecked Sendable {
                var levels: [Double] = []
                var chunks: [Data] = []
            }
            let capture = Capture()
            tapState.process(
                buffer: buffer,
                onPCMChunk: { capture.chunks.append($0) },
                onLevel: { capture.levels.append($0) }
            )

            XCTAssertEqual(capture.chunks.count, 2, "Expected two 40ms chunks for \(channelCount)ch buffer")
            XCTAssertTrue(capture.chunks.allSatisfy { $0.count == 1280 })
            XCTAssertGreaterThan(capture.levels.first ?? 0, 0.2)
            XCTAssertGreaterThan(CartesiaPCMConverter.normalizedRMS(pcm16Data: capture.chunks[0]), 0.2)

            // Muted mode emits continuous silent 1280-byte chunks with level 0
            tapState.setMuted(true)
            let mutedCapture = Capture()
            tapState.process(
                buffer: buffer,
                onPCMChunk: { mutedCapture.chunks.append($0) },
                onLevel: { mutedCapture.levels.append($0) }
            )
            XCTAssertEqual(mutedCapture.levels, [0])
            XCTAssertFalse(mutedCapture.chunks.isEmpty)
            XCTAssertTrue(mutedCapture.chunks.allSatisfy { $0.count == 1280 && $0.allSatisfy { $0 == 0 } })
        }
    }

    func testVoiceEchoFilterRejectsRealLogEchoesAndAllowsNaturalBargeIn() {
        let spoken = """
        Loud and clear — I'm here. The LinkedIn feed watch is set up and running hourly. What do you need?
        Perfect — we're in sync. I'll ping you only when something important shows up in the feed. Anything else in the meantime?
        Talk soon.
        """

        XCTAssertTrue(
            VoiceEchoFilter.isLikelyEcho(
                transcript: "I'm here. The LinkedIn feed watch is set up and running hourly.",
                recentSpokenText: spoken
            )
        )
        XCTAssertTrue(
            VoiceEchoFilter.isLikelyEcho(
                transcript: "Perfect. We're in sync. I'll ping you only when something important shows up in the feed.",
                recentSpokenText: spoken
            )
        )
        XCTAssertTrue(
            VoiceEchoFilter.isLikelyEcho(
                transcript: "Talk soon.",
                recentSpokenText: spoken
            )
        )
        XCTAssertFalse(
            VoiceEchoFilter.shouldTriggerBargeIn(
                transcript: "I'm here. The LinkedIn feed watch",
                isFinal: false,
                recentSpokenText: spoken
            )
        )

        XCTAssertTrue(
            VoiceEchoFilter.shouldTriggerBargeIn(
                transcript: "Wait",
                isFinal: false,
                recentSpokenText: spoken
            )
        )
        XCTAssertTrue(
            VoiceEchoFilter.shouldTriggerBargeIn(
                transcript: "Stop",
                isFinal: false,
                recentSpokenText: spoken
            )
        )
        XCTAssertTrue(
            VoiceEchoFilter.shouldTriggerBargeIn(
                transcript: "Actually check my messages instead",
                isFinal: false,
                recentSpokenText: spoken
            )
        )

        XCTAssertFalse(
            VoiceEchoFilter.shouldTriggerBargeIn(
                transcript: "um",
                isFinal: false,
                recentSpokenText: spoken
            )
        )
        XCTAssertTrue(
            VoiceEchoFilter.shouldTriggerBargeIn(
                transcript: "hello",
                isFinal: true,
                recentSpokenText: spoken
            )
        )
    }

    @MainActor
    func testPlaybackGenerationAndCancelledContextsAndBargeIn() {
        let manager = CartesiaVoiceManager()
        let spoken = "Loud and clear — I'm here. The LinkedIn feed watch is running."
        manager.prepareSpeechContextForTesting("ctx-1", recentText: spoken)

        XCTAssertTrue(manager.acceptTTSChunk(contextId: "ctx-1", pcmData: Data([0, 1])))
        XCTAssertFalse(manager.acceptTTSChunk(contextId: "ctx-other", pcmData: Data([0, 1])))

        var bargeInCount = 0
        manager.onBargeIn = { bargeInCount += 1 }

        // Residual speaker echo must be ignored
        manager.handleSTTEventForTesting(.turnUpdate(turnId: "t1", transcript: "The LinkedIn feed watch is running"))
        XCTAssertEqual(bargeInCount, 0)
        XCTAssertTrue(manager.isSpeaking)
        XCTAssertEqual(manager.currentActiveSpeechContextId, "ctx-1")

        let genBefore = manager.currentPlaybackGeneration

        // Genuine user interruption triggers barge-in immediately
        manager.handleSTTEventForTesting(.turnUpdate(turnId: "t2", transcript: "Wait check my messages"))
        XCTAssertEqual(bargeInCount, 1)
        XCTAssertFalse(manager.isSpeaking)
        XCTAssertNil(manager.currentActiveSpeechContextId)
        XCTAssertGreaterThan(manager.currentPlaybackGeneration, genBefore)
        XCTAssertFalse(manager.acceptTTSChunk(contextId: "ctx-1", pcmData: Data([0, 1])))

        // Stale completion callback from old playback generation must not corrupt new state
        manager.prepareSpeechContextForTesting("ctx-2", recentText: "Checking messages now.")
        let genNew = manager.currentPlaybackGeneration
        manager.handlePlaybackBufferCompleted(sessionGeneration: 0, playbackGeneration: genBefore)
        XCTAssertEqual(manager.currentPendingAudioBuffers, 1)
        XCTAssertTrue(manager.isSpeaking)

        // Matching completion callback decrements cleanly
        manager.handlePlaybackBufferCompleted(sessionGeneration: 0, playbackGeneration: genNew)
        XCTAssertEqual(manager.currentPendingAudioBuffers, 0)
        XCTAssertFalse(manager.isSpeaking)
    }

    @MainActor
    func testChatViewModelHandleVoiceBargeInPreservesBackgroundTaskAndSilencesVoice() async {
        let vm = ChatViewModel(
            typingDelay: .seconds(5),
            streamDelay: .milliseconds(50)
        )
        vm.sendPrompt("Tell me a very long story")
        XCTAssertTrue(vm.isResponding)

        vm.voiceManager.prepareSpeechContextForTesting("ctx-barge", recentText: "Once upon a time")
        XCTAssertTrue(vm.voiceManager.isSpeaking)

        vm.handleVoiceBargeIn()
        XCTAssertFalse(vm.voiceManager.isSpeaking)
        // Background task stays alive so next utterance can steer it cleanly
        XCTAssertTrue(vm.isResponding)
        vm.stopResponding(cancelRemote: false)
        XCTAssertFalse(vm.isResponding)
    }

    @MainActor
    func testBenignContextNotFoundTTSErrorIsIgnoredAndDonePreventsDuplicateCancel() {
        let manager = CartesiaVoiceManager()

        // Unopened context should not attempt server cancel
        manager.prepareSpeechContextForTesting("ctx-unopened", opened: false, serverDone: false)
        XCTAssertFalse(manager.shouldSendCancelForActiveContext)

        // Opened context should allow cancel until server sends .done
        manager.prepareSpeechContextForTesting("ctx-open", opened: true, serverDone: false)
        XCTAssertTrue(manager.shouldSendCancelForActiveContext)

        manager.handleTTSEventForTesting(.done(contextId: "ctx-open"))
        XCTAssertFalse(manager.shouldSendCancelForActiveContext)

        // Benign race error must not stick in lastError
        manager.handleTTSEventForTesting(.error("The requested context ID does not exist"))
        XCTAssertNil(manager.lastError)

        // Real TTS error is surfaced
        manager.handleTTSEventForTesting(.error("Invalid voice"))
        XCTAssertEqual(manager.lastError, "Invalid voice")
    }

    @MainActor
    func testTurnUpdateWhileSilentlyWorkingDoesNotTriggerBargeIn() {
        let manager = CartesiaVoiceManager()
        manager.prepareSpeechContextForTesting("ctx-silent", opened: false, serverDone: false)
        // Explicitly simulate bot working silently in background (not speaking)
        manager.interruptSpeech(preserveEchoTail: false)
        manager.prepareSpeechContextForTesting("ctx-silent-2", opened: false, serverDone: false)
        manager.interruptSpeech(preserveEchoTail: false)
        // Re-enable call mode without speaking via beginSpeechTurn isn't possible without token,
        // so simulate via prepareSpeechContextForTesting + clearing playback state
        manager.prepareSpeechContextForTesting("ctx-work", opened: false, serverDone: false)
        manager.handlePlaybackBufferCompleted(
            sessionGeneration: 0,
            playbackGeneration: manager.currentPlaybackGeneration
        )
        manager.setAssistantResponding(true)
        XCTAssertFalse(manager.isSpeaking)

        var bargeInCount = 0
        var finalUtterances: [String] = []
        manager.onBargeIn = { bargeInCount += 1 }
        manager.onFinalUtterance = { finalUtterances.append($0) }

        manager.handleSTTEventForTesting(.turnUpdate(turnId: "t1", transcript: "Yeah go ahead"))
        XCTAssertEqual(bargeInCount, 0)

        manager.handleSTTEventForTesting(.turnEnd(turnId: "t1", transcript: "Yeah go ahead"))
        XCTAssertEqual(bargeInCount, 0)
        XCTAssertEqual(finalUtterances, ["Yeah go ahead"])
    }

    @MainActor
    func testVoiceStopCommandDetectionAndOrphanedStreamingCleanup() {
        XCTAssertTrue(ChatViewModel.isVoiceStopCommand("Stop"))
        XCTAssertTrue(ChatViewModel.isVoiceStopCommand("Cancel!"))
        XCTAssertTrue(ChatViewModel.isVoiceStopCommand("Never mind."))
        XCTAssertTrue(ChatViewModel.isVoiceStopCommand("stop that"))
        XCTAssertFalse(ChatViewModel.isVoiceStopCommand("Stop and summarize the page instead"))
        XCTAssertFalse(ChatViewModel.isVoiceStopCommand("Yeah go ahead"))

        let vm = ChatViewModel(
            typingDelay: .seconds(5),
            streamDelay: .milliseconds(50)
        )
        vm.sendPrompt("First prompt")
        XCTAssertTrue(vm.messages.contains { $0.isStreaming && $0.text.isEmpty })

        vm.removeOrphanedStreamingPlaceholders()
        XCTAssertFalse(vm.messages.contains { $0.isStreaming && $0.text.isEmpty })
        vm.stopResponding(cancelRemote: false)
    }

    func testAgentSessionWebSocketURLAndClientFrames() throws {
        let session = RemoteVoiceSession(
            url: "wss://api.cartesia.ai/v1/agents/websocket/agent_abc",
            token: "sess_tok_xyz",
            callId: "ac_123",
            agentId: "agent_abc",
            expiresAt: "2026-12-26T00:05:00Z",
            version: "2026-08-14",
            sampleRate: 24_000,
            inputFormat: "pcm_24000"
        )
        let wsURL = try XCTUnwrap(CartesiaVoiceURLBuilder.agentSessionWebSocketURL(session: session))
        let comp = URLComponents(url: wsURL, resolvingAgainstBaseURL: false)
        XCTAssertEqual(comp?.scheme, "wss")
        XCTAssertEqual(comp?.host, "api.cartesia.ai")
        XCTAssertEqual(comp?.path, "/v1/agents/websocket/agent_abc")
        XCTAssertEqual(comp?.queryItems?.first(where: { $0.name == "cartesia_version" })?.value, "2026-08-14")
        XCTAssertEqual(comp?.queryItems?.first(where: { $0.name == "access_token" })?.value, "sess_tok_xyz")

        let create = try XCTUnwrap(CartesiaAgentClientFrame.sessionCreate(inputFormat: "pcm_24000"))
        let createObj = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(create.utf8)) as? [String: Any])
        XCTAssertEqual(createObj["type"] as? String, "session_create")
        let audio = createObj["audio"] as? [String: Any]
        XCTAssertEqual(audio?["input_format"] as? String, "pcm_24000")
        XCTAssertEqual(audio?["output_delivery"] as? String, "as_available")

        let pcm = Data([0x01, 0x02, 0x03, 0x04])
        let audioFrame = try XCTUnwrap(CartesiaAgentClientFrame.audioInput(pcmData: pcm))
        let audioObj = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(audioFrame.utf8)) as? [String: Any])
        XCTAssertEqual(audioObj["type"] as? String, "audio_input")
        XCTAssertEqual(audioObj["audio"] as? String, pcm.base64EncodedString())

        let longText = String(repeating: "é", count: 3000) // 6000 UTF-8 bytes
        let truncated = CartesiaAgentClientFrame.truncateUTF8(longText, maxBytes: CartesiaAgentClientFrame.maxToolResultBytes)
        XCTAssertLessThanOrEqual(truncated.utf8.count, CartesiaAgentClientFrame.maxToolResultBytes)
        XCTAssertFalse(truncated.isEmpty)

        let toolFrame = try XCTUnwrap(
            CartesiaAgentClientFrame.clientToolResult(
                toolCallId: "tc_1",
                result: CartesiaAgentToolResult(result: longText, isError: true, errorType: "TestError")
            )
        )
        let toolObj = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(toolFrame.utf8)) as? [String: Any])
        XCTAssertEqual(toolObj["type"] as? String, "client_tool_result")
        XCTAssertEqual(toolObj["tool_call_id"] as? String, "tc_1")
        XCTAssertEqual(toolObj["is_error"] as? Bool, true)
        XCTAssertEqual(toolObj["error_type"] as? String, "TestError")
        XCTAssertLessThanOrEqual((toolObj["result"] as? String ?? "").utf8.count, 4096)
    }

    func testAgentServerEventParsing() {
        XCTAssertEqual(
            CartesiaAgentServerEvent.parse(text: #"{"type":"session_ready","call_id":"ac_1","agent_id":"ag_1","audio":{"input_format":"pcm_24000"}}"#),
            .sessionReady(callId: "ac_1", agentId: "ag_1", inputFormat: "pcm_24000")
        )

        let pcm = Data([0x10, 0x20, 0x30, 0x40])
        let b64 = pcm.base64EncodedString()
        XCTAssertEqual(
            CartesiaAgentServerEvent.parse(text: #"{"type":"audio_output","audio":"\#(b64)"}"#),
            .audioOutput(pcmData: pcm)
        )
        XCTAssertEqual(
            CartesiaAgentServerEvent.parse(text: #"{"type":"audio_output_clear"}"#),
            .audioOutputClear
        )
        XCTAssertEqual(
            CartesiaAgentServerEvent.parse(text: #"{"type":"turn_started","turn":2,"role":"assistant"}"#),
            .turnStarted(turn: 2, role: "assistant")
        )
        XCTAssertEqual(
            CartesiaAgentServerEvent.parse(text: #"{"type":"turn_output_text_delta","turn":2,"role":"assistant","text":"Got it"}"#),
            .turnOutputTextDelta(turn: 2, text: "Got it")
        )
        XCTAssertEqual(
            CartesiaAgentServerEvent.parse(text: #"{"type":"turn_ended","turn":2,"role":"assistant","text":"Got it.","interrupted":true}"#),
            .turnEnded(turn: 2, role: "assistant", text: "Got it.", interrupted: true)
        )

        if case .clientToolCall(let call) = CartesiaAgentServerEvent.parse(
            text: #"{"type":"client_tool_call","tool_call_id":"tc_9","tool_name":"instruct_shoal_bot","parameters":{"instruction":"Grab contacts"},"expects_response":true}"#
        ) {
            XCTAssertEqual(call.toolCallId, "tc_9")
            XCTAssertEqual(call.toolName, "instruct_shoal_bot")
            XCTAssertEqual(call.parameters["instruction"], "Grab contacts")
            XCTAssertTrue(call.expectsResponse)
        } else {
            XCTFail("Expected clientToolCall event")
        }

        XCTAssertEqual(
            CartesiaAgentServerEvent.parse(text: #"{"type":"error","code":"bad_audio","message":"Invalid PCM","fatal":true}"#),
            .error(code: "bad_audio", message: "Invalid PCM", fatal: true)
        )
    }

    @MainActor
    func testAgentAudioOutputClearResetsPlaybackGenerationAndStopsSpeaking() {
        let manager = CartesiaVoiceManager()
        manager.handleAgentEventForTesting(.sessionReady(callId: "ac_1", agentId: "ag_1", inputFormat: "pcm_24000"))
        XCTAssertTrue(manager.isAgentSessionReady)

        manager.prepareSpeechContextForTesting("agent-live", recentText: "")
        manager.handleAgentEventForTesting(.turnOutputTextDelta(turn: 1, text: "Sure, checking that now"))
        XCTAssertEqual(manager.liveTranscript, "Sure, checking that now")
        let genBefore = manager.currentPlaybackGeneration

        manager.handleAgentEventForTesting(.audioOutputClear)
        XCTAssertFalse(manager.isSpeaking)
        XCTAssertEqual(manager.currentPendingAudioBuffers, 0)
        XCTAssertGreaterThan(manager.currentPlaybackGeneration, genBefore)
        XCTAssertEqual(manager.liveTranscript, "")
    }

    @MainActor
    func testChatViewModelVoiceToolCalls() async throws {
        let vm = ChatViewModel(
            typingDelay: .milliseconds(20),
            streamDelay: .milliseconds(5)
        )

        let statusRes = await vm.handleVoiceToolCall(
            CartesiaAgentToolCall(
                toolCallId: "tc_status",
                toolName: "get_workspace_status",
                parameters: [:],
                rawParametersJSON: "{}",
                expectsResponse: true
            )
        )
        XCTAssertFalse(statusRes.isError)
        XCTAssertTrue(statusRes.result.contains("bot_name"))

        let instructRes = await vm.handleVoiceToolCall(
            CartesiaAgentToolCall(
                toolCallId: "tc_inst",
                toolName: "instruct_shoal_bot",
                parameters: ["instruction": "Summarize the latest updates"],
                rawParametersJSON: #"{"instruction":"Summarize the latest updates"}"#,
                expectsResponse: true
            )
        )
        XCTAssertFalse(instructRes.isError)
        let instructObj = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(instructRes.result.utf8)) as? [String: Any])
        XCTAssertEqual(instructObj["status"] as? String, "completed")
        XCTAssertNotNil(instructObj["latest_assistant_reply"] as? String)

        let stopRes = await vm.handleVoiceToolCall(
            CartesiaAgentToolCall(
                toolCallId: "tc_stop",
                toolName: "stop_shoal_bot",
                parameters: [:],
                rawParametersJSON: "{}",
                expectsResponse: true
            )
        )
        XCTAssertFalse(stopRes.isError)
        XCTAssertTrue(stopRes.result.contains("stopped"))

        let promptRes = await vm.handleVoiceToolCall(
            CartesiaAgentToolCall(
                toolCallId: "tc_prompt",
                toolName: "respond_to_bot_prompt",
                parameters: ["decision": "approve"],
                rawParametersJSON: #"{"decision":"approve"}"#,
                expectsResponse: true
            )
        )
        XCTAssertFalse(promptRes.isError)
        XCTAssertTrue(promptRes.result.contains("no_pending_prompt"))
    }
}
