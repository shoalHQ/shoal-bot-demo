import XCTest
@testable import ShoalBot

final class NativeBrowserProtocolTests: XCTestCase {
    private func makeBinaryFrame(headerJSON: String, jpegBytes: [UInt8]) -> Data {
        let headerData = Data(headerJSON.utf8)
        var length = UInt32(headerData.count).bigEndian
        var packet = Data(bytes: &length, count: 4)
        packet.append(headerData)
        packet.append(contentsOf: jpegBytes)
        return packet
    }

    func testBinaryFrameParsesIntAndStringIDs() {
        let jpeg: [UInt8] = [0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0xFF, 0xD9]

        let intPacket = makeBinaryFrame(
            headerJSON: #"{"id":42,"metadata":{"deviceWidth":390,"deviceHeight":844,"pageScaleFactor":2}}"#,
            jpegBytes: jpeg
        )
        let parsedInt = NativeBrowserBinaryFrame.parse(data: intPacket)
        XCTAssertNotNil(parsedInt)
        XCTAssertEqual(parsedInt?.header.id, .int(42))
        XCTAssertEqual(parsedInt?.header.metadata.deviceWidth, 390)
        XCTAssertEqual(parsedInt?.header.metadata.deviceHeight, 844)
        XCTAssertEqual(parsedInt?.jpegData, Data(jpeg))

        let strPacket = makeBinaryFrame(
            headerJSON: #"{"id":"frame-abc","metadata":{"deviceWidth":412,"deviceHeight":915}}"#,
            jpegBytes: jpeg
        )
        let parsedStr = NativeBrowserBinaryFrame.parse(data: strPacket)
        XCTAssertNotNil(parsedStr)
        XCTAssertEqual(parsedStr?.header.id, .string("frame-abc"))
        XCTAssertEqual(parsedStr?.header.metadata.deviceWidth, 412)
        XCTAssertEqual(parsedStr?.jpegData, Data(jpeg))
    }

    func testBinaryFrameRejectsTruncatedAndMalformedData() {
        XCTAssertNil(NativeBrowserBinaryFrame.parse(data: Data()))
        XCTAssertNil(NativeBrowserBinaryFrame.parse(data: Data([0, 0, 0])))

        // Declared header length exceeds buffer
        let tooShort = Data([0, 0, 0, 50, 0x7B, 0x7D])
        XCTAssertNil(NativeBrowserBinaryFrame.parse(data: tooShort))

        // Header matches exact end with zero JPEG bytes
        let emptyJPEG = makeBinaryFrame(
            headerJSON: #"{"id":1,"metadata":{"deviceWidth":390,"deviceHeight":844}}"#,
            jpegBytes: []
        )
        XCTAssertNil(NativeBrowserBinaryFrame.parse(data: emptyJPEG))

        // Invalid JSON header
        let badJSON = makeBinaryFrame(headerJSON: "not-json", jpegBytes: [0xFF, 0xD8, 0xFF, 0xD9])
        XCTAssertNil(NativeBrowserBinaryFrame.parse(data: badJSON))

        // Slice with non-zero startIndex
        let valid = makeBinaryFrame(
            headerJSON: #"{"id":7,"metadata":{"deviceWidth":390,"deviceHeight":844}}"#,
            jpegBytes: [0xFF, 0xD8, 0xFF, 0xD9]
        )
        let prefixed = Data([0xAA, 0xBB]) + valid
        let sliced = prefixed[2..<prefixed.endIndex]
        XCTAssertEqual(NativeBrowserBinaryFrame.parse(data: sliced)?.header.id, .int(7))
    }

    func testServerEventDecoding() {
        let hello = NativeBrowserServerEvent.parse(
            text: #"{"type":"hello","who":"human-1","mode":"control","viewport":{"width":390,"height":844,"mobile":true,"touch":true,"scale":2}}"#
        )
        XCTAssertEqual(
            hello,
            .hello(
                who: "human-1",
                mode: .control,
                viewport: BrowserViewport(width: 390, height: 844, mobile: true, touch: true, scale: 2.0)
            )
        )

        let controlTaken = NativeBrowserServerEvent.parse(
            text: #"{"type":"control","holder":{"by":"human","who":"human-1"}}"#
        )
        XCTAssertEqual(
            controlTaken,
            .control(holder: NativeBrowserControlHolder(by: "human", who: "human-1"))
        )

        let controlReleased = NativeBrowserServerEvent.parse(
            text: #"{"type":"control","holder":null}"#
        )
        XCTAssertEqual(controlReleased, .control(holder: nil))

        let tabsEvent = NativeBrowserServerEvent.parse(
            text: #"{"type":"tabs","tabs":[{"target_id":"PARKED_1","url":"https://news.ycombinator.com/","title":"Hacker News","parked":true},{"target_id":"DCAEF9F5","url":"https://www.linkedin.com/login","title":"LinkedIn","parked":false},{"target_id":"B2","url":"https://example.com/","title":"Example"}],"active":"DCAEF9F5"}"#
        )
        XCTAssertEqual(
            tabsEvent,
            .tabs([
                RemoteBrowserTab(id: "DCAEF9F5", title: "LinkedIn", url: "https://www.linkedin.com/login", isActive: true),
                RemoteBrowserTab(id: "B2", title: "Example", url: "https://example.com/", isActive: false)
            ])
        )

        let allParkedEvent = NativeBrowserServerEvent.parse(
            text: #"{"type":"tabs","tabs":[{"target_id":"P1","url":"https://example.com/","title":"Parked","parked":true}],"active":"P1"}"#
        )
        XCTAssertEqual(
            allParkedEvent,
            .tabs([
                RemoteBrowserTab(id: "P1", title: "Parked", url: "https://example.com/", isActive: true)
            ])
        )

        let errorEvent = NativeBrowserServerEvent.parse(
            text: #"{"type":"error","code":"expired","message":"Token expired"}"#
        )
        XCTAssertEqual(errorEvent, .error(code: "expired", message: "Token expired"))
    }

