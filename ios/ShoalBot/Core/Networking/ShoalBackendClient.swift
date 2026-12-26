import Foundation
import Shoal

// MARK: - Remote DTOs

struct RemoteBot: Codable, Equatable, Sendable {
    let agentId: String
    let computerId: String
    let name: String
    let tagline: String
    let persona: String
    let mascot: String
    let style: String
    let isStarred: Bool
    let status: String
    let internet: Bool
    let mailAddress: String?
    let provider: String
    let model: String
    let agentEnabled: Bool
    let storageBytes: Int
    let updatedAt: String
}

struct RemoteQuestion: Codable, Equatable, Sendable {
    let id: String
    let choices: [String]?
    let state: String
    let answer: String?
}

struct RemoteApproval: Codable, Equatable, Sendable {
    let id: String
    let tool: String?
    let action: String?
    let state: String
}

struct RemoteMessage: Codable, Equatable, Sendable {
    let id: String
    let run: String
    let seq: Int
    let at: String?
    let from: String
    let type: String
    let text: String
    let question: RemoteQuestion?
    let approval: RemoteApproval?
    let files: [String]?
}

struct RemoteRun: Codable, Equatable, Sendable {
    let id: String
    let state: String
    let answer: String?
    let error: String?
    let continuedFrom: String?

    enum CodingKeys: String, CodingKey {
        case id
        case state
        case answer
        case error
        case continuedFrom = "continued_from"
    }
}

struct BotsResponse: Codable, Equatable, Sendable {
    let bots: [RemoteBot]
}

struct BotResponse: Codable, Equatable, Sendable {
    let bot: RemoteBot
}

struct ConversationResponse: Codable, Equatable, Sendable {
    let run: RemoteRun?
    let messages: [RemoteMessage]
}

struct RunResponse: Codable, Equatable, Sendable {
    let run: RemoteRun
}

struct StreamLinkResponse: Codable, Equatable, Sendable {
    let url: String
    let expiresAt: String

    enum CodingKeys: String, CodingKey {
        case url
        case expiresAt = "expires_at"
    }
}

enum BrowserControlMode: String, Codable, Equatable, Sendable {
    case view
    case control
}

private extension JSONValue {
    var boolValue: Bool? {
        if case .bool(let b) = self { return b }
        return nil
    }
}

struct BrowserViewport: Codable, Equatable, Sendable {
    let width: Int
    let height: Int
    let mobile: Bool
    let touch: Bool?
    let scale: Double?

    init(
        width: Int,
        height: Int,
        mobile: Bool = true,
        touch: Bool? = true,
        scale: Double? = 2.0
    ) {
        self.width = width
        self.height = height
        self.mobile = mobile
        self.touch = touch
        self.scale = scale
    }

    var jsonValue: [String: JSONValue] {
        var obj: [String: JSONValue] = [
            "width": .number(Double(width)),
            "height": .number(Double(height)),
            "mobile": .bool(mobile)
        ]
        if let touch {
            obj["touch"] = .bool(touch)
        }
        if let scale {
            obj["scale"] = .number(scale)
        }
        return obj
    }

    static func from(json: JSONValue?) -> BrowserViewport? {
        guard let width = json?["width"]?.doubleValue,
              let height = json?["height"]?.doubleValue else {
            return nil
        }
        return BrowserViewport(
            width: Int(width),
            height: Int(height),
            mobile: json?["mobile"]?.boolValue ?? false,
            touch: json?["touch"]?.boolValue,
            scale: json?["scale"]?.doubleValue
        )
    }
}

struct RemoteBrowserTab: Identifiable, Equatable, Sendable {
    let id: String
    let title: String
    let url: String
    let isActive: Bool

    var displayHost: String {
        if let host = URL(string: url)?.host, !host.isEmpty {
            return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        }
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedTitle.isEmpty { return trimmedTitle }
        return url.isEmpty ? "New Tab" : url
    }
}

