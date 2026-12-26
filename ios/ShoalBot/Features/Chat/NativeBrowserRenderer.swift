import Foundation
import ImageIO
import Observation
import SwiftUI
import UIKit

// MARK: - Wire Protocol Models

enum NativeBrowserFrameID: Equatable, Sendable {
    case int(Int)
    case string(String)

    var jsonObject: Any {
        switch self {
        case .int(let value): return value
        case .string(let value): return value
        }
    }
}

extension NativeBrowserFrameID: Codable {
    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let intVal = try? container.decode(Int.self) {
            self = .int(intVal)
        } else if let strVal = try? container.decode(String.self) {
            self = .string(strVal)
        } else {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Expected frame id to be Int or String"
            )
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .int(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        }
    }
}

struct NativeBrowserFrameMetadata: Codable, Equatable, Sendable {
    let deviceWidth: Double
    let deviceHeight: Double
    let offsetTop: Double?
    let pageScaleFactor: Double?

    init(
        deviceWidth: Double,
        deviceHeight: Double,
        offsetTop: Double? = nil,
        pageScaleFactor: Double? = nil
    ) {
        self.deviceWidth = deviceWidth
        self.deviceHeight = deviceHeight
        self.offsetTop = offsetTop
        self.pageScaleFactor = pageScaleFactor
    }
}

struct NativeBrowserFrameHeader: Codable, Equatable, Sendable {
    let id: NativeBrowserFrameID
    let metadata: NativeBrowserFrameMetadata
}

struct NativeBrowserBinaryFrame: Equatable, Sendable {
    let header: NativeBrowserFrameHeader
    let jpegData: Data

    /// Wire format: `[4-byte big-endian UInt32 headerLen][UTF-8 JSON header][JPEG bytes]`.
    static func parse(data: Data) -> NativeBrowserBinaryFrame? {
        guard data.count > 4 else { return nil }
        let start = data.startIndex
        let b0 = UInt32(data[start])
        let b1 = UInt32(data[start + 1])
        let b2 = UInt32(data[start + 2])
        let b3 = UInt32(data[start + 3])
        let headerLength = Int((b0 << 24) | (b1 << 16) | (b2 << 8) | b3)

        guard headerLength > 0 else { return nil }
        let headerStart = start + 4
        let payloadRemaining = data.endIndex - headerStart
        guard headerLength < payloadRemaining else { return nil }

        let headerEnd = headerStart + headerLength
        let headerSlice = data[headerStart..<headerEnd]
        let jpegSlice = data[headerEnd..<data.endIndex]
        guard !jpegSlice.isEmpty else { return nil }

        guard let header = try? JSONDecoder().decode(NativeBrowserFrameHeader.self, from: headerSlice) else {
            return nil
        }

        return NativeBrowserBinaryFrame(header: header, jpegData: Data(jpegSlice))
    }
}

struct NativeBrowserControlHolder: Codable, Equatable, Sendable {
    let by: String
    let who: String?
}

enum NativeBrowserServerEvent: Equatable, Sendable {
    case hello(who: String?, mode: BrowserControlMode, viewport: BrowserViewport?)
    case control(holder: NativeBrowserControlHolder?)
    case tabs([RemoteBrowserTab])
    case error(code: String?, message: String?)

    static func parse(text: String) -> NativeBrowserServerEvent? {
        guard let data = text.data(using: .utf8),
              let raw = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = raw["type"] as? String else {
            return nil
        }

        switch type {
        case "hello":
            let who = raw["who"] as? String
            let mode = (raw["mode"] as? String).flatMap(BrowserControlMode.init(rawValue:)) ?? .view
            var viewport: BrowserViewport?
            if let vpDict = raw["viewport"] as? [String: Any],
               let width = (vpDict["width"] as? NSNumber)?.doubleValue,
               let height = (vpDict["height"] as? NSNumber)?.doubleValue {
                viewport = BrowserViewport(
                    width: Int(width),
                    height: Int(height),
                    mobile: (vpDict["mobile"] as? Bool) ?? false,
                    touch: vpDict["touch"] as? Bool,
                    scale: (vpDict["scale"] as? NSNumber)?.doubleValue
                )
            }
            return .hello(who: who, mode: mode, viewport: viewport)

        case "control":
            if let holderDict = raw["holder"] as? [String: Any],
               let by = holderDict["by"] as? String {
                return .control(holder: NativeBrowserControlHolder(by: by, who: holderDict["who"] as? String))
            }
            return .control(holder: nil)

        case "tabs":
            let activeId = raw["active"] as? String
            let rawTabs = raw["tabs"] as? [[String: Any]] ?? []
            let nonParked = rawTabs.filter { ($0["parked"] as? Bool) != true }
            let tabsToParse = nonParked.isEmpty ? rawTabs : nonParked
            let parsed = tabsToParse.enumerated().map { index, item in
                let id = (item["target_id"] as? String)
                    ?? (item["id"] as? String)
                    ?? (item["tab"] as? String)
                    ?? "tab-\(index)"
                let url = (item["url"] as? String) ?? ""
                let title = (item["title"] as? String) ?? ""
                let isActive = activeId != nil
                    ? (id == activeId)
                    : ((item["active"] as? Bool) ?? false)
                return RemoteBrowserTab(id: id, title: title, url: url, isActive: isActive)
            }
            return .tabs(parsed)

        case "error":
            return .error(code: raw["code"] as? String, message: raw["message"] as? String)

        default:
            return nil
        }
    }
}

