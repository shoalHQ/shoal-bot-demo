import XCTest
@testable import ShoalBot

final class BrowserControlPromptTests: XCTestCase {
    private func makeMessage(
        role: MessageRole = .assistant,
        text: String,
        isStreaming: Bool = false,
        approval: PendingApproval? = nil
    ) -> ChatMessage {
        ChatMessage(
            role: role,
            text: text,
            isStreaming: isStreaming,
            approval: approval
        )
    }

    func testTriggersOnDirectTakeoverPhrasesForLatestAssistant() {
        let msg = makeMessage(text: "Please take control of the browser to finish signing in.")
        XCTAssertTrue(
            BrowserControlPromptDetector.needsHumanBrowserControl(
                message: msg,
                isLatestAssistant: true,
                isBrowserRunning: false
            )
        )
    }

    func testTriggersOnAuthChallengeWithBrowserContextOrRunningBrowser() {
        let withContext = makeMessage(text: "This page hit a CAPTCHA before I could continue.")
        XCTAssertTrue(
            BrowserControlPromptDetector.needsHumanBrowserControl(
                message: withContext,
                isLatestAssistant: true,
                isBrowserRunning: false
            )
        )

        let runningNoWord = makeMessage(text: "Please enter the 2FA code to continue.")
        XCTAssertTrue(
            BrowserControlPromptDetector.needsHumanBrowserControl(
                message: runningNoWord,
                isLatestAssistant: true,
                isBrowserRunning: true
            )
        )

        // Without running browser or web context words, generic mention stays quiet
        XCTAssertFalse(
            BrowserControlPromptDetector.needsHumanBrowserControl(
                message: runningNoWord,
                isLatestAssistant: true,
                isBrowserRunning: false
            )
        )
    }

    func testTriggersOnWaitingBrowserApprovalEvenIfNotLatest() {
        let approval = PendingApproval(
            id: "appr_1",
            runId: "run_1",
            tool: "browser",
            action: "submit_form",
            state: "waiting"
        )
        let msg = makeMessage(text: "Need permission to continue.", approval: approval)
        XCTAssertTrue(
            BrowserControlPromptDetector.needsHumanBrowserControl(
                message: msg,
                isLatestAssistant: false,
                isBrowserRunning: true
            )
        )
    }

    func testDoesNotTriggerForNormalStreamingOlderOrUserMessages() {
        let normal = makeMessage(text: "Here are today's top Hacker News stories.")
        XCTAssertFalse(
            BrowserControlPromptDetector.needsHumanBrowserControl(
                message: normal,
                isLatestAssistant: true,
                isBrowserRunning: true
            )
        )

        let streaming = makeMessage(
            text: "Please take control of the browser.",
            isStreaming: true
        )
        XCTAssertFalse(
            BrowserControlPromptDetector.needsHumanBrowserControl(
                message: streaming,
                isLatestAssistant: true,
                isBrowserRunning: true
            )
        )

        let older = makeMessage(text: "Please take control of the browser.")
        XCTAssertFalse(
            BrowserControlPromptDetector.needsHumanBrowserControl(
                message: older,
                isLatestAssistant: false,
                isBrowserRunning: true
            )
        )

        let userMsg = makeMessage(role: .user, text: "Let me take control of the browser.")
        XCTAssertFalse(
            BrowserControlPromptDetector.needsHumanBrowserControl(
                message: userMsg,
                isLatestAssistant: true,
                isBrowserRunning: true
            )
        )
    }

    func testRemoteBrowserTabParserHandlesObjectAndArrayPayloads() {
        let objJSON = """
        {
          "tabs": [
            { "id": "tab_1", "title": "LinkedIn Login", "url": "https://www.linkedin.com/login", "active": true },
            { "tab": "tab_2", "title": "GitHub", "url": "https://github.com", "is_active": false }
          ]
        }
        """.data(using: .utf8)!
        let parsedObj = RemoteBrowserTabParser.parse(data: objJSON)
        XCTAssertEqual(parsedObj.count, 2)
        XCTAssertEqual(parsedObj[0].id, "tab_1")
        XCTAssertEqual(parsedObj[0].displayHost, "linkedin.com")
        XCTAssertTrue(parsedObj[0].isActive)
        XCTAssertEqual(parsedObj[1].id, "tab_2")
        XCTAssertEqual(parsedObj[1].displayHost, "github.com")
        XCTAssertFalse(parsedObj[1].isActive)

        let arrJSON = """
        [
          { "target_id": "t_9", "title": "Example", "url": "https://www.example.com/path", "current": true }
        ]
        """.data(using: .utf8)!
        let parsedArr = RemoteBrowserTabParser.parse(data: arrJSON)
        XCTAssertEqual(parsedArr.count, 1)
        XCTAssertEqual(parsedArr[0].id, "t_9")
        XCTAssertEqual(parsedArr[0].displayHost, "example.com")
        XCTAssertTrue(parsedArr[0].isActive)
    }
}
