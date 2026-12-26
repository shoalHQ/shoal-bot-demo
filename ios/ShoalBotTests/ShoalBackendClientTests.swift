import XCTest
@testable import ShoalBot

final class ShoalBackendClientTests: XCTestCase {
    private func makeSession(
        handler: @escaping (URLRequest) throws -> (HTTPURLResponse, Data)
    ) -> URLSession {
        BackendURLProtocolStub.requestHandler = handler
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [BackendURLProtocolStub.self]
        return URLSession(configuration: config)
    }

    func testListBotsDecodesNormalizedBots() async throws {
        let json = """
        {
          "bots": [
            {
              "agentId": "shoal-bot",
              "computerId": "cmp_123",
              "name": "Shoal Bot",
              "tagline": "General assistant",
              "persona": "Be concise.",
              "mascot": "whiteOrb",
              "style": "concise",
              "isStarred": true,
              "status": "idle",
              "internet": true,
              "mailAddress": "shoal-bot.kloudlite@agent.useshoal.com",
              "provider": "deepseek",
              "model": "deepseek-flash",
              "agentEnabled": true,
              "storageBytes": 2048,
              "updatedAt": "2026-12-25T02:33:17.790Z"
            }
          ]
        }
        """.data(using: .utf8)!

        let session = makeSession { request in
            XCTAssertEqual(request.httpMethod, "GET")
            XCTAssertEqual(request.url?.path, "/bots")
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, json)
        }

        let client = ShoalBackendClient(baseURL: URL(string: "http://localhost:8787")!, session: session)
        let bots = try await client.listBots()

        XCTAssertEqual(bots.count, 1)
        XCTAssertEqual(bots[0].agentId, "shoal-bot")
        XCTAssertEqual(bots[0].model, "deepseek-flash")
        XCTAssertTrue(bots[0].isStarred)
    }

    func testSendMessagePostsInputAndDecodesRun() async throws {
        let json = """
        {
          "run": {
            "id": "run_abc",
            "state": "queued",
            "answer": null,
            "error": null,
            "continued_from": null
          }
        }
        """.data(using: .utf8)!

        let session = makeSession { request in
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.url?.path, "/bots/shoal-bot/messages")
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 201,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, json)
        }

        let client = ShoalBackendClient(baseURL: URL(string: "http://localhost:8787")!, session: session)
        let run = try await client.sendMessage(agentId: "shoal-bot", input: "Hello")

        XCTAssertEqual(run.id, "run_abc")
        XCTAssertEqual(run.state, "queued")
    }

    func testFetchRunDecodesMessagesAndQuestion() async throws {
        let json = """
        {
          "run": { "id": "run_q", "state": "question" },
          "messages": [
            {
              "id": "run_q:1",
              "run": "run_q",
              "seq": 1,
              "at": "2026-12-25T02:39:03.041Z",
              "from": "agent",
              "type": "question",
              "text": "Pick a time",
              "question": {
                "id": "q_1",
                "choices": ["7 pm", "8 pm"],
                "state": "waiting",
                "answer": null
              }
            }
          ]
        }
        """.data(using: .utf8)!

        let session = makeSession { request in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, json)
        }

        let client = ShoalBackendClient(baseURL: URL(string: "http://localhost:8787")!, session: session)
        let convo = try await client.fetchRun(agentId: "shoal-bot", runId: "run_q")

        XCTAssertEqual(convo.run?.state, "question")
        XCTAssertEqual(convo.messages.count, 1)
        XCTAssertEqual(convo.messages[0].question?.choices, ["7 pm", "8 pm"])
    }

    func testFetchComputerSessionDecodesShoalComputerSession() async throws {
        let json = """
        {
          "token": "cs_test_token_123",
          "expires_at": "2026-12-26T08:49:03.546Z",
          "agent_id": "shoal-bot",
          "mcp_url": "https://dev.useshoal.com/api/v1/computers/shoal-bot/mcp"
        }
        """.data(using: .utf8)!

        let session = makeSession { request in
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.url?.path, "/bots/shoal-bot/session")
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil
            )!
            return (response, json)
        }

        let client = ShoalBackendClient(baseURL: URL(string: "http://localhost:8787")!, session: session)
        let cs = try await client.fetchComputerSession(agentId: "shoal-bot")

        XCTAssertEqual(cs.token, "cs_test_token_123")
        XCTAssertEqual(cs.agentId, "shoal-bot")
        XCTAssertEqual(cs.mcpUrl, "https://dev.useshoal.com/api/v1/computers/shoal-bot/mcp")
    }
}

private final class BackendURLProtocolStub: URLProtocol, @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var _requestHandler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    static var requestHandler: ((URLRequest) throws -> (HTTPURLResponse, Data))? {
        get { lock.lock(); defer { lock.unlock() }; return _requestHandler }
        set { lock.lock(); defer { lock.unlock() }; _requestHandler = newValue }
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.requestHandler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}