// MARK: - Socket URL & JWT Expiry Helpers

enum NativeBrowserSocketURLBuilder {
    static func build(
        socketURL: String?,
        pageURL: String?,
        token: String?,
        target: String? = nil
    ) -> URL? {
        let resolvedToken = resolveToken(explicitToken: token, pageURL: pageURL)
        guard let resolvedToken, !resolvedToken.isEmpty else { return nil }

        let baseSocketURL: String?
        if let socketURL, !socketURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            baseSocketURL = socketURL.trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            baseSocketURL = deriveSocketURL(fromPageURL: pageURL)
        }

        guard let baseSocketURL,
              var components = URLComponents(string: baseSocketURL),
              components.scheme == "wss" || components.scheme == "ws" else {
            return nil
        }

        var items = (components.queryItems ?? []).filter { $0.name != "token" && $0.name != "target" }
        items.append(URLQueryItem(name: "token", value: resolvedToken))
        if let target, !target.isEmpty {
            items.append(URLQueryItem(name: "target", value: target))
        }
        components.queryItems = items
        components.fragment = nil
        return components.url
    }

    static func resolveToken(explicitToken: String?, pageURL: String?) -> String? {
        if let explicitToken, !explicitToken.isEmpty {
            return explicitToken
        }
        guard let pageURL, let components = URLComponents(string: pageURL) else {
            return nil
        }
        if let queryToken = components.queryItems?.first(where: { $0.name == "token" })?.value,
           !queryToken.isEmpty {
            return queryToken
        }
        if let fragment = components.fragment, !fragment.isEmpty {
            var fragComponents = URLComponents()
            fragComponents.query = fragment
            if let fragToken = fragComponents.queryItems?.first(where: { $0.name == "t" || $0.name == "token" })?.value,
               !fragToken.isEmpty {
                return fragToken
            }
        }
        return nil
    }

    private static func deriveSocketURL(fromPageURL pageURL: String?) -> String? {
        guard let pageURL, var components = URLComponents(string: pageURL) else {
            return nil
        }
        switch components.scheme?.lowercased() {
        case "https": components.scheme = "wss"
        case "http": components.scheme = "ws"
        case "wss", "ws": break
        default: return nil
        }
        var path = components.path
        if path.hasSuffix("/embed/") {
            path.removeLast("/embed/".count)
        } else if path.hasSuffix("/embed") {
            path.removeLast("/embed".count)
        }
        while path.hasSuffix("/") {
            path.removeLast()
        }
        if !path.hasSuffix("/view") {
            path += "/view"
        }
        components.path = path
        components.query = nil
        components.fragment = nil
        return components.string
    }

    static func jwtExpiration(token: String) -> Date? {
        let parts = token.split(separator: ".")
        guard parts.count >= 2 else { return nil }
        var base64 = String(parts[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        while base64.count % 4 != 0 {
            base64.append("=")
        }
        guard let payloadData = Data(base64Encoded: base64),
              let json = try? JSONSerialization.jsonObject(with: payloadData) as? [String: Any],
              let exp = (json["exp"] as? NSNumber)?.doubleValue else {
            return nil
        }
        return Date(timeIntervalSince1970: exp)
    }
}

// MARK: - Coordinate Mapper

enum NativeBrowserCoordinateMapper {
    static func contentRect(forImageSize imageSize: CGSize, in bounds: CGRect) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0,
              bounds.width > 0, bounds.height > 0 else {
            return .zero
        }
        let imageAspect = imageSize.width / imageSize.height
        let boundsAspect = bounds.width / bounds.height

        let drawSize: CGSize
        if imageAspect > boundsAspect {
            drawSize = CGSize(width: bounds.width, height: bounds.width / imageAspect)
        } else {
            drawSize = CGSize(width: bounds.height * imageAspect, height: bounds.height)
        }

        let originX = bounds.midX - drawSize.width * 0.5
        let originY = bounds.midY - drawSize.height * 0.5
        return CGRect(x: originX, y: originY, width: drawSize.width, height: drawSize.height)
    }

    static func toViewport(
        point: CGPoint,
        contentRect: CGRect,
        deviceWidth: Double,
        deviceHeight: Double
    ) -> CGPoint? {
        guard contentRect.width > 0, contentRect.height > 0,
              deviceWidth > 0, deviceHeight > 0 else {
            return nil
        }
        let relX = (point.x - contentRect.minX) / contentRect.width
        let relY = (point.y - contentRect.minY) / contentRect.height
        let clampedX = min(max(relX * deviceWidth, 0), deviceWidth)
        let clampedY = min(max(relY * deviceHeight, 0), deviceHeight)
        return CGPoint(x: clampedX, y: clampedY)
    }
}