enum RemoteBrowserTabParser {
    static func parse(data: Data) -> [RemoteBrowserTab] {
        guard let root = try? JSONSerialization.jsonObject(with: data) else {
            return []
        }

        let rawItems: [[String: Any]]
        if let dict = root as? [String: Any] {
            if let arr = dict["tabs"] as? [[String: Any]] {
                rawItems = arr
            } else if let nested = dict["data"] as? [String: Any],
                      let arr = nested["tabs"] as? [[String: Any]] {
                rawItems = arr
            } else {
                rawItems = []
            }
        } else if let arr = root as? [[String: Any]] {
            rawItems = arr
        } else {
            rawItems = []
        }

        let nonParked = rawItems.filter { ($0["parked"] as? Bool) != true }
        let itemsToParse = nonParked.isEmpty ? rawItems : nonParked

        return itemsToParse.enumerated().compactMap { index, item in
            let id = (item["id"] as? String)
                ?? (item["tab"] as? String)
                ?? (item["target_id"] as? String)
                ?? (item["id"] as? Int).map(String.init)
                ?? "tab-\(index)"
            let url = (item["url"] as? String) ?? ""
            let title = (item["title"] as? String) ?? ""
            let isActive = (item["active"] as? Bool)
                ?? (item["is_active"] as? Bool)
                ?? (item["current"] as? Bool)
                ?? false
            return RemoteBrowserTab(id: id, title: title, url: url, isActive: isActive)
        }
    }
    static func parse(json: JSONValue) -> [RemoteBrowserTab] {
        let rows: [JSONValue]
        if case .array(let arr)? = json["tabs"] {
            rows = arr
        } else if case .array(let arr) = json {
            rows = arr
        } else {
            rows = []
        }

        let nonParked = rows.filter { $0["parked"]?.boolValue != true }
        let rowsToParse = nonParked.isEmpty ? rows : nonParked

        return rowsToParse.enumerated().map { index, item in
            let id = item["id"]?.stringValue
                ?? item["tab"]?.stringValue
                ?? item["target_id"]?.stringValue
                ?? item["id"]?.doubleValue.map { String(Int($0)) }
                ?? "tab-\(index)"
            let url = item["url"]?.stringValue ?? ""
            let title = item["title"]?.stringValue ?? ""
            let activePrimary = item["active"]?.boolValue
            let activeAlt = item["is_active"]?.boolValue
            let activeCurrent = item["current"]?.boolValue
            let isActive = activePrimary ?? activeAlt ?? activeCurrent ?? false
            return RemoteBrowserTab(id: id, title: title, url: url, isActive: isActive)
        }
    }
}

struct RemoteBrowserStatus: Codable, Equatable, Sendable {
    let state: String
    let tabs: Int
    let controller: String
    let idleStopMinutes: Int?
    let runningSince: String?
    let lastActiveAt: String?

    var isRunning: Bool {
        state == "running" || state == "starting"
    }

    enum CodingKeys: String, CodingKey {
        case state
        case tabs
        case controller
        case idleStopMinutes = "idle_stop_minutes"
        case runningSince = "running_since"
        case lastActiveAt = "last_active_at"
    }

    static func from(json: JSONValue) -> RemoteBrowserStatus? {
        guard let state = json["state"]?.stringValue else { return nil }
        let tabs = Int(json["tabs"]?.doubleValue ?? 0)
        let controller = json["controller"]?.stringValue ?? "agent"
        let idleStop = json["idle_stop_minutes"]?.doubleValue.map(Int.init)
        return RemoteBrowserStatus(
            state: state,
            tabs: tabs,
            controller: controller,
            idleStopMinutes: idleStop,
            runningSince: json["running_since"]?.stringValue,
            lastActiveAt: json["last_active_at"]?.stringValue
        )
    }
}

struct RemoteVoiceToken: Codable, Equatable, Sendable {
    let token: String
    let expiresIn: Int
    let version: String
    let ttsModel: String
    let sttModel: String
    let sttTurnsModel: String?
    let defaultVoiceId: String
    let ttsSampleRate: Int
    let sttSampleRate: Int

    init(
        token: String,
        expiresIn: Int,
        version: String,
        ttsModel: String,
        sttModel: String,
        sttTurnsModel: String? = nil,
        defaultVoiceId: String,
        ttsSampleRate: Int,
        sttSampleRate: Int
    ) {
        self.token = token
        self.expiresIn = expiresIn
        self.version = version
        self.ttsModel = ttsModel
        self.sttModel = sttModel
        self.sttTurnsModel = sttTurnsModel
        self.defaultVoiceId = defaultVoiceId
        self.ttsSampleRate = ttsSampleRate
        self.sttSampleRate = sttSampleRate
    }

    var resolvedSTTTurnsModel: String {
        let m = sttTurnsModel?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return m.isEmpty ? "ink-preview" : m
    }
}

struct RemoteVoiceSession: Codable, Equatable, Sendable {
    let url: String
    let token: String
    let callId: String
    let agentId: String
    let expiresAt: String
    let version: String
    let sampleRate: Int
    let inputFormat: String
}

struct RemoteVoiceInfo: Codable, Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let language: String
    let gender: String?
    let description: String
}

