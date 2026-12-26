import Foundation
import Observation
import Shoal

enum VoiceCallPhase: Equatable, Sendable {
    case idle
    case connecting
    case startTalking
    case active
}

@MainActor
private final class StreamDripState {
    var currentBubbleId: UUID
    var pendingBuffer: String = ""
    var streamFinished: Bool = false
    var finalizedCurrentBubble: Bool = false

    init(bubbleId: UUID) {
        self.currentBubbleId = bubbleId
    }
}

@MainActor
@Observable
final class ChatViewModel {
    var bots: [Bot]
    private(set) var activeBotId: UUID?
    private(set) var messages: [ChatMessage] = []
    var inputText: String = ""
    var pendingAttachments: [Attachment] = []
    private(set) var isResponding: Bool = false
    private(set) var streamingMessageId: UUID?
    private(set) var voiceCallPhase: VoiceCallPhase = .idle
    private(set) var voiceCallMuted: Bool = false
    private(set) var isBootstrappingNewBot: Bool = false
    private(set) var isDictating: Bool = false
    private(set) var isBackendConnected: Bool = false
    private(set) var isLoadingRemote: Bool = false
    private(set) var activeRunId: String? = nil
    private(set) var browserStatus: RemoteBrowserStatus? = nil
    private(set) var browserTabs: [RemoteBrowserTab] = []
    private(set) var hasLoadedBrowserTabs: Bool = false
    var backendError: String? = nil
    var highlightedMessageId: UUID?

    let voiceManager = CartesiaVoiceManager()
    private(set) var voiceError: String? = nil
    private var dictationBaseText: String = ""
    @ObservationIgnored private var voiceResponseTurnId: UInt64 = 0

    var displayedVoiceError: String? { voiceError ?? voiceManager.lastError }
    var voiceMicLevel: Double { voiceManager.micLevel }
    var isVoiceSpeaking: Bool { voiceManager.isSpeaking }
    var voiceLiveTranscript: String { voiceManager.liveTranscript }

    var isBrowserRunning: Bool {
        browserStatus?.isRunning == true
    }

    var displayedBrowserTabCount: Int {
        hasLoadedBrowserTabs ? browserTabs.count : (browserStatus?.tabs ?? 0)
    }

    @ObservationIgnored private let backend: ShoalBackendClient?
    @ObservationIgnored let filePreviewStore = FilePreviewStore()
    @ObservationIgnored private var computers: [String: ShoalComputer] = [:]
    @ObservationIgnored private var browserPollTask: Task<Void, Never>?
    @ObservationIgnored private var activeBrowserWatchTask: Task<Void, Never>?
    @ObservationIgnored private let typingDelay: Duration
    @ObservationIgnored private let streamDelay: Duration
    @ObservationIgnored private let voiceConnectDelay: Duration
    @ObservationIgnored private let bootstrapDelay: Duration
    @ObservationIgnored private var voiceCallStartedAt: Date?
    @ObservationIgnored private(set) var responseTask: Task<Void, Never>?
    @ObservationIgnored private var voiceTask: Task<Void, Never>?
    @ObservationIgnored private var bootstrapTask: Task<Void, Never>?
    @ObservationIgnored private var dictationTask: Task<Void, Never>?

    init(
        bots: [Bot] = DummyChatData.bots,
        backend: ShoalBackendClient? = nil,
        typingDelay: Duration = .milliseconds(550),
        streamDelay: Duration = .milliseconds(28),
        voiceConnectDelay: Duration = .milliseconds(900),
        bootstrapDelay: Duration = .milliseconds(1100)
    ) {
        self.bots = bots
        self.backend = backend
        self.typingDelay = typingDelay
        self.streamDelay = streamDelay
        self.voiceConnectDelay = voiceConnectDelay
        self.bootstrapDelay = bootstrapDelay
        let first = bots.first
        self.activeBotId = first?.id
        self.messages = first?.messages ?? []
    }

    var activeBot: Bot? {
        guard let activeBotId else { return nil }
        return bots.first { $0.id == activeBotId }
    }

    var canSend: Bool {
        let hasText = !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let hasAttachments = !pendingAttachments.isEmpty
        return (hasText || hasAttachments) && !isResponding && voiceCallPhase == .idle
    }

    // MARK: - Live Shoal Backend Connection

    func connectAndLoadBots() async {
        guard let backend else { return }
        isLoadingRemote = true
        backendError = nil
        defer { isLoadingRemote = false }

        do {
            let remoteBots = try await backend.listBots()
            guard !remoteBots.isEmpty else {
                isBackendConnected = true
                return
            }
            let mapped = remoteBots.map { Self.mapRemoteBot($0) }
            self.bots = mapped
            self.isBackendConnected = true
            if let first = mapped.first {
                self.activeBotId = first.id
                await loadConversation(for: first)
            }
        } catch {
            self.isBackendConnected = false
            self.backendError = error.localizedDescription
        }
    }

    private func computer(for agentId: String) -> ShoalComputer? {
        if let existing = computers[agentId] { return existing }
        guard let backend else { return nil }
        let pc = backend.makeComputer(agentId: agentId)
        computers[agentId] = pc
        return pc
    }

    private func warmComputerSession(for agentId: String) {
        guard let pc = computer(for: agentId) else { return }
        Task {
            _ = try? await pc.get()
        }
    }

    func loadConversation(for bot: Bot) async {
        guard let backend, isBackendConnected, let agentId = bot.agentId else { return }
        warmComputerSession(for: agentId)
        isLoadingRemote = true
        defer { isLoadingRemote = false }

        do {
            let response = try await backend.fetchConversation(agentId: agentId)
            guard activeBotId == bot.id else { return }
            let mapped = self.reconcileRemoteMessages(response.messages)
            self.messages = mapped
            self.activeRunId = (response.run?.state == "queued" || response.run?.state == "running")
                ? response.run?.id
                : nil
            if let index = bots.firstIndex(where: { $0.id == bot.id }) {
                bots[index].messages = mapped
                bots[index].lastRunId = response.run?.id
            }
            if let run = response.run, (run.state == "queued" || run.state == "running") {
                isResponding = true
                startBrowserPollingIfNeeded()
                resumeRemoteRun(agentId: agentId, runId: run.id, botId: bot.id)
            }
            Task { [weak self] in
                await self?.refreshBrowserStatus()
            }
        } catch {
            backendError = error.localizedDescription
        }
    }

    // MARK: - Live Browser (Shoal SDK v0.3.10)

    func refreshBrowserStatus() async {
        guard isBackendConnected, let agentId = activeBot?.agentId else { return }
        var updated: RemoteBrowserStatus?
        if let pc = computer(for: agentId),
           let json = try? await pc.browser.status(),
           let status = RemoteBrowserStatus.from(json: json) {
            updated = status
        } else if let backend,
                  let status = try? await backend.fetchBrowserStatus(agentId: agentId) {
            updated = status
        }

        guard let updated, activeBot?.agentId == agentId else { return }
        self.browserStatus = updated
        if updated.isRunning && !isResponding {
            startActiveBrowserWatchIfNeeded()
        } else if !updated.isRunning {
            self.browserTabs = []
            self.hasLoadedBrowserTabs = false
            stopActiveBrowserWatch()
        }
    }

    func applyPushedBrowserTabs(_ tabs: [RemoteBrowserTab]) {
        guard isBrowserRunning else { return }
        browserTabs = tabs
        hasLoadedBrowserTabs = true
    }