// MARK: - Connection State & Stream Client

enum NativeBrowserConnectionState: Equatable, Sendable {
    case idle
    case connecting
    case waitingForFrame
    case streaming
    case reconnecting
    case expired
    case failed(String)

    var statusLabel: String? {
        switch self {
        case .idle, .streaming:
            return nil
        case .connecting:
            return "Connecting native view…"
        case .waitingForFrame:
            return "Waiting for first frame…"
        case .reconnecting:
            return "Reconnecting…"
        case .expired:
            return "This live view session expired."
        case .failed(let message):
            return message
        }
    }
}

@Observable
@MainActor
final class NativeBrowserStreamClient {
    private(set) var connectionState: NativeBrowserConnectionState = .idle
    private(set) var currentImage: CGImage?
    private(set) var frameMetadata: NativeBrowserFrameMetadata?
    private(set) var touchEmulation = false
    private(set) var sessionMode: BrowserControlMode = .view
    private(set) var inControl = false
    private(set) var lastServerError: String?
    private(set) var liveTabs: [RemoteBrowserTab] = []
    private(set) var hasReceivedLiveTabs = false
    var isKeyboardActive = false
    var onTabsUpdated: (([RemoteBrowserTab]) -> Void)?

    @ObservationIgnored private var myWho: String?
    @ObservationIgnored private var holder: NativeBrowserControlHolder?
    @ObservationIgnored private var wantsAutoTakeControl = false
    @ObservationIgnored private var didAttemptAutoTakeControl = false
    @ObservationIgnored private var currentLiveView: RemoteBrowserLiveView?
    @ObservationIgnored private var tokenExpiration: Date?
    @ObservationIgnored private var socketTask: URLSessionWebSocketTask?
    @ObservationIgnored private var receiveTask: Task<Void, Never>?
    @ObservationIgnored private var reconnectTask: Task<Void, Never>?
    @ObservationIgnored private var connectionGeneration: UInt64 = 0
    @ObservationIgnored private var retryAttempt = 0
    @ObservationIgnored private var isDecodingFrame = false
    @ObservationIgnored private var pendingFrame: (generation: UInt64, frame: NativeBrowserBinaryFrame)?
    @ObservationIgnored private var intentionallyDisconnected = false
    @ObservationIgnored private let urlSession: URLSession
    @ObservationIgnored private let decodeQueue = DispatchQueue(
        label: "com.useshoal.demo.native-browser.decode",
        qos: .userInteractive
    )

    init(session: URLSession? = nil) {
        if let session {
            self.urlSession = session
        } else {
            let config = URLSessionConfiguration.default
            config.timeoutIntervalForRequest = 20
            config.waitsForConnectivity = true
            self.urlSession = URLSession(configuration: config)
        }
    }

    var isConnected: Bool {
        socketTask != nil && !intentionallyDisconnected
    }

    func connect(liveView: RemoteBrowserLiveView, target: String? = nil, autoTakeControl: Bool = false) {
        disconnect(resetImage: currentLiveView?.socketURL != liveView.socketURL)
        intentionallyDisconnected = false
        currentLiveView = liveView
        sessionMode = liveView.mode
        wantsAutoTakeControl = autoTakeControl && liveView.mode == .control
        didAttemptAutoTakeControl = false
        lastServerError = nil
        retryAttempt = 0

        if let token = NativeBrowserSocketURLBuilder.resolveToken(
            explicitToken: liveView.token,
            pageURL: liveView.url
        ) {
            tokenExpiration = NativeBrowserSocketURLBuilder.jwtExpiration(token: token)
        } else {
            tokenExpiration = nil
        }

        if let exp = tokenExpiration, Date() >= exp {
            connectionState = .expired
            return
        }

        guard let wsURL = NativeBrowserSocketURLBuilder.build(
            socketURL: liveView.socketURL,
            pageURL: liveView.url,
            token: liveView.token,
            target: target
        ) else {
            connectionState = .failed("Live view did not return a valid socket URL or token.")
            return
        }

        openSocket(url: wsURL)
    }

