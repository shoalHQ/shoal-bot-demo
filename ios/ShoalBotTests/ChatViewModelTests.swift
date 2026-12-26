import XCTest
@testable import ShoalBot

@MainActor
final class ChatViewModelTests: XCTestCase {
    func testSendMessageAppendsUserAndAssistantMessages() async throws {
        let viewModel = ChatViewModel(typingDelay: .milliseconds(1), streamDelay: .milliseconds(1))
        let bot = try XCTUnwrap(viewModel.activeBot)
        let initialCount = viewModel.messages.count

        viewModel.sendPrompt("Explain how a shoal of fish stays in sync.")

        XCTAssertTrue(viewModel.isResponding)
        XCTAssertEqual(viewModel.messages.count, initialCount + 2)
        let userMessage = viewModel.messages[viewModel.messages.count - 2]
        XCTAssertEqual(userMessage.role, .user)

        try await waitUntil { !viewModel.isResponding }

        XCTAssertEqual(viewModel.messages.count, initialCount + 2)
        let assistant = try XCTUnwrap(viewModel.messages.last)
        XCTAssertEqual(assistant.role, .assistant)
        XCTAssertFalse(assistant.isStreaming)
        XCTAssertEqual(
            assistant.text,
            GrokbotResponder.reply(to: "Explain how a shoal of fish stays in sync.", bot: bot)
        )
        XCTAssertEqual(viewModel.bots.first?.messages.count, initialCount + 2)
    }

    func testStopRespondingKeepsPartialReply() async throws {
        let viewModel = ChatViewModel(typingDelay: .milliseconds(1), streamDelay: .milliseconds(25))
        let bot = try XCTUnwrap(viewModel.activeBot)
        let initialCount = viewModel.messages.count
        viewModel.sendPrompt("Debug a 503 API error after deploy.")

        try await waitUntil {
            viewModel.messages.count == initialCount + 2 &&
                (viewModel.messages.last?.text.count ?? 0) > 5
        }
        viewModel.stopResponding()

        XCTAssertFalse(viewModel.isResponding)
        let assistant = try XCTUnwrap(viewModel.messages.last)
        XCTAssertFalse(assistant.isStreaming)
        XCTAssertFalse(assistant.text.isEmpty)
        XCTAssertLessThan(
            assistant.text,
            GrokbotResponder.reply(to: "Debug a 503 API error after deploy.", bot: bot)
        )
    }

    func testCreateBotInsertsBotAndSelectsIt() {
        let viewModel = ChatViewModel(typingDelay: .milliseconds(1), streamDelay: .milliseconds(1))
        let initialCount = viewModel.bots.count

        let created = viewModel.createBot(
            name: "Test Bot",
            tagline: "Helps with tests",
            persona: "You are precise.",
            icon: .code,
            style: .technical
        )

        XCTAssertEqual(viewModel.bots.count, initialCount + 1)
        XCTAssertEqual(viewModel.activeBotId, created.id)
        XCTAssertEqual(viewModel.activeBot?.name, "Test Bot")
        XCTAssertEqual(viewModel.messages.count, 1)
        XCTAssertEqual(viewModel.messages.first?.role, .assistant)
        XCTAssertEqual(
            viewModel.messages.first?.text,
            "Hey Karthik! What would you like to use me for first?"
        )
    }

    func testUpdateBotUpdatesFields() throws {
        let viewModel = ChatViewModel(typingDelay: .milliseconds(1), streamDelay: .milliseconds(55))
        let bot = try XCTUnwrap(viewModel.activeBot)

        viewModel.updateBot(
            bot,
            name: "Shoal Bot Pro",
            tagline: "Upgraded assistant",
            persona: "Be extra sharp.",
            icon: .bot,
            style: .detailed
        )

        let updated = try XCTUnwrap(viewModel.activeBot)
        XCTAssertEqual(updated.name, "Shoal Bot Pro")
        XCTAssertEqual(updated.tagline, "Upgraded assistant")
        XCTAssertEqual(updated.icon, .bot)
        XCTAssertEqual(updated.style, .detailed)
    }