struct VoicesResponse: Codable, Equatable, Sendable {
    let voices: [RemoteVoiceInfo]
}

struct RemoteBrowserLiveView: Codable, Equatable, Sendable {
    let url: String
    let socketURL: String?
    let token: String?
    let mode: BrowserControlMode
    let expiresAt: String?
    let viewport: BrowserViewport?
    let restarted: Bool?

    enum CodingKeys: String, CodingKey {
        case url
        case socketURL = "socket_url"
        case token
        case mode
        case expiresAt = "expires_at"
        case viewport
        case restarted
    }

    init(
        url: String,
        socketURL: String? = nil,
        token: String? = nil,
        mode: BrowserControlMode,
        expiresAt: String? = nil,
        viewport: BrowserViewport? = nil,
        restarted: Bool? = nil
    ) {
        self.url = url
        self.socketURL = socketURL
        self.token = token
        self.mode = mode
        self.expiresAt = expiresAt
        self.viewport = viewport
        self.restarted = restarted
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.url = try c.decode(String.self, forKey: .url)
        self.socketURL = try c.decodeIfPresent(String.self, forKey: .socketURL)
        self.token = try c.decodeIfPresent(String.self, forKey: .token)
        self.mode = (try? c.decode(BrowserControlMode.self, forKey: .mode)) ?? .view
        if let str = try? c.decodeIfPresent(String.self, forKey: .expiresAt) {
            self.expiresAt = str
        } else if let intVal = try? c.decodeIfPresent(Int.self, forKey: .expiresAt) {
            self.expiresAt = String(intVal)
        } else if let doubleVal = try? c.decodeIfPresent(Double.self, forKey: .expiresAt) {
            self.expiresAt = String(Int(doubleVal))
        } else {
            self.expiresAt = nil
        }
        self.viewport = try? c.decodeIfPresent(BrowserViewport.self, forKey: .viewport)
        self.restarted = try? c.decodeIfPresent(Bool.self, forKey: .restarted)
    }

    static func from(json: JSONValue, fallbackMode: BrowserControlMode) -> RemoteBrowserLiveView? {
        guard let url = json["url"]?.stringValue else { return nil }
        let mode = json["mode"]?.stringValue.flatMap(BrowserControlMode.init(rawValue:)) ?? fallbackMode
        let expiresAt = json["expires_at"]?.stringValue
            ?? json["expires_at"]?.doubleValue.map { String(Int($0)) }
        return RemoteBrowserLiveView(
            url: url,
            socketURL: json["socket_url"]?.stringValue,
            token: json["token"]?.stringValue,
            mode: mode,
            expiresAt: expiresAt,
            viewport: BrowserViewport.from(json: json["viewport"]),
            restarted: json["restarted"]?.boolValue
        )
    }
}

// MARK: - Client

struct ShoalBackendClient: Sendable {
    let baseURL: URL
    let shoalAPIBaseURL: String
    let session: URLSession

    init(
        baseURL: URL,
        shoalAPIBaseURL: String = "https://dev.useshoal.com/api/v1",
        session: URLSession = .shared
    ) {
        self.baseURL = baseURL
        self.shoalAPIBaseURL = shoalAPIBaseURL
        self.session = session
    }

    func fetchComputerSession(agentId: String) async throws -> ComputerSession {
        let data = try await send(path: "/bots/\(enc(agentId))/session", method: "POST")
        return try decode(ComputerSession.self, from: data)
    }

    func makeComputer(agentId: String) -> ShoalComputer {
        ShoalComputer(
            agentId: agentId,
            baseURL: shoalAPIBaseURL,
            session: session
        ) {
            try await self.fetchComputerSession(agentId: agentId)
        }
    }

    func listBots() async throws -> [RemoteBot] {
        let data = try await send(path: "/bots", method: "GET")
        return try decode(BotsResponse.self, from: data).bots
    }

    func createBot(
        name: String,
        tagline: String,
        persona: String,
        mascot: String,
        style: String
    ) async throws -> RemoteBot {
        let payload: [String: String] = [
            "name": name,
            "tagline": tagline,
            "persona": persona,
            "mascot": mascot,
            "style": style
        ]
        let body = try JSONEncoder().encode(payload)
        let data = try await send(path: "/bots", method: "POST", body: body)
        return try decode(BotResponse.self, from: data).bot
    }