    func testCoordinateMapperAspectFitAndClamping() {
        // Portrait image (390x780 = 1:2) inside wider container (390x390) -> pillarboxed
        let rect = NativeBrowserCoordinateMapper.contentRect(
            forImageSize: CGSize(width: 390, height: 780),
            in: CGRect(x: 0, y: 0, width: 390, height: 390)
        )
        XCTAssertEqual(rect.width, 195, accuracy: 0.01)
        XCTAssertEqual(rect.height, 390, accuracy: 0.01)
        XCTAssertEqual(rect.minX, 97.5, accuracy: 0.01)

        // Center maps to exact center of viewport
        let center = NativeBrowserCoordinateMapper.toViewport(
            point: CGPoint(x: 195, y: 195),
            contentRect: rect,
            deviceWidth: 390,
            deviceHeight: 780
        )
        XCTAssertEqual(center?.x ?? -1, 195, accuracy: 0.01)
        XCTAssertEqual(center?.y ?? -1, 390, accuracy: 0.01)

        // Points outside content rect clamp cleanly
        let clampedLow = NativeBrowserCoordinateMapper.toViewport(
            point: CGPoint(x: 0, y: -20),
            contentRect: rect,
            deviceWidth: 390,
            deviceHeight: 780
        )
        XCTAssertEqual(clampedLow, CGPoint(x: 0, y: 0))

        let clampedHigh = NativeBrowserCoordinateMapper.toViewport(
            point: CGPoint(x: 500, y: 500),
            contentRect: rect,
            deviceWidth: 390,
            deviceHeight: 780
        )
        XCTAssertEqual(clampedHigh, CGPoint(x: 390, y: 780))
    }

    func testSocketURLBuilderAndFragmentFallback() {
        let direct = NativeBrowserSocketURLBuilder.build(
            socketURL: "wss://ws.example.com/browser/ss-1/view",
            pageURL: "https://ws.example.com/browser/ss-1",
            token: "abc.def.ghi",
            target: "tab-2"
        )
        XCTAssertNotNil(direct)
        let components = URLComponents(url: direct!, resolvingAgainstBaseURL: false)
        XCTAssertEqual(components?.scheme, "wss")
        XCTAssertEqual(components?.path, "/browser/ss-1/view")
        XCTAssertEqual(components?.queryItems?.first(where: { $0.name == "token" })?.value, "abc.def.ghi")
        XCTAssertEqual(components?.queryItems?.first(where: { $0.name == "target" })?.value, "tab-2")

        // Fallback derives socket_url and token from embed URL fragment
        let derived = NativeBrowserSocketURLBuilder.build(
            socketURL: nil,
            pageURL: "https://ws.example.com/browser/ss-2/embed#t=frag.tok.val",
            token: nil
        )
        XCTAssertNotNil(derived)
        let dComp = URLComponents(url: derived!, resolvingAgainstBaseURL: false)
        XCTAssertEqual(dComp?.scheme, "wss")
        XCTAssertEqual(dComp?.path, "/browser/ss-2/view")
        XCTAssertEqual(dComp?.queryItems?.first(where: { $0.name == "token" })?.value, "frag.tok.val")
    }

    func testRemoteBrowserLiveViewDecodesV0310Fields() throws {
        let json = """
        {
          "url": "https://ws-centralindia-k3s.khost.dev/browser/ss-123",
          "socket_url": "wss://ws-centralindia-k3s.khost.dev/browser/ss-123/view",
          "token": "jwt.payload.sig",
          "mode": "control",
          "expires_at": 1798223200,
          "viewport": {
            "width": 390,
            "height": 844,
            "mobile": true,
            "touch": true,
            "scale": 2
          },
          "restarted": true
        }
        """.data(using: .utf8)!

        let decoded = try JSONDecoder().decode(RemoteBrowserLiveView.self, from: json)
        XCTAssertEqual(decoded.socketURL, "wss://ws-centralindia-k3s.khost.dev/browser/ss-123/view")
        XCTAssertEqual(decoded.token, "jwt.payload.sig")
        XCTAssertEqual(decoded.mode, .control)
        XCTAssertEqual(decoded.expiresAt, "1798223200")
        XCTAssertEqual(decoded.restarted, true)
        XCTAssertEqual(
            decoded.viewport,
            BrowserViewport(width: 390, height: 844, mobile: true, touch: true, scale: 2.0)
        )
    }
}