    func testSelectBotSwitchesMessages() throws {
        let viewModel = ChatViewModel(typingDelay: .milliseconds(1), streamDelay: .milliseconds(1))
        let reviewer = try XCTUnwrap(viewModel.bots.first { $0.name == "Code Reviewer" })
        viewModel.selectBot(reviewer)

        XCTAssertEqual(viewModel.activeBotId, reviewer.id)
        XCTAssertEqual(viewModel.messages.count, 2)
    }

    func testDeleteBotRemovesAndFallsBackToNextActive() throws {
        let viewModel = ChatViewModel(typingDelay: .milliseconds(1), streamDelay: .milliseconds(1))
        let initialCount = viewModel.bots.count
        let active = try XCTUnwrap(viewModel.activeBot)

        viewModel.deleteBot(active)

        XCTAssertEqual(viewModel.bots.count, initialCount - 1)
        XCTAssertNotNil(viewModel.activeBot)
        XCTAssertNotEqual(viewModel.activeBotId, active.id)
    }

    func testGrokbotResponderRoutesKnownPrompts() throws {
        let viewModel = ChatViewModel()
        let bot = try XCTUnwrap(viewModel.activeBot)

        XCTAssertEqual(
            GrokbotResponder.reply(to: "Explain how a shoal of fish stays in sync.", bot: bot),
            GrokbotResponder.shoalingReply
        )
        XCTAssertEqual(
            GrokbotResponder.reply(to: "Debug a 503 API error after deploy.", bot: bot),
            GrokbotResponder.debugReply
        )
        XCTAssertTrue(
            GrokbotResponder.reply(to: "Random question", bot: bot).contains("Demo response — dummy data.")
        )
    }

    func testVoiceCallTransitionsThroughPhases() async throws {
        let viewModel = ChatViewModel(
            typingDelay: .milliseconds(1),
            streamDelay: .milliseconds(1),
            voiceConnectDelay: .milliseconds(5)
        )
        XCTAssertEqual(viewModel.voiceCallPhase, .idle)

        viewModel.startVoiceCall()
        XCTAssertEqual(viewModel.voiceCallPhase, .connecting)

        try await waitUntil { viewModel.voiceCallPhase == .startTalking }
        XCTAssertEqual(viewModel.voiceCallPhase, .startTalking)

        try await waitUntil { viewModel.voiceCallPhase == .active }
        XCTAssertEqual(viewModel.voiceCallPhase, .active)

        viewModel.endVoiceCall()
        XCTAssertEqual(viewModel.voiceCallPhase, .idle)
    }

    func testActiveBotIncludesVoiceCallsAndComparisonTable() throws {
        let viewModel = ChatViewModel()
        let bot = try XCTUnwrap(viewModel.activeBot)

        XCTAssertEqual(bot.name, "Shoal Bot")
        let voiceMessages = bot.messages.filter {
            if case .voiceCall = $0.kind { return true }
            return false
        }
        XCTAssertEqual(voiceMessages.count, 3)
        let tableMessages = bot.messages.filter {
            if case .comparisonTable = $0.kind { return true }
            return false
        }
        XCTAssertEqual(tableMessages.count, 1)
    }

    func testQuickCreateNewBotBootstrapsGreeting() async throws {
        let viewModel = ChatViewModel(
            typingDelay: .milliseconds(1),
            streamDelay: .milliseconds(1),
            bootstrapDelay: .milliseconds(10)
        )
        let initialCount = viewModel.bots.count

        let created = viewModel.quickCreateNewBot()
        XCTAssertEqual(viewModel.bots.count, initialCount + 1)
        XCTAssertEqual(viewModel.activeBotId, created.id)
        XCTAssertEqual(created.name, "New Bot")
        XCTAssertEqual(created.mascot, .blueBean)
        XCTAssertTrue(viewModel.isBootstrappingNewBot)
        XCTAssertTrue(viewModel.messages.isEmpty)

        try await waitUntil { !viewModel.isBootstrappingNewBot }
        XCTAssertEqual(viewModel.messages.count, 1)
        XCTAssertEqual(viewModel.messages.first?.role, .assistant)
        XCTAssertEqual(
            viewModel.messages.first?.text,
            "Hey Karthik! What would you like to use me for first?"
        )
    }