    func disconnect(resetImage: Bool = false) {
        if inControl, socketTask != nil, !intentionallyDisconnected {
            sendJSON(["type": "release"])
        }
        intentionallyDisconnected = true
        connectionGeneration &+= 1
        reconnectTask?.cancel()
        reconnectTask = nil
        receiveTask?.cancel()
        receiveTask = nil
        pendingFrame = nil
        isDecodingFrame = false
        if let task = socketTask {
            socketTask = nil
            task.cancel(with: .normalClosure, reason: nil)
        }
        myWho = nil
        holder = nil
        inControl = false
        isKeyboardActive = false
        if resetImage {
            currentImage = nil
            frameMetadata = nil
            liveTabs = []
            hasReceivedLiveTabs = false
            connectionState = .idle
        }
    }

    func markActiveTab(_ tabId: String) {
        guard hasReceivedLiveTabs else { return }
        liveTabs = liveTabs.map {
            RemoteBrowserTab(id: $0.id, title: $0.title, url: $0.url, isActive: $0.id == tabId)
        }
    }

    // MARK: - Outgoing Control & Input

    func awaitControlState(_ expected: Bool, timeoutMs: Int = 1500) async -> Bool {
        if inControl == expected { return true }
        let stepMs = 25
        let maxSteps = max(1, timeoutMs / stepMs)
        for _ in 0..<maxSteps {
            if inControl == expected { return true }
            try? await Task.sleep(for: .milliseconds(stepMs))
        }
        return inControl == expected
    }

    func performWithTemporaryRelease(_ work: () async throws -> Void) async throws {
        guard isConnected && inControl else {
            try await work()
            return
        }
        releaseControl()
        _ = await awaitControlState(false, timeoutMs: 1500)
        var thrown: Error?
        do {
            try await work()
        } catch {
            thrown = error
        }
        if isConnected && sessionMode == .control {
            takeControl()
            _ = await awaitControlState(true, timeoutMs: 1500)
        }
        if let thrown {
            throw thrown
        }
    }

    func takeControl() {
        sendJSON(["type": "take"])
    }

    func releaseControl() {
        isKeyboardActive = false
        sendJSON(["type": "release"])
    }

    func navigate(url: String) {
        sendJSON(["type": "navigate", "url": url])
    }

    func goBack() {
        sendJSON(["type": "back"])
    }

    func goForward() {
        sendJSON(["type": "forward"])
    }

    func reload() {
        sendJSON(["type": "reload"])
    }

    func switchTab(target: String) {
        sendJSON(["type": "switch", "target": target])
    }

    func sendTouch(event: String, points: [[String: Any]]) {
        guard inControl, frameMetadata != nil else { return }
        sendJSON([
            "type": "touch",
            "event": event,
            "points": points,
            "modifiers": 0
        ])
    }

    func sendMouse(
        event: String,
        x: Double,
        y: Double,
        button: String = "none",
        clickCount: Int = 0,
        deltaX: Double? = nil,
        deltaY: Double? = nil,
        modifiers: Int = 0
    ) {
        guard inControl, frameMetadata != nil else { return }
        var payload: [String: Any] = [
            "type": "mouse",
            "event": event,
            "x": x,
            "y": y,
            "modifiers": modifiers
        ]
        if event == "mouseWheel" {
            payload["deltaX"] = deltaX ?? 0
            payload["deltaY"] = deltaY ?? 0
        } else {
            payload["button"] = button
            payload["clickCount"] = clickCount
        }
        sendJSON(payload)
    }

    func sendPaste(text: String) {
        guard inControl, !text.isEmpty else { return }
        sendJSON(["type": "paste", "text": text])
    }

    func sendKey(
        down: Bool,
        key: String,
        code: String,
        keyCode: Int,
        text: String,
        modifiers: Int = 0
    ) {
        guard inControl else { return }
        let eventName: String
        if down {
            eventName = text.isEmpty ? "rawKeyDown" : "keyDown"
        } else {
            eventName = "keyUp"
        }
        sendJSON([
            "type": "key",
            "event": eventName,
            "key": key,
            "code": code,
            "text": down ? text : "",
            "keyCode": keyCode,
            "modifiers": modifiers
        ])
    }

    func sendSpecialKey(key: String, code: String, keyCode: Int, text: String) {
        sendKey(down: true, key: key, code: code, keyCode: keyCode, text: text)
        sendKey(down: false, key: key, code: code, keyCode: keyCode, text: "")
    }

    // MARK: - Internal Socket Lifecycle