    func updateBot(
        agentId: String,
        name: String,
        tagline: String,
        persona: String,
        mascot: String,
        style: String
    ) async throws -> RemoteBot {
        let payload: [String: String] = [
            "name": name,
            "tagline": tagline,
            "persona": persona,
            "mascot": mascot,
            "style": style
        ]
        let body = try JSONEncoder().encode(payload)
        let data = try await send(path: "/bots/\(enc(agentId))", method: "PATCH", body: body)
        return try decode(BotResponse.self, from: data).bot
    }

    func deleteBot(agentId: String) async throws {
        _ = try await send(path: "/bots/\(enc(agentId))", method: "DELETE")
    }

    func fetchConversation(agentId: String) async throws -> ConversationResponse {
        let data = try await send(path: "/bots/\(enc(agentId))/messages", method: "GET")
        return try decode(ConversationResponse.self, from: data)
    }

    func sendMessage(
        agentId: String,
        input: String,
        activeRunId: String? = nil,
        continueFrom: String? = nil
    ) async throws -> RemoteRun {
        var payload: [String: String] = ["input": input]
        if let activeRunId { payload["activeRunId"] = activeRunId }
        if let continueFrom { payload["continueFrom"] = continueFrom }
        let body = try JSONEncoder().encode(payload)
        let data = try await send(path: "/bots/\(enc(agentId))/messages", method: "POST", body: body)
        return try decode(RunResponse.self, from: data).run
    }

    func fetchRun(agentId: String, runId: String) async throws -> ConversationResponse {
        let data = try await send(path: "/bots/\(enc(agentId))/runs/\(enc(runId))", method: "GET")
        return try decode(ConversationResponse.self, from: data)
    }

    func cancelRun(agentId: String, runId: String) async throws {
        _ = try await send(path: "/bots/\(enc(agentId))/runs/\(enc(runId))/cancel", method: "POST")
    }

    func answerQuestion(
        agentId: String,
        runId: String,
        questionId: String,
        answer: String
    ) async throws -> RemoteRun {
        let body = try JSONEncoder().encode(["answer": answer])
        let data = try await send(
            path: "/bots/\(enc(agentId))/runs/\(enc(runId))/questions/\(enc(questionId))",
            method: "POST",
            body: body
        )
        return try decode(RunResponse.self, from: data).run
    }

    func decideApproval(
        agentId: String,
        runId: String,
        approvalId: String,
        approve: Bool
    ) async throws {
        let body = try JSONEncoder().encode(["decision": approve ? "approve" : "deny"])
        _ = try await send(
            path: "/bots/\(enc(agentId))/runs/\(enc(runId))/approvals/\(enc(approvalId))",
            method: "POST",
            body: body
        )
    }

    func createStreamLink(agentId: String, after: String? = nil) async throws -> StreamLinkResponse {
        var payload: [String: String] = [:]
        if let after { payload["after"] = after }
        let body = try JSONEncoder().encode(payload)
        let data = try await send(path: "/bots/\(enc(agentId))/stream", method: "POST", body: body)
        return try decode(StreamLinkResponse.self, from: data)
    }

    func fetchVoiceToken(voiceId: String? = nil) async throws -> RemoteVoiceToken {
        var payload: [String: String] = [:]
        if let voiceId, !voiceId.isEmpty { payload["voiceId"] = voiceId }
        let body = try JSONEncoder().encode(payload)
        let data = try await send(path: "/voice/token", method: "POST", body: body)
        return try decode(RemoteVoiceToken.self, from: data)
    }

    func createVoiceSession(agentId: String?, voiceId: String? = nil) async throws -> RemoteVoiceSession {
        var payload: [String: String] = [:]
        if let agentId, !agentId.isEmpty { payload["agentId"] = agentId }
        if let voiceId, !voiceId.isEmpty { payload["voiceId"] = voiceId }
        let body = try JSONEncoder().encode(payload)
        let data = try await send(path: "/voice/session", method: "POST", body: body)
        return try decode(RemoteVoiceSession.self, from: data)
    }

    func fetchVoices(limit: Int = 30) async throws -> [RemoteVoiceInfo] {
        let data = try await send(path: "/voice/voices?limit=\(limit)", method: "GET")
        return try decode(VoicesResponse.self, from: data).voices
    }

    func fetchBrowserStatus(agentId: String) async throws -> RemoteBrowserStatus {
        let data = try await send(path: "/bots/\(enc(agentId))/browser", method: "GET")
        return try decode(RemoteBrowserStatus.self, from: data)
    }

    func startBrowser(agentId: String) async throws {
        _ = try await send(path: "/bots/\(enc(agentId))/browser/start", method: "POST", body: Data("{}".utf8))
    }

    func stopBrowser(agentId: String) async throws {
        _ = try await send(path: "/bots/\(enc(agentId))/browser/stop", method: "POST", body: Data("{}".utf8))
    }