    func refreshBrowserTabs() async {
        guard isBackendConnected, isBrowserRunning, let agentId = activeBot?.agentId else {
            if !isBrowserRunning {
                browserTabs = []
                hasLoadedBrowserTabs = false
            }
            return
        }
        if let backend,
           let tabs = try? await backend.fetchBrowserTabs(agentId: agentId),
           activeBot?.agentId == agentId {
            browserTabs = tabs
            hasLoadedBrowserTabs = true
            return
        }
        if let pc = computer(for: agentId),
           let json = try? await pc.browser.tabs(),
           activeBot?.agentId == agentId {
            browserTabs = RemoteBrowserTabParser.parse(json: json)
            hasLoadedBrowserTabs = true
        }
    }

    private func startBrowserPollingIfNeeded() {
        guard isBackendConnected, activeBot?.agentId != nil else { return }
        stopActiveBrowserWatch()
        browserPollTask?.cancel()
        browserPollTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, self.isResponding else { break }
                await self.refreshBrowserStatus()
                try? await Task.sleep(for: .milliseconds(2500))
            }
        }
    }

    private func stopBrowserPolling() {
        browserPollTask?.cancel()
        browserPollTask = nil
    }

    private func startActiveBrowserWatchIfNeeded() {
        guard isBackendConnected, isBrowserRunning, !isResponding, activeBrowserWatchTask == nil else { return }
        activeBrowserWatchTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(10))
                guard !Task.isCancelled, let self, self.isBrowserRunning, !self.isResponding else { break }
                await self.refreshBrowserStatus()
                if !self.isBrowserRunning { break }
            }
            self?.activeBrowserWatchTask = nil
        }
    }

    private func stopActiveBrowserWatch() {
        activeBrowserWatchTask?.cancel()
        activeBrowserWatchTask = nil
    }

    enum BrowserSessionError: LocalizedError, Equatable, Sendable {
        case closed

        var errorDescription: String? {
            switch self {
            case .closed:
                return "The browser session has closed."
            }
        }
    }

    func requestBrowserLiveView(
        mode: BrowserControlMode,
        viewport: BrowserViewport? = nil
    ) async throws -> RemoteBrowserLiveView {
        guard let backend, let agentId = activeBot?.agentId else {
            throw APIError.invalidURL
        }

        await refreshBrowserStatus()
        guard isBrowserRunning else {
            throw BrowserSessionError.closed
        }

        let targetViewport = viewport ?? BrowserViewport(
            width: 390,
            height: 700,
            mobile: true,
            touch: true,
            scale: 2.0
        )
        do {
            let lv = try await backend.createBrowserLiveView(
                agentId: agentId,
                mode: mode,
                viewport: targetViewport,
                embed: true
            )
            await refreshBrowserStatus()
            await refreshBrowserTabs()
            return lv
        } catch {
            if let pc = computer(for: agentId),
               let json = try? await pc.browser.liveView(
                   mode: mode.rawValue,
                   viewport: targetViewport.jsonValue
               ),
               let lv = RemoteBrowserLiveView.from(json: json, fallbackMode: mode) {
                await refreshBrowserStatus()
                await refreshBrowserTabs()
                return lv
            }
            throw error
        }
    }

    func switchBrowserTab(_ tabId: String) async throws {
        guard let backend, let agentId = activeBot?.agentId else { throw APIError.invalidURL }
        let previousTabs = browserTabs
        browserTabs = browserTabs.map {
            RemoteBrowserTab(id: $0.id, title: $0.title, url: $0.url, isActive: $0.id == tabId)
        }
        do {
            try await backend.switchBrowserTab(agentId: agentId, tabId: tabId)
            await refreshBrowserTabs()
            await refreshBrowserStatus()
        } catch {
            browserTabs = previousTabs
            throw error
        }
    }

    func closeBrowserTab(_ tabId: String) async throws {
        guard let backend, let agentId = activeBot?.agentId else { throw APIError.invalidURL }
        let previousTabs = browserTabs
        let previousLoaded = hasLoadedBrowserTabs
        browserTabs.removeAll { $0.id == tabId }
        hasLoadedBrowserTabs = true
        do {
            try await backend.closeBrowserTab(agentId: agentId, tabId: tabId)
            await refreshBrowserTabs()
            await refreshBrowserStatus()
        } catch {
            browserTabs = previousTabs
            hasLoadedBrowserTabs = previousLoaded
            throw error
        }
    }

    func openBrowserTab(url rawURL: String) async throws {
        guard let backend, let agentId = activeBot?.agentId else { throw APIError.invalidURL }
        let normalized = Self.normalizeBrowserURL(rawURL)
        guard !normalized.isEmpty else { return }
        try await backend.openBrowserTab(agentId: agentId, url: normalized)
        await refreshBrowserTabs()
        await refreshBrowserStatus()
    }

    func browserGoBack() async throws {
        guard let backend, let agentId = activeBot?.agentId else { throw APIError.invalidURL }
        try await backend.browserBack(agentId: agentId)
        await refreshBrowserTabs()
    }

    func browserGoForward() async throws {
        guard let backend, let agentId = activeBot?.agentId else { throw APIError.invalidURL }
        try await backend.browserForward(agentId: agentId)
        await refreshBrowserTabs()
    }

    func releaseBrowserControl() async {
        guard let agentId = activeBot?.agentId else { return }
        if isBrowserRunning, let pc = computer(for: agentId) {
            _ = try? await pc.browser.liveView(mode: BrowserControlMode.view.rawValue)
        }
        await refreshBrowserStatus()
    }

    func stopBrowser() async throws {
        guard let backend, let agentId = activeBot?.agentId else {
            throw APIError.invalidURL
        }
        try await backend.stopBrowser(agentId: agentId)
        browserTabs = []
        hasLoadedBrowserTabs = false
        await refreshBrowserStatus()
    }

    func navigateBrowser(to rawURL: String) async throws {
        guard let backend, let agentId = activeBot?.agentId else {
            throw APIError.invalidURL
        }
        let normalized = Self.normalizeBrowserURL(rawURL)
        guard !normalized.isEmpty else { return }
        try await backend.navigateBrowser(agentId: agentId, url: normalized)
        await refreshBrowserTabs()
        await refreshBrowserStatus()
    }

    private static func normalizeBrowserURL(_ rawURL: String) -> String {
        let trimmed = rawURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        if trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") {
            return trimmed
        }
        return "https://\(trimmed)"
    }

    func addAttachment(_ attachment: Attachment) {
        pendingAttachments.append(attachment)
        haptic()
    }

    func removeAttachment(_ attachment: Attachment) {
        pendingAttachments.removeAll { $0.id == attachment.id }
    }

    // MARK: - Voice Call

    func startVoiceCall() {
        guard voiceCallPhase == .idle else { return }
        haptic(style: .medium)
        voiceCallMuted = false
        voiceError = nil
        voiceCallStartedAt = Date()
        voiceCallPhase = .connecting
        voiceTask?.cancel()

        guard let backend, isBackendConnected else {
            // Offline / unit-test simulated flow
            voiceTask = Task { [weak self] in
                guard let self else { return }
                try? await Task.sleep(for: self.voiceConnectDelay)
                guard !Task.isCancelled, self.voiceCallPhase == .connecting else { return }
                self.voiceCallPhase = .startTalking
                try? await Task.sleep(for: .milliseconds(700))
                guard !Task.isCancelled, self.voiceCallPhase == .startTalking else { return }
                self.voiceCallPhase = .active
            }
            return
        }

        voiceManager.onFinalUtterance = nil
        voiceManager.onInterimTranscript = nil
        voiceManager.onBargeIn = nil
        voiceManager.onClientToolCall = { [weak self] call in
            guard let self else {
                return CartesiaAgentToolResult(
                    result: #"{"error":"unavailable"}"#,
                    isError: true,
                    errorType: "Unavailable"
                )
            }
            return await self.handleVoiceToolCall(call)
        }
        voiceManager.onSessionEnded = { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.voiceCallPhase != .idle else { return }
                self.endVoiceCall(appendHistory: true)
            }
        }

        voiceTask = Task { [weak self] in
            guard let self else { return }
            do {
                let session = try await backend.createVoiceSession(agentId: self.activeBot?.agentId)
                guard !Task.isCancelled, self.voiceCallPhase == .connecting else { return }
                try await self.voiceManager.startAgentCall(session: session)
                guard !Task.isCancelled, self.voiceCallPhase == .connecting else {
                    self.voiceManager.stopAll()
                    return
                }
                self.voiceCallPhase = .startTalking
                try? await Task.sleep(for: .milliseconds(650))
                guard !Task.isCancelled, self.voiceCallPhase == .startTalking else { return }
                self.voiceCallPhase = .active
            } catch {
                guard !Task.isCancelled else { return }
                let msg = error.localizedDescription
                self.voiceError = msg
                self.backendError = msg
                self.voiceManager.stopAll()
                try? await Task.sleep(for: .milliseconds(2200))
                if self.voiceCallPhase == .connecting {
                    self.endVoiceCall(appendHistory: false)
                }
            }
        }
    }

    func toggleVoiceCallMute() {
        guard voiceCallPhase != .idle else { return }
        voiceCallMuted.toggle()
        voiceManager.setMuted(voiceCallMuted)
        haptic(style: .light)
    }

    nonisolated static func isVoiceStopCommand(_ text: String) -> Bool {
        let normalized = text
            .lowercased()
            .unicodeScalars
            .map { CharacterSet.alphanumerics.contains($0) ? Character($0) : " " }
            .reduce(into: "") { $0.append($1) }
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
        let stopPhrases: Set<String> = [
            "stop", "cancel", "never mind", "nevermind", "stop that", "cancel that"
        ]
        return stopPhrases.contains(normalized)
    }

    func removeOrphanedStreamingPlaceholders() {
        messages.removeAll { msg in
            msg.isStreaming && msg.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    func handleVoiceBargeIn() {
        voiceResponseTurnId &+= 1
        voiceManager.interruptSpeech(preserveEchoTail: true)
        haptic(style: .light)
    }

    func interruptVoiceSpeech() {
        guard voiceCallPhase != .idle else { return }
        voiceManager.interruptSpeech(preserveEchoTail: true)
        handleVoiceBargeIn()
    }

    func endVoiceCall(appendHistory: Bool = false) {
        let previousPhase = voiceCallPhase
        let startedAt = voiceCallStartedAt
        voiceResponseTurnId &+= 1
        voiceTask?.cancel()
        voiceTask = nil
        voiceManager.setAssistantResponding(false)
        voiceManager.stopAll()
        voiceError = nil
        voiceCallPhase = .idle
        voiceCallMuted = false
        voiceCallStartedAt = nil

        if appendHistory && (previousPhase == .startTalking || previousPhase == .active) {
            let elapsed = max(1, Int(Date().timeIntervalSince(startedAt ?? Date())))
            let minutes = elapsed / 60
            let seconds = elapsed % 60
            let formatted = String(format: "%d:%02d", minutes, seconds)
            messages.append(
                ChatMessage(
                    role: .assistant,
                    text: "",
                    kind: .voiceCall(duration: formatted)
                )
            )
            syncActiveBot()
        }
    }

    // MARK: - Voice Companion Workspace Watcher Tools

    func handleVoiceToolCall(_ call: CartesiaAgentToolCall) async -> CartesiaAgentToolResult {
        switch call.toolName {
        case "get_workspace_status":
            return CartesiaAgentToolResult(result: buildWorkspaceStatusJSON())

        case "instruct_shoal_bot":
            let instruction = (call.parameters["instruction"] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !instruction.isEmpty else {
                return CartesiaAgentToolResult(
                    result: #"{"error":"instruction is required"}"#,
                    isError: true,
                    errorType: "InvalidArguments"
                )
            }
            return await delegateInstructionToBot(instruction)

        case "stop_shoal_bot":
            stopResponding(cancelRemote: true)
            return CartesiaAgentToolResult(result: #"{"status":"stopped"}"#)

        case "respond_to_bot_prompt":
            if let decision = call.parameters["decision"]?.lowercased(),
               decision == "approve" || decision == "deny",
               let approvalMessage = messages.last(where: { $0.approval?.state == "waiting" }) {
                decideApproval(message: approvalMessage, approve: decision == "approve")
                return CartesiaAgentToolResult(
                    result: Self.encodeJSON([
                        "status": decision == "approve" ? "approved" : "denied",
                        "kind": "approval"
                    ])
                )
            }
            if let answer = call.parameters["answer"]?.trimmingCharacters(in: .whitespacesAndNewlines),
               !answer.isEmpty,
               let questionMessage = messages.last(where: { $0.question?.state == "waiting" }) {
                answerQuestion(message: questionMessage, answer: answer)
                return CartesiaAgentToolResult(
                    result: Self.encodeJSON([
                        "status": "answered",
                        "kind": "question"
                    ])
                )
            }
            return CartesiaAgentToolResult(
                result: #"{"status":"no_pending_prompt"}"#,
                isError: false
            )

        default:
            return CartesiaAgentToolResult(
                result: Self.encodeJSON(["error": "Unknown tool: \(call.toolName)"]),
                isError: true,
                errorType: "UnknownTool"
            )
        }
    }

    private func buildWorkspaceStatusJSON() -> String {
        var payload: [String: Any] = [
            "bot_name": activeBot?.name ?? "Shoal Bot",
            "is_working": isResponding,
            "active_run_state": activeRunId != nil ? (isResponding ? "running" : "active") : "idle"
        ]

        var browser: [String: Any] = [
            "running": isBrowserRunning,
            "tabs": displayedBrowserTabCount,
            "controller": browserStatus?.controller ?? "agent"
        ]
        if let activeTab = browserTabs.first(where: { $0.isActive }) ?? browserTabs.first {
            browser["active_tab_host"] = activeTab.displayHost
            browser["active_tab_title"] = String(activeTab.title.prefix(80))
        }
        payload["browser"] = browser

        if let qMsg = messages.last(where: { $0.question?.state == "waiting" }) {
            payload["pending_question"] = [
                "text": String(qMsg.text.prefix(240)),
                "choices": qMsg.question?.choices ?? []
            ]
        }
        if let aMsg = messages.last(where: { $0.approval?.state == "waiting" }) {
            payload["pending_approval"] = [
                "tool": aMsg.approval?.tool ?? "action",
                "action": String((aMsg.approval?.action ?? aMsg.text).prefix(200))
            ]
        }

        let tail = messages.suffix(8).compactMap { msg -> [String: String]? in
            let cleaned = msg.text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleaned.isEmpty else { return nil }
            let role = msg.role == .user ? "user" : "assistant"
            return ["role": role, "text": String(cleaned.prefix(260))]
        }
        payload["recent_messages"] = tail

        return CartesiaAgentClientFrame.truncateUTF8(Self.encodeJSON(payload), maxBytes: 3800)
    }

    private func delegateInstructionToBot(_ instruction: String) async -> CartesiaAgentToolResult {
        guard let bot = activeBot else {
            return CartesiaAgentToolResult(
                result: #"{"error":"no_active_bot"}"#,
                isError: true,
                errorType: "NoActiveBot"
            )
        }

        // Preserve activeRunId so an in-flight Shoal run is steered via existing.message(...)
        responseTask?.cancel()
        responseTask = nil
        for idx in messages.indices where messages[idx].isStreaming {
            messages[idx].isStreaming = false
        }
        removeOrphanedStreamingPlaceholders()
        streamingMessageId = nil

        let userMessage = ChatMessage(role: .user, text: instruction)
        messages.append(userMessage)
        syncActiveBot()

        if let backend, isBackendConnected, let agentId = bot.agentId {
            sendRemoteMessage(backend: backend, agentId: agentId, bot: bot, prompt: instruction)
        } else {
            streamReply(for: bot, prompt: instruction)
        }

        let startedAt = Date()
        let timeoutSeconds: TimeInterval = 48
        var hitNeedsInput = false

        while !Task.isCancelled && Date().timeIntervalSince(startedAt) < timeoutSeconds {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { break }
            if !isResponding {
                break
            }
            if messages.contains(where: { $0.question?.state == "waiting" || $0.approval?.state == "waiting" }) {
                hitNeedsInput = true
                break
            }
        }

        let status: String
        if hitNeedsInput {
            status = "needs_input"
        } else if isResponding {
            status = "still_running"
        } else {
            status = "completed"
        }

        var resultPayload: [String: Any] = [
            "status": status,
            "browser_running": isBrowserRunning
        ]
        if let reply = messages.last(where: { $0.role == .assistant && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })?.text {
            resultPayload["latest_assistant_reply"] = String(reply.prefix(1600))
        }
        if let qMsg = messages.last(where: { $0.question?.state == "waiting" }) {
            resultPayload["pending_question"] = String(qMsg.text.prefix(240))
        }
        if let aMsg = messages.last(where: { $0.approval?.state == "waiting" }) {
            resultPayload["pending_approval"] = String((aMsg.approval?.action ?? aMsg.text).prefix(200))
        }

        return CartesiaAgentToolResult(
            result: CartesiaAgentClientFrame.truncateUTF8(Self.encodeJSON(resultPayload), maxBytes: 3800)
        )
    }

    private static func encodeJSON(_ object: [String: Any]) -> String {
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object),
              let str = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return str
    }

    private func sendSpokenMessage(_ utterance: String) {
        let trimmed = utterance.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, voiceCallPhase != .idle else { return }
        guard let bot = activeBot, let agentId = bot.agentId, let backend, isBackendConnected else {
            return
        }
        voiceManager.interruptSpeech(preserveEchoTail: false)
        if Self.isVoiceStopCommand(trimmed) {
            voiceResponseTurnId &+= 1
            if isResponding || streamingMessageId != nil {
                stopResponding(cancelRemote: true)
            }
            return
        }

        // Preserve activeRunId so sendRemoteMessage steers an in-flight Shoal run via existing.message(...)
        // instead of cancelling it and emitting "Stopped".
        responseTask?.cancel()
        responseTask = nil
        for idx in messages.indices where messages[idx].isStreaming {
            messages[idx].isStreaming = false
        }
        removeOrphanedStreamingPlaceholders()
        streamingMessageId = nil

        voiceResponseTurnId &+= 1
        let turnId = voiceResponseTurnId
        let userMessage = ChatMessage(role: .user, text: trimmed)
        messages.append(userMessage)
        syncActiveBot()
        sendRemoteMessage(
            backend: backend,
            agentId: agentId,
            bot: bot,
            prompt: trimmed,
            voiceTurnId: turnId
        )
    }

    // MARK: - Dictation (Cartesia Ink STT live, simulated offline)

    func toggleDictation() {
        if isDictating {
            dictationTask?.cancel()
            dictationTask = nil
            haptic(style: .light)
            if backend != nil && isBackendConnected && voiceManager.isListening {
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    let finalText = await self.voiceManager.finishDictation()
                    if !finalText.isEmpty {
                        self.inputText = self.combinedDictationText(finalText)
                    }
                    self.dictationBaseText = ""
                    self.isDictating = false
                }
            } else {
                isDictating = false
            }
            return
        }

        guard voiceCallPhase == .idle, !isResponding else { return }
        isDictating = true
        voiceError = nil
        haptic(style: .medium)
        dictationTask?.cancel()

        guard let backend, isBackendConnected else {
            dictationTask = Task { [weak self] in
                guard let self else { return }
                try? await Task.sleep(for: .milliseconds(900))
                guard !Task.isCancelled, self.isDictating else { return }
                let phrase = "What files do you have on your computer?"
                if self.inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    self.inputText = phrase
                } else {
                    self.inputText += " " + phrase
                }
                self.isDictating = false
                haptic(style: .light)
            }
            return
        }

        dictationBaseText = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        voiceManager.onFinalUtterance = nil
        voiceManager.onBargeIn = nil
        voiceManager.onInterimTranscript = { [weak self] transcript in
            guard let self, self.isDictating else { return }
            self.inputText = self.combinedDictationText(transcript)
        }

        dictationTask = Task { [weak self] in
            guard let self else { return }
            do {
                let token = try await backend.fetchVoiceToken()
                guard !Task.isCancelled, self.isDictating else { return }
                try await self.voiceManager.startDictation(token: token)
            } catch {
                guard !Task.isCancelled else { return }
                self.voiceError = error.localizedDescription
                self.backendError = error.localizedDescription
                self.voiceManager.stopAll()
                self.dictationBaseText = ""
                self.isDictating = false
            }
        }
    }

    private func combinedDictationText(_ transcript: String) -> String {
        let trimmed = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return dictationBaseText }
        return dictationBaseText.isEmpty ? trimmed : "\(dictationBaseText) \(trimmed)"
    }

    // MARK: - Bot Management

    func selectBot(_ bot: Bot) {
        stopResponding(cancelRemote: false)
        stopBrowserPolling()
        stopActiveBrowserWatch()
        cancelBootstrap()
        endVoiceCall()
        activeBotId = bot.id
        activeRunId = nil
        browserStatus = nil
        browserTabs = []
        hasLoadedBrowserTabs = false
        messages = bot.messages
        inputText = ""
        pendingAttachments = []
        highlightedMessageId = nil

        if backend != nil && isBackendConnected && bot.agentId != nil {
            Task { [weak self] in
                await self?.loadConversation(for: bot)
            }
        }
    }

    @discardableResult
    func createBot(
        name: String,
        tagline: String,
        persona: String,
        icon: BotIcon,
        style: BotStyle,
        mascot: BotMascotStyle = .blueBean
    ) -> Bot {
        stopResponding(cancelRemote: false)
        cancelBootstrap()
        endVoiceCall()
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedTagline = tagline.trimmingCharacters(in: .whitespacesAndNewlines)
        var bot = Bot(
            name: trimmedName,
            tagline: trimmedTagline.isEmpty ? "Custom bot" : trimmedTagline,
            persona: persona.trimmingCharacters(in: .whitespacesAndNewlines),
            icon: icon,
            style: style,
            mascot: mascot,
            preview: "New bot created",
            updatedAt: Date(),
            messages: []
        )
        let intro = ChatMessage(
            role: .assistant,
            text: GrokbotResponder.greeting(for: bot)
        )
        bot.messages = [intro]
        bot.preview = intro.text

        bots.insert(bot, at: 0)
        activeBotId = bot.id
        messages = bot.messages
        inputText = ""
        pendingAttachments = []

        if let backend, isBackendConnected {
            let localId = bot.id
            Task { [weak self] in
                guard let self else { return }
                do {
                    let remote = try await backend.createBot(
                        name: bot.name,
                        tagline: bot.tagline,
                        persona: bot.persona,
                        mascot: bot.mascot.rawValue,
                        style: bot.style.rawValue
                    )
                    self.applyRemoteMetadata(remote, to: localId)
                } catch {
                    self.backendError = error.localizedDescription
                }
            }
        }

        return bot
    }

    /// Creates a new bot immediately (and provisions a real Shoal computer + agent when connected).
    @discardableResult
    func quickCreateNewBot() -> Bot {
        stopResponding(cancelRemote: false)
        cancelBootstrap()
        endVoiceCall()

        let existingNames = Set(bots.map(\.name))
        var candidate = "New Bot"
        var suffix = 2
        while existingNames.contains(candidate) {
            candidate = "New Bot \(suffix)"
            suffix += 1
        }

        let bot = Bot(
            name: candidate,
            tagline: "Personal assistant",
            persona: "You are a helpful, concise new bot with your own Shoal computer.",
            icon: .sparkles,
            style: .concise,
            mascot: .blueBean,
            preview: "Setting up…",
            updatedAt: Date(),
            messages: []
        )

        bots.insert(bot, at: 0)
        activeBotId = bot.id
        messages = []
        inputText = ""
        pendingAttachments = []
        highlightedMessageId = nil
        isBootstrappingNewBot = true

        let targetId = bot.id
        if let backend, isBackendConnected {
            bootstrapTask = Task { [weak self] in
                guard let self else { return }
                do {
                    let remote = try await backend.createBot(
                        name: bot.name,
                        tagline: bot.tagline,
                        persona: bot.persona,
                        mascot: bot.mascot.rawValue,
                        style: bot.style.rawValue
                    )
                    guard !Task.isCancelled else { return }
                    self.applyRemoteMetadata(remote, to: targetId)
                    if self.activeBotId == targetId {
                        let intro = ChatMessage(
                            role: .assistant,
                            text: GrokbotResponder.greeting(for: bot)
                        )
                        self.messages = [intro]
                        self.isBootstrappingNewBot = false
                        self.syncActiveBot()
                    }
                } catch {
                    guard !Task.isCancelled, self.activeBotId == targetId else { return }
                    self.backendError = error.localizedDescription
                    let intro = ChatMessage(
                        role: .assistant,
                        text: "Couldn't provision Shoal computer: \(error.localizedDescription)"
                    )
                    self.messages = [intro]
                    self.isBootstrappingNewBot = false
                    self.syncActiveBot()
                }
            }
        } else {
            bootstrapTask = Task { [weak self] in
                guard let self else { return }
                try? await Task.sleep(for: self.bootstrapDelay)
                guard !Task.isCancelled, self.activeBotId == targetId else { return }
                let intro = ChatMessage(
                    role: .assistant,
                    text: GrokbotResponder.greeting(for: bot)
                )
                self.messages = [intro]
                self.isBootstrappingNewBot = false
                self.syncActiveBot()
            }
        }

        return bot
    }

    private func applyRemoteMetadata(_ remote: RemoteBot, to localId: UUID) {
        guard let index = bots.firstIndex(where: { $0.id == localId }) else { return }
        bots[index].agentId = remote.agentId
        bots[index].computerId = remote.computerId
        bots[index].computerStatus = remote.status
        bots[index].mailAddress = remote.mailAddress
        bots[index].provider = remote.provider
        bots[index].model = remote.model
    }

    private func cancelBootstrap() {
        bootstrapTask?.cancel()
        bootstrapTask = nil
        isBootstrappingNewBot = false
    }

    func updateBot(
        _ bot: Bot,
        name: String,
        tagline: String,
        persona: String,
        icon: BotIcon,
        style: BotStyle,
        mascot: BotMascotStyle? = nil
    ) {
        guard let index = bots.firstIndex(where: { $0.id == bot.id }) else { return }
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedTagline = tagline.trimmingCharacters(in: .whitespacesAndNewlines)
        var updated = bots[index]
        updated.name = trimmedName.isEmpty ? bot.name : trimmedName
        updated.tagline = trimmedTagline.isEmpty ? "Custom bot" : trimmedTagline
        updated.persona = persona.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.icon = icon
        updated.style = style
        if let mascot {
            updated.mascot = mascot
        }
        updated.updatedAt = Date()
        bots[index] = updated
        if activeBotId == bot.id {
            messages = updated.messages
        }

        if let backend, isBackendConnected, let agentId = updated.agentId {
            Task { [weak self] in
                do {
                    let remote = try await backend.updateBot(
                        agentId: agentId,
                        name: updated.name,
                        tagline: updated.tagline,
                        persona: updated.persona,
                        mascot: updated.mascot.rawValue,
                        style: updated.style.rawValue
                    )
                    self?.applyRemoteMetadata(remote, to: updated.id)
                } catch {
                    self?.backendError = error.localizedDescription
                }
            }
        }
    }

    func deleteBot(_ bot: Bot) {
        guard let index = bots.firstIndex(where: { $0.id == bot.id }) else { return }
        let agentId = bot.agentId
        if activeBotId == bot.id {
            stopResponding(cancelRemote: false)
            cancelBootstrap()
            endVoiceCall()
            bots.remove(at: index)
            let next = bots.first
            activeBotId = next?.id
            messages = next?.messages ?? []
            inputText = ""
            pendingAttachments = []
            if let next, backend != nil && isBackendConnected && next.agentId != nil {
                Task { [weak self] in
                    await self?.loadConversation(for: next)
                }
            }
        } else {
            bots.remove(at: index)
        }

        if let backend, isBackendConnected, let agentId {
            Task {
                try? await backend.deleteBot(agentId: agentId)
            }
        }
    }

    // MARK: - Messaging

    func sendPrompt(_ prompt: String) {
        inputText = prompt
        sendMessage()
    }

    func sendMessage() {
        let prompt = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty || !pendingAttachments.isEmpty,
              !isResponding,
              let bot = activeBot else { return }

        cancelBootstrap()
        if isDictating {
            dictationTask?.cancel()
            dictationTask = nil
            isDictating = false
        }

        var composed = prompt
        if !pendingAttachments.isEmpty {
            let names = pendingAttachments.map(\.name).joined(separator: ", ")
            composed = prompt.isEmpty ? "Attached: \(names)" : "\(prompt)\nAttached: \(names)"
        }

        inputText = ""
        pendingAttachments = []
        removeOrphanedStreamingPlaceholders()
        messages.append(ChatMessage(role: .user, text: composed))
        syncActiveBot()

        if let backend, isBackendConnected, let agentId = bot.agentId {
            sendRemoteMessage(backend: backend, agentId: agentId, bot: bot, prompt: composed)
        } else {
            streamReply(for: bot, prompt: composed)
        }
    }

    private func sendRemoteMessage(
        backend: ShoalBackendClient,
        agentId: String,
        bot: Bot,
        prompt: String,
        voiceTurnId: UInt64? = nil
    ) {
        let placeholderId = UUID()
        removeOrphanedStreamingPlaceholders()
        messages.append(
            ChatMessage(
                id: placeholderId,
                role: .assistant,
                text: "",
                isStreaming: true
            )
        )
        streamingMessageId = placeholderId
        isResponding = true
        voiceManager.setAssistantResponding(true)
        startBrowserPollingIfNeeded()
        backendError = nil

        let botId = bot.id
        let previousRunId = bot.lastRunId
        let activeRun = activeRunId

        responseTask = Task { [weak self] in
            guard let self else { return }
            if let pc = self.computer(for: agentId) {
                do {
                    let run: ShoalComputer.Run
                    if let activeRun {
                        var existing = try await pc.agent.run(id: activeRun)
                        if existing.state == "queued" || existing.state == "running" {
                            try await existing.message(prompt)
                            run = existing
                        } else {
                            run = try await pc.agent.run(prompt, continueFrom: previousRunId)
                        }
                    } else {
                        run = try await pc.agent.run(prompt, continueFrom: previousRunId)
                    }

                    guard !Task.isCancelled, self.activeBotId == botId else { return }
                    self.activeRunId = run.id
                    if let index = self.bots.firstIndex(where: { $0.id == botId }) {
                        self.bots[index].lastRunId = run.id
                    }
                    await self.streamRemoteRun(
                        run: run,
                        agentId: agentId,
                        botId: botId,
                        placeholderId: placeholderId,
                        voiceTurnId: voiceTurnId
                    )
                    return
                } catch {
                    if Task.isCancelled { return }
                    // Fall back to backend REST + polling below
                }
            }

            do {
                let run = try await backend.sendMessage(
                    agentId: agentId,
                    input: prompt,
                    activeRunId: activeRun,
                    continueFrom: activeRun == nil ? previousRunId : nil
                )
                guard !Task.isCancelled, self.activeBotId == botId else { return }
                self.activeRunId = run.id
                if let index = self.bots.firstIndex(where: { $0.id == botId }) {
                    self.bots[index].lastRunId = run.id
                }
                self.pollRemoteRun(agentId: agentId, runId: run.id, botId: botId, voiceTurnId: voiceTurnId)
            } catch {
                self.backendError = error.localizedDescription
                if let idx = self.messages.firstIndex(where: { $0.id == placeholderId }) {
                    self.messages[idx].text = "Failed to send: \(error.localizedDescription)"
                    self.messages[idx].isStreaming = false
                }
                self.streamingMessageId = nil
                self.isResponding = false
                self.voiceManager.setAssistantResponding(false)
                self.stopBrowserPolling()
                self.syncActiveBot()
                Task { [weak self] in
                    await self?.refreshBrowserStatus()
                }
            }
        }
    }

    private func resumeRemoteRun(agentId: String, runId: String, botId: UUID) {
        responseTask?.cancel()
        responseTask = Task { [weak self] in
            guard let self else { return }
            if let pc = self.computer(for: agentId) {
                do {
                    let run = try await pc.agent.run(id: runId)
                    guard !Task.isCancelled, self.activeBotId == botId else { return }
                    await self.streamRemoteRun(
                        run: run,
                        agentId: agentId,
                        botId: botId,
                        placeholderId: nil
                    )
                    return
                } catch {
                    if Task.isCancelled { return }
                }
            }
            self.pollRemoteRun(agentId: agentId, runId: runId, botId: botId)
        }
    }

    private func streamRemoteRun(
        run initialRun: ShoalComputer.Run,
        agentId: String,
        botId: UUID,
        placeholderId: UUID?,
        voiceTurnId: UInt64? = nil
    ) async {
        guard let backend else { return }

        var currentBubbleId: UUID
        if let placeholderId, messages.contains(where: { $0.id == placeholderId }) {
            currentBubbleId = placeholderId
        } else {
            removeOrphanedStreamingPlaceholders()
            let newId = UUID()
            messages.append(
                ChatMessage(
                    id: newId,
                    role: .assistant,
                    text: "",
                    isStreaming: true
                )
            )
            currentBubbleId = newId
        }
        let drip = StreamDripState(bubbleId: currentBubbleId)
        streamingMessageId = currentBubbleId
        isResponding = true
        voiceManager.setAssistantResponding(true)
        startBrowserPollingIfNeeded()
        var didStreamVoiceText = false
        var didBeginSpeechTurn = false
        let shouldSpeakDirectly = false

        let drainTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(18))
                guard !Task.isCancelled, let self, self.activeBotId == botId else { return }
                guard !drip.pendingBuffer.isEmpty else {
                    if drip.streamFinished { return }
                    continue
                }
                let backlog = drip.pendingBuffer.count
                let count = drip.streamFinished
                    ? max(8, backlog / 3)
                    : (backlog <= 12 ? 2 : backlog <= 40 ? 4 : max(6, backlog / 6))
                let take = min(count, backlog)
                let splitIndex = drip.pendingBuffer.index(drip.pendingBuffer.startIndex, offsetBy: take)
                let chunk = String(drip.pendingBuffer[..<splitIndex])
                drip.pendingBuffer.removeSubrange(..<splitIndex)
                if let idx = self.messages.firstIndex(where: { $0.id == drip.currentBubbleId }) {
                    self.messages[idx].text += chunk
                }
            }
        }
        defer { drainTask.cancel() }

        do {
            for try await event in initialRun.stream(after: 0) {
                guard !Task.isCancelled, self.activeBotId == botId else { return }

                switch event {
                case .text(let thread, let piece):
                    guard thread == "main", !piece.isEmpty else { continue }
                    if drip.finalizedCurrentBubble {
                        let newId = UUID()
                        messages.append(
                            ChatMessage(
                                id: newId,
                                role: .assistant,
                                text: "",
                                isStreaming: true
                            )
                        )
                        drip.currentBubbleId = newId
                        streamingMessageId = newId
                        drip.finalizedCurrentBubble = false
                    }
                    drip.pendingBuffer += piece
                    if shouldSpeakDirectly,
                       voiceCallPhase != .idle,
                       let voiceTurnId,
                       voiceTurnId == self.voiceResponseTurnId {
                        if !didBeginSpeechTurn {
                            didBeginSpeechTurn = true
                            voiceManager.beginSpeechTurn()
                        }
                        didStreamVoiceText = true
                        voiceManager.speakDelta(piece)
                    }

                case .step(let thread, let step):
                    guard thread == "main" else { continue }
                    let kind = step["kind"]?.stringValue ?? ""
                    if kind == "assistant", let fullText = step["text"]?.stringValue, !fullText.isEmpty {
                        drip.pendingBuffer = ""
                        if let idx = messages.firstIndex(where: { $0.id == drip.currentBubbleId }) {
                            if messages[idx].text != fullText {
                                messages[idx].text = fullText
                            }
                            messages[idx].isStreaming = false
                        } else {
                            let newId = UUID()
                            messages.append(
                                ChatMessage(
                                    id: newId,
                                    role: .assistant,
                                    text: fullText,
                                    isStreaming: false
                                )
                            )
                            drip.currentBubbleId = newId
                        }
                        drip.finalizedCurrentBubble = true
                    }
                }
            }

            drip.streamFinished = true
            var flushTicks = 0
            while !drip.pendingBuffer.isEmpty && !Task.isCancelled && flushTicks < 20 {
                flushTicks += 1
                try? await Task.sleep(for: .milliseconds(18))
            }

            guard !Task.isCancelled, self.activeBotId == botId else { return }

            let response = try await backend.fetchRun(agentId: agentId, runId: initialRun.id)
            guard !Task.isCancelled, self.activeBotId == botId else { return }

            var mapped = self.reconcileRemoteMessages(response.messages)
            let state = response.run?.state ?? "waiting"

            if state == "failed", let errText = response.run?.error, !errText.isEmpty {
                if !mapped.contains(where: { $0.role == .assistant && $0.text.contains("Failed") }) {
                    mapped.append(ChatMessage(role: .assistant, text: "Error: \(errText)"))
                }
            }

            self.messages = mapped
            self.streamingMessageId = nil
            self.isResponding = false
            self.voiceManager.setAssistantResponding(false)
            self.stopBrowserPolling()
            if shouldSpeakDirectly,
               self.voiceCallPhase != .idle,
               let voiceTurnId,
               voiceTurnId == self.voiceResponseTurnId {
                if didStreamVoiceText {
                    self.voiceManager.finishSpeechTurn()
                } else if let reply = mapped.last(where: { $0.role == .assistant && !$0.text.isEmpty })?.text {
                    self.voiceManager.speakCompleteText(reply)
                }
            }
            if state == "waiting" || state == "failed" || state == "cancelled" {
                self.activeRunId = nil
            } else {
                self.activeRunId = initialRun.id
            }
            if let index = self.bots.firstIndex(where: { $0.id == botId }) {
                self.bots[index].lastRunId = initialRun.id
            }
            self.syncActiveBot()
            await self.refreshBrowserStatus()
        } catch {
            if Task.isCancelled { return }
            self.backendError = error.localizedDescription
            self.pollRemoteRun(agentId: agentId, runId: initialRun.id, botId: botId, voiceTurnId: voiceTurnId)
        }
    }

    private func pollRemoteRun(
        agentId: String,
        runId: String,
        botId: UUID,
        voiceTurnId: UInt64? = nil
    ) {
        guard let backend else { return }
        startBrowserPollingIfNeeded()
        responseTask?.cancel()
        responseTask = Task { [weak self] in
            guard let self else { return }
            var attempts = 0
            while !Task.isCancelled && attempts < 120 {
                attempts += 1
                do {
                    let response = try await backend.fetchRun(agentId: agentId, runId: runId)
                    guard !Task.isCancelled, self.activeBotId == botId else { return }

                    var mapped = self.reconcileRemoteMessages(response.messages)
                    let state = response.run?.state ?? "waiting"

                    if state == "queued" || state == "running" {
                        let placeholder = ChatMessage(
                            id: self.streamingMessageId ?? UUID(),
                            role: .assistant,
                            text: "",
                            isStreaming: true
                        )
                        self.streamingMessageId = placeholder.id
                        mapped.append(placeholder)
                        self.messages = mapped
                        self.isResponding = true
                        self.voiceManager.setAssistantResponding(true)
                        try await Task.sleep(for: .milliseconds(1200))
                        continue
                    }

                    if state == "failed", let errText = response.run?.error, !errText.isEmpty {
                        if !mapped.contains(where: { $0.role == .assistant && $0.text.contains("Failed") }) {
                            mapped.append(ChatMessage(role: .assistant, text: "Error: \(errText)"))
                        }
                    }

                    self.messages = mapped
                    self.streamingMessageId = nil
                    self.isResponding = false
                    self.voiceManager.setAssistantResponding(false)
                    self.stopBrowserPolling()
                    if state == "waiting" || state == "failed" || state == "cancelled" {
                        self.activeRunId = nil
                    } else {
                        self.activeRunId = runId
                    }
                    if let index = self.bots.firstIndex(where: { $0.id == botId }) {
                        self.bots[index].lastRunId = runId
                    }
                    self.syncActiveBot()
                    await self.refreshBrowserStatus()
                    return
                } catch {
                    if Task.isCancelled { return }
                    self.backendError = error.localizedDescription
                    try? await Task.sleep(for: .milliseconds(1500))
                }
            }
            self.streamingMessageId = nil
            self.isResponding = false
            self.voiceManager.setAssistantResponding(false)
            self.stopBrowserPolling()
            await self.refreshBrowserStatus()
        }
    }

    func answerQuestion(message: ChatMessage, answer: String) {
        guard let backend,
              let bot = activeBot,
              let agentId = bot.agentId,
              let question = message.question else { return }
        haptic()

        if let idx = messages.firstIndex(where: { $0.id == message.id }) {
            messages[idx].question?.state = "answered"
            messages[idx].question?.answer = answer
        }

        Task { [weak self] in
            guard let self else { return }
            do {
                _ = try await backend.answerQuestion(
                    agentId: agentId,
                    runId: question.runId,
                    questionId: question.id,
                    answer: answer
                )
                self.isResponding = true
                self.activeRunId = question.runId
                self.resumeRemoteRun(agentId: agentId, runId: question.runId, botId: bot.id)
            } catch {
                self.backendError = error.localizedDescription
            }
        }
    }

    func decideApproval(message: ChatMessage, approve: Bool) {
        guard let backend,
              let bot = activeBot,
              let agentId = bot.agentId,
              let approval = message.approval else { return }
        haptic(style: .medium)

        if let idx = messages.firstIndex(where: { $0.id == message.id }) {
            messages[idx].approval?.state = approve ? "approved" : "denied"
        }

        Task { [weak self] in
            guard let self else { return }
            do {
                try await backend.decideApproval(
                    agentId: agentId,
                    runId: approval.runId,
                    approvalId: approval.id,
                    approve: approve
                )
                self.isResponding = true
                self.activeRunId = approval.runId
                self.resumeRemoteRun(agentId: agentId, runId: approval.runId, botId: bot.id)
            } catch {
                self.backendError = error.localizedDescription
            }
        }
    }

    func regenerateLastReply() {
        guard let bot = activeBot, !isResponding else { return }
        guard let lastUserIndex = messages.lastIndex(where: { $0.role == .user && $0.kind == .text }) else {
            return
        }
        let lastUser = messages[lastUserIndex]
        if let backend, isBackendConnected, let agentId = bot.agentId {
            haptic()
            sendRemoteMessage(backend: backend, agentId: agentId, bot: bot, prompt: lastUser.text)
            return
        }
        if lastUserIndex + 1 < messages.count {
            messages.removeSubrange((lastUserIndex + 1)...)
        }
        haptic()
        streamReply(for: bot, prompt: lastUser.text)
    }

    func deleteMessage(_ message: ChatMessage) {
        guard let index = messages.firstIndex(where: { $0.id == message.id }) else { return }
        messages.remove(at: index)
        syncActiveBot()
        haptic()
    }

    private func streamReply(for bot: Bot, prompt: String) {
        let assistantId = UUID()
        messages.append(
            ChatMessage(
                id: assistantId,
                role: .assistant,
                text: "",
                isStreaming: true
            )
        )
        streamingMessageId = assistantId
        isResponding = true
        startBrowserPollingIfNeeded()

        let reply = GrokbotResponder.reply(to: prompt, bot: bot)

        responseTask = Task { [weak self] in
            guard let self else { return }
            do {
                try await Task.sleep(for: self.typingDelay)
                var accumulated = ""
                let chunks = reply.split(separator: " ", omittingEmptySubsequences: false)
                for (index, chunk) in chunks.enumerated() {
                    try Task.checkCancellation()
                    accumulated = index == 0 ? String(chunk) : accumulated + " " + String(chunk)
                    self.updateStreamingMessage(id: assistantId, text: accumulated)
                    try await Task.sleep(for: self.streamDelay)
                }
                self.finishStream(assistantId: assistantId)
            } catch {
                self.finishStream(assistantId: assistantId)
            }
        }
    }

    func stopResponding(cancelRemote: Bool = true) {
        guard isResponding || streamingMessageId != nil else { return }
        responseTask?.cancel()
        responseTask = nil

        if cancelRemote,
           let backend,
           isBackendConnected,
           let agentId = activeBot?.agentId,
           let runId = activeRunId {
            Task {
                try? await backend.cancelRun(agentId: agentId, runId: runId)
            }
            activeRunId = nil
        }

        if let id = streamingMessageId,
           let index = messages.firstIndex(where: { $0.id == id }) {
            if messages[index].text.isEmpty {
                messages.remove(at: index)
            } else {
                messages[index].isStreaming = false
            }
        }
        removeOrphanedStreamingPlaceholders()
        streamingMessageId = nil
        isResponding = false
        voiceManager.setAssistantResponding(false)
        stopBrowserPolling()
        syncActiveBot()
        Task { [weak self] in
            await self?.refreshBrowserStatus()
        }
    }

    private func updateStreamingMessage(id: UUID, text: String) {
        guard let index = messages.firstIndex(where: { $0.id == id }) else { return }
        messages[index].text = text
    }

    private func finishStream(assistantId: UUID) {
        if let index = messages.firstIndex(where: { $0.id == assistantId }) {
            messages[index].isStreaming = false
        }
        guard streamingMessageId == assistantId else {
            syncActiveBot()
            return
        }
        streamingMessageId = nil
        isResponding = false
        stopBrowserPolling()
        responseTask = nil
        syncActiveBot()
        Task { [weak self] in
            await self?.refreshBrowserStatus()
        }
    }

    private func syncActiveBot() {
        guard let activeBotId,
              let index = bots.firstIndex(where: { $0.id == activeBotId }) else {
            return
        }

        let lastAssistant = messages.last(where: { $0.role == .assistant && !$0.text.isEmpty })?.text
        let lastUser = messages.last(where: { $0.role == .user })?.text

        var updated = bots.remove(at: index)
        updated.messages = messages
        updated.updatedAt = Date()
        updated.preview = lastAssistant ?? lastUser ?? updated.preview
        bots.insert(updated, at: 0)
    }

    // MARK: - Remote Mapping

    private static let isoFormatterWithFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    private static func parseDate(_ raw: String?) -> Date {
        guard let raw else { return Date() }
        return isoFormatterWithFractional.date(from: raw)
            ?? isoFormatter.date(from: raw)
            ?? Date()
    }

    static func mapRemoteBot(_ remote: RemoteBot) -> Bot {
        Bot(
            agentId: remote.agentId,
            computerId: remote.computerId,
            computerStatus: remote.status,
            mailAddress: remote.mailAddress,
            provider: remote.provider,
            model: remote.model,
            name: remote.name,
            tagline: remote.tagline,
            persona: remote.persona,
            icon: .sparkles,
            style: BotStyle(rawValue: remote.style) ?? .concise,
            mascot: BotMascotStyle(rawValue: remote.mascot) ?? .blueBean,
            isStarred: remote.isStarred,
            preview: remote.tagline,
            updatedAt: parseDate(remote.updatedAt),
            messages: []
        )
    }

    func downloadPreviewFile(for file: MessageFileRef, agentId: String) async throws -> URL {
        guard let backend else {
            throw APIError.invalidURL
        }
        return try await filePreviewStore.localFileURL(
            agentId: agentId,
            path: file.path,
            backend: backend
        )
    }

    func reconcileRemoteMessages(_ remoteMessages: [RemoteMessage]) -> [ChatMessage] {
        var existingByRemoteId: [String: UUID] = [:]
        var optimisticByRole: [MessageRole: [UUID]] = [:]

        for msg in messages {
            if let remoteId = msg.remoteId {
                existingByRemoteId[remoteId] = msg.id
            } else {
                optimisticByRole[msg.role, default: []].append(msg.id)
            }
        }

        return remoteMessages.compactMap { msg in
            let text = msg.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if msg.type == "status" && text.isEmpty { return nil }
            let role: MessageRole = msg.from == "person" ? .user : .assistant

            let resolvedId: UUID
            if let existingId = existingByRemoteId.removeValue(forKey: msg.id) {
                resolvedId = existingId
            } else if var queue = optimisticByRole[role], !queue.isEmpty {
                resolvedId = queue.removeFirst()
                optimisticByRole[role] = queue
            } else {
                resolvedId = UUID()
            }

            let q = msg.question.map {
                PendingQuestion(
                    id: $0.id,
                    runId: msg.run,
                    choices: $0.choices ?? [],
                    state: $0.state,
                    answer: $0.answer
                )
            }
            let a = msg.approval.map {
                PendingApproval(
                    id: $0.id,
                    runId: msg.run,
                    tool: $0.tool,
                    action: $0.action,
                    state: $0.state
                )
            }
            return ChatMessage(
                id: resolvedId,
                remoteId: msg.id,
                role: role,
                text: text.isEmpty ? (msg.type == "approval" ? "Approval requested" : "") : msg.text,
                kind: .text,
                isStreaming: false,
                question: q,
                approval: a,
                files: MessageFileExtractor.extract(text: msg.text, explicitFiles: msg.files),
                createdAt: Self.parseDate(msg.at)
            )
        }
    }

    static func mapRemoteMessages(_ remoteMessages: [RemoteMessage]) -> [ChatMessage] {
        remoteMessages.compactMap { msg in
            let text = msg.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if msg.type == "status" && text.isEmpty { return nil }
            let role: MessageRole = msg.from == "person" ? .user : .assistant
            let q = msg.question.map {
                PendingQuestion(
                    id: $0.id,
                    runId: msg.run,
                    choices: $0.choices ?? [],
                    state: $0.state,
                    answer: $0.answer
                )
            }
            let a = msg.approval.map {
                PendingApproval(
                    id: $0.id,
                    runId: msg.run,
                    tool: $0.tool,
                    action: $0.action,
                    state: $0.state
                )
            }
            return ChatMessage(
                remoteId: msg.id,
                role: role,
                text: text.isEmpty ? (msg.type == "approval" ? "Approval requested" : "") : msg.text,
                kind: .text,
                isStreaming: false,
                question: q,
                approval: a,
                files: MessageFileExtractor.extract(text: msg.text, explicitFiles: msg.files),
                createdAt: parseDate(msg.at)
            )
        }
    }
}