    private func openSocket(url: URL) {
        connectionGeneration &+= 1
        let gen = connectionGeneration

        if currentImage == nil {
            connectionState = retryAttempt == 0 ? .connecting : .reconnecting
        }

        let task = urlSession.webSocketTask(with: url)
        task.maximumMessageSize = 16 * 1024 * 1024
        socketTask = task
        task.resume()

        receiveTask?.cancel()
        receiveTask = Task { [weak self] in
            guard let self else { return }
            var sawFirstMessage = false
            while !Task.isCancelled {
                do {
                    let message = try await task.receive()
                    guard gen == self.connectionGeneration, !self.intentionallyDisconnected else {
                        return
                    }
                    if !sawFirstMessage {
                        sawFirstMessage = true
                        self.retryAttempt = 0
                        if self.currentImage == nil {
                            self.connectionState = .waitingForFrame
                        }
                    }
                    switch message {
                    case .string(let text):
                        self.handleTextMessage(text)
                    case .data(let data):
                        if let frame = NativeBrowserBinaryFrame.parse(data: data) {
                            self.enqueueFrame(frame, generation: gen)
                        }
                    @unknown default:
                        break
                    }
                } catch {
                    guard gen == self.connectionGeneration, !self.intentionallyDisconnected else {
                        return
                    }
                    self.handleSocketClosed(generation: gen)
                    return
                }
            }
        }
    }

    private func handleTextMessage(_ text: String) {
        guard let event = NativeBrowserServerEvent.parse(text: text) else { return }
        switch event {
        case .hello(let who, let mode, let viewport):
            myWho = who
            sessionMode = mode
            touchEmulation = viewport?.touch ?? false
            if currentImage == nil {
                connectionState = .waitingForFrame
            }
            recomputeControlState()
            if wantsAutoTakeControl && mode == .control && !inControl && !didAttemptAutoTakeControl {
                didAttemptAutoTakeControl = true
                takeControl()
            }
        case .control(let newHolder):
            holder = newHolder
            recomputeControlState()
            if wantsAutoTakeControl && sessionMode == .control && !inControl && !didAttemptAutoTakeControl {
                didAttemptAutoTakeControl = true
                takeControl()
            }
        case .tabs(let tabs):
            liveTabs = tabs
            hasReceivedLiveTabs = true
            onTabsUpdated?(tabs)
        case .error(_, let message):
            let resolved = message?.trimmingCharacters(in: .whitespacesAndNewlines)
            if let resolved, !resolved.isEmpty {
                lastServerError = resolved
                if currentImage == nil {
                    connectionState = .failed(resolved)
                }
            }
        }
    }

    private func recomputeControlState() {
        let next = (holder?.by == "human" && myWho != nil && holder?.who == myWho)
        if inControl != next {
            inControl = next
            if !next {
                isKeyboardActive = false
            }
        }
    }

    private func handleSocketClosed(generation: UInt64) {
        guard generation == connectionGeneration else { return }
        socketTask = nil
        receiveTask = nil

        if let exp = tokenExpiration, Date() >= exp {
            connectionState = .expired
            return
        }
        guard let liveView = currentLiveView,
              let wsURL = NativeBrowserSocketURLBuilder.build(
                  socketURL: liveView.socketURL,
                  pageURL: liveView.url,
                  token: liveView.token
              ) else {
            connectionState = .failed("Connection closed.")
            return
        }

        let delaySeconds = min(10.0, pow(2.0, Double(retryAttempt)))
        retryAttempt += 1
        if currentImage == nil {
            connectionState = .reconnecting
        }

        reconnectTask?.cancel()
        reconnectTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delaySeconds))
            guard !Task.isCancelled, let self, !self.intentionallyDisconnected else { return }
            if let exp = self.tokenExpiration, Date() >= exp {
                self.connectionState = .expired
                return
            }
            self.openSocket(url: wsURL)
        }
    }

    private func enqueueFrame(_ frame: NativeBrowserBinaryFrame, generation: UInt64) {
        if isDecodingFrame {
            pendingFrame = (generation: generation, frame: frame)
            return
        }
        isDecodingFrame = true
        let jpegData = frame.jpegData
        let header = frame.header

        decodeQueue.async { [weak self] in
            let image = Self.decodeJPEG(jpegData)
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.finishDecoding(image: image, header: header, generation: generation)
            }
        }
    }

    private func finishDecoding(image: CGImage?, header: NativeBrowserFrameHeader, generation: UInt64) {
        guard generation == connectionGeneration else {
            isDecodingFrame = false
            pendingFrame = nil
            return
        }

        if let image {
            frameMetadata = header.metadata
            currentImage = image
            lastServerError = nil
            if connectionState != .streaming {
                connectionState = .streaming
            }
        }

        sendJSON(["type": "ack", "id": header.id.jsonObject])
        isDecodingFrame = false

        if let next = pendingFrame {
            pendingFrame = nil
            enqueueFrame(next.frame, generation: next.generation)
        }
    }

    nonisolated private static func decodeJPEG(_ data: Data) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return nil
        }
        let options: [CFString: Any] = [
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceShouldAllowFloat: false
        ]
        return CGImageSourceCreateImageAtIndex(source, 0, options as CFDictionary)
    }

    private func sendJSON(_ object: [String: Any]) {
        guard let task = socketTask,
              !intentionallyDisconnected,
              JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object),
              let text = String(data: data, encoding: .utf8) else {
            return
        }
        task.send(.string(text)) { _ in }
    }
}