    func createBrowserLiveView(
        agentId: String,
        mode: BrowserControlMode,
        viewport: BrowserViewport? = nil,
        embed: Bool = true
    ) async throws -> RemoteBrowserLiveView {
        struct LiveViewPayload: Encodable {
            let mode: String
            let viewport: BrowserViewport?
            let embed: Bool
        }
        let body = try JSONEncoder().encode(
            LiveViewPayload(mode: mode.rawValue, viewport: viewport, embed: embed)
        )
        let data = try await send(path: "/bots/\(enc(agentId))/browser/live_view", method: "POST", body: body)
        return try decode(RemoteBrowserLiveView.self, from: data)
    }

    func fetchBrowserTabs(agentId: String) async throws -> [RemoteBrowserTab] {
        let body = try JSONEncoder().encode(["action": "tabs"])
        let data = try await send(path: "/bots/\(enc(agentId))/browser/actions", method: "POST", body: body)
        return RemoteBrowserTabParser.parse(data: data)
    }

    func switchBrowserTab(agentId: String, tabId: String) async throws {
        let payload: [String: String] = ["action": "switch_tab", "tab": tabId]
        let body = try JSONEncoder().encode(payload)
        _ = try await send(path: "/bots/\(enc(agentId))/browser/actions", method: "POST", body: body)
    }

    func closeBrowserTab(agentId: String, tabId: String) async throws {
        let payload: [String: String] = ["action": "close_tab", "tab": tabId]
        let body = try JSONEncoder().encode(payload)
        _ = try await send(path: "/bots/\(enc(agentId))/browser/actions", method: "POST", body: body)
    }

    func openBrowserTab(agentId: String, url: String) async throws {
        let payload: [String: String] = ["action": "open", "url": url]
        let body = try JSONEncoder().encode(payload)
        _ = try await send(path: "/bots/\(enc(agentId))/browser/actions", method: "POST", body: body)
    }

    func browserBack(agentId: String) async throws {
        let body = try JSONEncoder().encode(["action": "back"])
        _ = try await send(path: "/bots/\(enc(agentId))/browser/actions", method: "POST", body: body)
    }

    func browserForward(agentId: String) async throws {
        let body = try JSONEncoder().encode(["action": "forward"])
        _ = try await send(path: "/bots/\(enc(agentId))/browser/actions", method: "POST", body: body)
    }

    func navigateBrowser(agentId: String, url: String) async throws {
        let payload: [String: String] = ["action": "navigate", "url": url]
        let body = try JSONEncoder().encode(payload)
        _ = try await send(path: "/bots/\(enc(agentId))/browser/actions", method: "POST", body: body)
    }

    func downloadFile(agentId: String, path: String) async throws -> Data {
        let cleanPath = path.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "^/+", with: "", options: .regularExpression)
        guard var components = URLComponents(
            url: baseURL.appendingPathComponent("bots/\(agentId)/files"),
            resolvingAgainstBaseURL: false
        ) else {
            throw APIError.invalidURL
        }
        components.queryItems = [URLQueryItem(name: "path", value: cleanPath)]
        guard let url = components.url else {
            throw APIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("*/*", forHTTPHeaderField: "Accept")
        request.timeoutInterval = 30

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw APIError.transport(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }

        guard (200...299).contains(http.statusCode) else {
            if let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let err = root["error"] as? [String: Any],
               let message = (err["message"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !message.isEmpty {
                throw APIError.httpError(status: http.statusCode, message: message)
            }
            throw APIError.httpStatus(http.statusCode)
        }

        return data
    }

    // MARK: - Helpers

    private func enc(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? value
    }

    private func send(path: String, method: String, body: Data? = nil) async throws -> Data {
        let trimmed = path.hasPrefix("/") ? String(path.dropFirst()) : path
        guard let url = URL(string: trimmed, relativeTo: baseURL) else {
            throw APIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        request.timeoutInterval = 30

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw APIError.transport(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }

        guard (200...299).contains(http.statusCode) else {
            if let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let err = root["error"] as? [String: Any],
               let message = (err["message"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
               !message.isEmpty {
                throw APIError.httpError(status: http.statusCode, message: message)
            }
            throw APIError.httpStatus(http.statusCode)
        }

        return data
    }

    private func decode<T: Decodable>(_ type: T.Type, from data: Data) throws -> T {
        do {
            return try JSONDecoder().decode(type, from: data)
        } catch {
            throw APIError.decodingFailed(error.localizedDescription)
        }
    }
}
