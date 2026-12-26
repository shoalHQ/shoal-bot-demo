import XCTest
@testable import ShoalBot

final class MessageFileExtractorTests: XCTestCase {
    func testExtractsBacktickMarkdownAndExplicitPaths() {
        let text = """
        Done — regenerated as `hackernews/hn-digest-2026-12-25-v2.pdf` (49.5 KB) and emailed it to karthik@kloudlite.io.
        See also ![chart](charts/q4-summary.png) and [spec](/docs/product-spec.docx).
        External link: https://example.com/public/whitepaper.pdf
        """

        let files = MessageFileExtractor.extract(
            text: text,
            explicitFiles: ["uploads/receipt.jpg", "hackernews/hn-digest-2026-12-25-v2.pdf"]
        )

        XCTAssertEqual(files.map(\.path), [
            "uploads/receipt.jpg",
            "hackernews/hn-digest-2026-12-25-v2.pdf",
            "charts/q4-summary.png",
            "docs/product-spec.docx"
        ])
        XCTAssertEqual(files[0].category, .image)
        XCTAssertEqual(files[1].category, .pdf)
        XCTAssertEqual(files[2].category, .image)
        XCTAssertEqual(files[3].category, .document)
    }

    func testSkipsEmailsUrlsAndTraversal() {
        let text = "Contact admin@useshoal.com or visit https://dev.useshoal.com/docs/guide.pdf or ../../secret.txt"
        let files = MessageFileExtractor.extract(text: text)
        XCTAssertTrue(files.isEmpty)
    }
}