// MARK: - Native UIKit Canvas (CALayer + Multi-Touch + UIKeyInput)

final class NativeBrowserCanvasUIView: UIView, UIKeyInput, UITextInputTraits {
    weak var streamClient: NativeBrowserStreamClient?
    var onKeyboardStateChanged: ((Bool) -> Void)?
    var onTapWhileWatching: (() -> Void)?

    private let frameLayer = CALayer()
    private var touchIDs: [ObjectIdentifier: UInt32] = [:]
    private var nextTouchID: UInt32 = 1
    private var singleTouchState: (start: CGPoint, last: CGPoint, moved: Bool)?
    private var watchTapStart: CGPoint?
    private var currentImageSize: CGSize = .zero
    private let touchSlop: CGFloat = 6.0

    private lazy var accessoryToolbar: UIToolbar = {
        let bar = UIToolbar(frame: CGRect(x: 0, y: 0, width: UIScreen.main.bounds.width, height: 46))
        bar.barStyle = .black
        bar.isTranslucent = true
        bar.tintColor = .white

        let pasteBtn = UIBarButtonItem(
            image: UIImage(systemName: "doc.on.clipboard"),
            style: .plain,
            target: self,
            action: #selector(handleAccessoryPaste)
        )
        pasteBtn.accessibilityLabel = "Paste"
        let fixedSpace = UIBarButtonItem(barButtonSystemItem: .fixedSpace, target: nil, action: nil)
        fixedSpace.width = 6

        let tabBtn = UIBarButtonItem(
            title: "Tab",
            style: .plain,
            target: self,
            action: #selector(handleAccessoryTab)
        )
        let escBtn = UIBarButtonItem(
            title: "Esc",
            style: .plain,
            target: self,
            action: #selector(handleAccessoryEsc)
        )
        let flex = UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil)
        let doneBtn = UIBarButtonItem(
            title: "Done",
            style: .done,
            target: self,
            action: #selector(handleAccessoryDone)
        )