    func testEndVoiceCallAppendsVoiceHistoryWhenRequested() async throws {
        let viewModel = ChatViewModel(
            typingDelay: .milliseconds(1),
            streamDelay: .milliseconds(1),
            voiceConnectDelay: .milliseconds(5)
        )
        let beforeVoiceCount = viewModel.messages.filter {
            if case .voiceCall = $0.kind { return true }
            return false
        }.count

        viewModel.startVoiceCall()
        try await waitUntil { viewModel.voiceCallPhase == .startTalking }
        viewModel.endVoiceCall(appendHistory: true)

        XCTAssertEqual(viewModel.voiceCallPhase, .idle)
        let afterVoiceCount = viewModel.messages.filter {
            if case .voiceCall = $0.kind { return true }
            return false
        }.count
        XCTAssertEqual(afterVoiceCount, beforeVoiceCount + 1)
    }

    func testToggleVoiceCallMute() {
        let viewModel = ChatViewModel()
        viewModel.startVoiceCall()
        XCTAssertFalse(viewModel.voiceCallMuted)
        viewModel.toggleVoiceCallMute()
        XCTAssertTrue(viewModel.voiceCallMuted)
        viewModel.toggleVoiceCallMute()
        XCTAssertFalse(viewModel.voiceCallMuted)
        viewModel.endVoiceCall()
        XCTAssertFalse(viewModel.voiceCallMuted)
    }

    func testReconcileRemoteMessagesPreservesOptimisticAndRemoteIDs() {
        let existingRemoteUUID = UUID()
        let optimisticUserUUID = UUID()
        let optimisticAssistantUUID = UUID()

        let bot = Bot(
            name: "Shoal Bot",
            tagline: "Test",
            persona: "",
            icon: .sparkles,
            style: .concise,
            messages: [
                ChatMessage(id: existingRemoteUUID, remoteId: "run_1:1", role: .assistant, text: "Earlier reply"),
                ChatMessage(id: optimisticUserUUID, role: .user, text: "Hello"),
                ChatMessage(id: optimisticAssistantUUID, role: .assistant, text: "Hi!", isStreaming: true)
            ]
        )
        let viewModel = ChatViewModel(bots: [bot])

        let remote: [RemoteMessage] = [
            RemoteMessage(id: "run_1:1", run: "run_1", seq: 1, at: nil, from: "agent", type: "message", text: "Earlier reply", question: nil, approval: nil, files: nil),
            RemoteMessage(id: "run_2:1", run: "run_2", seq: 1, at: nil, from: "person", type: "message", text: "Hello", question: nil, approval: nil, files: nil),
            RemoteMessage(id: "run_2:2", run: "run_2", seq: 2, at: nil, from: "agent", type: "message", text: "Hi there!", question: nil, approval: nil, files: nil)
        ]

        let reconciled = viewModel.reconcileRemoteMessages(remote)
        XCTAssertEqual(reconciled.count, 3)
        XCTAssertEqual(reconciled[0].id, existingRemoteUUID)
        XCTAssertEqual(reconciled[1].id, optimisticUserUUID)
        XCTAssertEqual(reconciled[2].id, optimisticAssistantUUID)
        XCTAssertEqual(reconciled[2].text, "Hi there!")
        XCTAssertFalse(reconciled[2].isStreaming)
    }

    private func waitUntil(
        timeout: Duration = .seconds(3),
        condition: @escaping @MainActor () -> Bool
    ) async throws {
        let deadline = ContinuousClock.now + timeout
        while !condition() {
            if ContinuousClock.now > deadline {
                XCTFail("Timed out waiting for condition")
                return
            }
            try await Task.sleep(for: .milliseconds(5))
        }
    }
}