        bar.items = [pasteBtn, fixedSpace, tabBtn, fixedSpace, escBtn, flex, doneBtn]
        bar.sizeToFit()
        return bar
    }()

    // MARK: UITextInputTraits
    var autocorrectionType: UITextAutocorrectionType = .no
    var autocapitalizationType: UITextAutocapitalizationType = .none
    var spellCheckingType: UITextSpellCheckingType = .no
    var smartQuotesType: UITextSmartQuotesType = .no
    var smartDashesType: UITextSmartDashesType = .no
    var keyboardAppearance: UIKeyboardAppearance = .dark
    var returnKeyType: UIReturnKeyType = .default

    override var inputAccessoryView: UIView? { accessoryToolbar }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        isMultipleTouchEnabled = true
        isExclusiveTouch = true
        isUserInteractionEnabled = true

        frameLayer.contentsGravity = .resizeAspect
        frameLayer.magnificationFilter = .linear
        frameLayer.minificationFilter = .linear
        layer.addSublayer(frameLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var canBecomeFirstResponder: Bool {
        streamClient?.inControl == true
    }

    override func becomeFirstResponder() -> Bool {
        let became = super.becomeFirstResponder()
        if became {
            onKeyboardStateChanged?(true)
        }
        return became
    }

    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned {
            onKeyboardStateChanged?(false)
        }
        return resigned
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateFrameLayerLayout()
    }

    func updateImage(_ image: CGImage?) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let image {
            currentImageSize = CGSize(width: image.width, height: image.height)
            frameLayer.contents = image
            updateFrameLayerLayout()
        } else {
            currentImageSize = .zero
            frameLayer.contents = nil
        }
        CATransaction.commit()
    }

    private func updateFrameLayerLayout() {
        guard currentImageSize.width > 0, currentImageSize.height > 0 else {
            frameLayer.frame = bounds
            return
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        frameLayer.frame = NativeBrowserCoordinateMapper.contentRect(
            forImageSize: currentImageSize,
            in: bounds
        )
        CATransaction.commit()
    }

    private var activeContentRect: CGRect {
        let rect = NativeBrowserCoordinateMapper.contentRect(
            forImageSize: currentImageSize,
            in: bounds
        )
        return rect.isEmpty ? bounds : rect
    }

    private func mappedPoint(for point: CGPoint) -> CGPoint? {
        guard let meta = streamClient?.frameMetadata else { return nil }
        return NativeBrowserCoordinateMapper.toViewport(
            point: point,
            contentRect: activeContentRect,
            deviceWidth: meta.deviceWidth,
            deviceHeight: meta.deviceHeight
        )
    }

    private func serializedTouches<S: Sequence>(_ touches: S) -> [[String: Any]] where S.Element == UITouch {
        var points: [[String: Any]] = []
        for touch in touches {
            let key = ObjectIdentifier(touch)
            let id: UInt32
            if let existing = touchIDs[key] {
                id = existing
            } else {
                id = nextTouchID
                nextTouchID &+= 1
                if nextTouchID == 0 { nextTouchID = 1 }
                touchIDs[key] = id
            }
            guard let mapped = mappedPoint(for: touch.location(in: self)) else { continue }
            var dict: [String: Any] = [
                "id": id,
                "x": mapped.x,
                "y": mapped.y
            ]
            let radius = min(max(Double(touch.majorRadius), 0), 100)
            if radius > 0 {
                dict["radiusX"] = radius
                dict["radiusY"] = radius
            }
            if touch.maximumPossibleForce > 0 {
                let normalizedForce = min(max(Double(touch.force / touch.maximumPossibleForce), 0), 1)
                if normalizedForce > 0 {
                    dict["force"] = normalizedForce
                }
            }
            points.append(dict)
        }
        return points
    }

    // MARK: Touch Handling

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let client = streamClient, client.inControl, client.frameMetadata != nil else {
            watchTapStart = touches.count == 1 ? touches.first?.location(in: self) : nil
            return
        }
        watchTapStart = nil
        let viewTouches = event?.touches(for: self) ?? touches
        if client.touchEmulation {
            let active = viewTouches.filter {
                $0.phase == .began || $0.phase == .moved || $0.phase == .stationary
            }
            let points = serializedTouches(active)
            if !points.isEmpty {
                client.sendTouch(event: "touchStart", points: points)
            }
            return
        }

        guard viewTouches.count == 1, let first = touches.first else {
            singleTouchState = nil
            return
        }
        let loc = first.location(in: self)
        singleTouchState = (start: loc, last: loc, moved: false)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let client = streamClient, client.inControl, client.frameMetadata != nil else {
            return
        }
        let viewTouches = event?.touches(for: self) ?? touches
        if client.touchEmulation {
            let active = viewTouches.filter {
                $0.phase == .began || $0.phase == .moved || $0.phase == .stationary
            }
            let points = serializedTouches(active)
            if !points.isEmpty {
                client.sendTouch(event: "touchMove", points: points)
            }
            return
        }

        guard var state = singleTouchState,
              let first = touches.first else {
            return
        }
        let loc = first.location(in: self)
        let dx = loc.x - state.start.x
        let dy = loc.y - state.start.y
        if !state.moved && hypot(dx, dy) > touchSlop {
            state.moved = true
        }
        if state.moved, let mapped = mappedPoint(for: loc) {
            client.sendMouse(
                event: "mouseWheel",
                x: mapped.x,
                y: mapped.y,
                deltaX: Double((state.last.x - loc.x) * 2),
                deltaY: Double((state.last.y - loc.y) * 2)
            )
            state.last = loc
        }
        singleTouchState = state
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let client = streamClient, client.inControl, client.frameMetadata != nil else {
            for touch in touches { touchIDs.removeValue(forKey: ObjectIdentifier(touch)) }
            singleTouchState = nil
            if streamClient?.inControl == false,
               let start = watchTapStart,
               let end = touches.first?.location(in: self),
               hypot(end.x - start.x, end.y - start.y) <= touchSlop {
                onTapWhileWatching?()
            }
            watchTapStart = nil
            return
        }
        watchTapStart = nil
        if client.touchEmulation {
            let viewTouches = event?.touches(for: self) ?? touches
            let remaining: [UITouch] = viewTouches.filter {
                !touches.contains($0) && $0.phase != .ended && $0.phase != .cancelled
            }
            for touch in touches { touchIDs.removeValue(forKey: ObjectIdentifier(touch)) }
            if remaining.isEmpty {
                client.sendTouch(event: "touchEnd", points: [])
            } else {
                client.sendTouch(event: "touchMove", points: serializedTouches(remaining))
            }
            return
        }

        defer { singleTouchState = nil }
        guard let state = singleTouchState, !state.moved,
              let mapped = mappedPoint(for: state.last) else {
            return
        }
        client.sendMouse(event: "mouseMoved", x: mapped.x, y: mapped.y, button: "none", clickCount: 0)
        client.sendMouse(event: "mousePressed", x: mapped.x, y: mapped.y, button: "left", clickCount: 1)
        client.sendMouse(event: "mouseReleased", x: mapped.x, y: mapped.y, button: "left", clickCount: 1)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        watchTapStart = nil
        guard let client = streamClient, client.inControl, client.frameMetadata != nil else {
            for touch in touches { touchIDs.removeValue(forKey: ObjectIdentifier(touch)) }
            singleTouchState = nil
            return
        }
        if client.touchEmulation {
            let viewTouches = event?.touches(for: self) ?? touches
            let remaining: [UITouch] = viewTouches.filter {
                !touches.contains($0) && $0.phase != .ended && $0.phase != .cancelled
            }
            for touch in touches { touchIDs.removeValue(forKey: ObjectIdentifier(touch)) }
            if remaining.isEmpty {
                client.sendTouch(event: "touchCancel", points: [])
            } else {
                client.sendTouch(event: "touchMove", points: serializedTouches(remaining))
            }
            return
        }
        singleTouchState = nil
    }

    // MARK: UIKeyInput

    var hasText: Bool { true }

    func insertText(_ text: String) {
        guard let client = streamClient, client.inControl else { return }
        if text == "\n" || text == "\r" {
            client.sendSpecialKey(key: "Enter", code: "Enter", keyCode: 13, text: "\r")
        } else if text == "\t" {
            client.sendSpecialKey(key: "Tab", code: "Tab", keyCode: 9, text: "")
        } else if !text.isEmpty {
            client.sendPaste(text: text)
        }
    }

    func deleteBackward() {
        streamClient?.sendSpecialKey(key: "Backspace", code: "Backspace", keyCode: 8, text: "")
    }

    // MARK: Hardware Keyboard Support

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        guard let client = streamClient, client.inControl else {
            super.pressesBegan(presses, with: event)
            return
        }
        var handled = false
        for press in presses {
            guard let uiKey = press.key else { continue }
            switch uiKey.keyCode {
            case .keyboardEscape:
                client.sendSpecialKey(key: "Escape", code: "Escape", keyCode: 27, text: "")
                handled = true
            case .keyboardTab:
                client.sendSpecialKey(key: "Tab", code: "Tab", keyCode: 9, text: "")
                handled = true
            case .keyboardUpArrow:
                client.sendSpecialKey(key: "ArrowUp", code: "ArrowUp", keyCode: 38, text: "")
                handled = true
            case .keyboardDownArrow:
                client.sendSpecialKey(key: "ArrowDown", code: "ArrowDown", keyCode: 40, text: "")
                handled = true
            case .keyboardLeftArrow:
                client.sendSpecialKey(key: "ArrowLeft", code: "ArrowLeft", keyCode: 37, text: "")
                handled = true
            case .keyboardRightArrow:
                client.sendSpecialKey(key: "ArrowRight", code: "ArrowRight", keyCode: 39, text: "")
                handled = true
            default:
                break
            }
        }
        if !handled {
            super.pressesBegan(presses, with: event)
        }
    }

    // MARK: Accessory Actions

    @objc private func handleAccessoryPaste() {
        guard let text = UIPasteboard.general.string, !text.isEmpty else { return }
        streamClient?.sendPaste(text: text)
    }

    @objc private func handleAccessoryTab() {
        streamClient?.sendSpecialKey(key: "Tab", code: "Tab", keyCode: 9, text: "")
    }

    @objc private func handleAccessoryEsc() {
        streamClient?.sendSpecialKey(key: "Escape", code: "Escape", keyCode: 27, text: "")
    }

    @objc private func handleAccessoryDone() {
        _ = resignFirstResponder()
    }
}

// MARK: - SwiftUI Bridge

struct NativeBrowserCanvasView: UIViewRepresentable {
    let streamClient: NativeBrowserStreamClient
    @Binding var isKeyboardPresented: Bool
    var onTapWhileWatching: (() -> Void)? = nil

    func makeUIView(context: Context) -> NativeBrowserCanvasUIView {
        let view = NativeBrowserCanvasUIView()
        view.streamClient = streamClient
        view.onTapWhileWatching = onTapWhileWatching
        view.onKeyboardStateChanged = { [weak streamClient] active in
            streamClient?.isKeyboardActive = active
            if self.isKeyboardPresented != active {
                DispatchQueue.main.async {
                    self.isKeyboardPresented = active
                }
            }
        }
        view.updateImage(streamClient.currentImage)
        return view
    }

    func updateUIView(_ uiView: NativeBrowserCanvasUIView, context: Context) {
        uiView.streamClient = streamClient
        uiView.onTapWhileWatching = onTapWhileWatching
        uiView.onKeyboardStateChanged = { [weak streamClient] active in
            streamClient?.isKeyboardActive = active
            if self.isKeyboardPresented != active {
                DispatchQueue.main.async {
                    self.isKeyboardPresented = active
                }
            }
        }
        uiView.updateImage(streamClient.currentImage)

        let shouldBeFirstResponder = isKeyboardPresented && streamClient.inControl
        if shouldBeFirstResponder && !uiView.isFirstResponder {
            DispatchQueue.main.async {
                _ = uiView.becomeFirstResponder()
            }
        } else if !shouldBeFirstResponder && uiView.isFirstResponder {
            DispatchQueue.main.async {
                _ = uiView.resignFirstResponder()
            }
        }
    }
}
