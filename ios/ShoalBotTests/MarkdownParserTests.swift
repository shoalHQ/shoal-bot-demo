import XCTest
@testable import ShoalBot

final class MarkdownParserTests: XCTestCase {
    func testParsesHeadingsParagraphsAndDividers() {
        let md = """
        # Title

        ## Challenges and Promise

        Some body text.

        ---

        ### Conclusion
        """

        let blocks = MarkdownBlockParser.parse(md)
        XCTAssertEqual(blocks, [
            .heading(level: 1, text: "Title"),
            .heading(level: 2, text: "Challenges and Promise"),
            .paragraph("Some body text."),
            .divider,
            .heading(level: 3, text: "Conclusion")
        ])
    }

    func testParsesBulletAndNumberedListsWithIndent() {
        let md = """
        - First item
          - Nested item
        1. Step one
        2) Step two
        """

        let blocks = MarkdownBlockParser.parse(md)
        XCTAssertEqual(blocks, [
            .bulletItem(indent: 0, text: "First item"),
            .bulletItem(indent: 1, text: "Nested item"),
            .numberedItem(indent: 0, number: "1", text: "Step one"),
            .numberedItem(indent: 0, number: "2", text: "Step two")
        ])
    }

    func testParsesClosedAndStreamingUnclosedCodeBlocks() {
        let closed = """
        ```swift
        let x = 1
        ```
        """
        XCTAssertEqual(MarkdownBlockParser.parse(closed), [
            .codeBlock(language: "swift", code: "let x = 1")
        ])

        let unclosed = """
        ```python
        print("hello")
        """
        XCTAssertEqual(MarkdownBlockParser.parse(unclosed), [
            .codeBlock(language: "python", code: "print(\"hello\")")
        ])
    }

    func testParsesBlockquotesAndTables() {
        let md = """
        > Line one
        > Line two

        | Name | Role |
        | --- | --- |
        | Shoal | Bot |
        | DeepSeek | Model |
        """

        let blocks = MarkdownBlockParser.parse(md)
        XCTAssertEqual(blocks, [
            .blockquote("Line one\nLine two"),
            .table(
                headers: ["Name", "Role"],
                alignments: [.leading, .leading],
                rows: [
                    ["Shoal", "Bot"],
                    ["DeepSeek", "Model"]
                ]
            )
        ])
    }

    func testTableColumnWidthsAlignmentsAndLinkTextStripping() {
        XCTAssertEqual(
            MarkdownTableLayout.visibleText("[Open-source AI](https://very-long-url.example.com/a/b/c)"),
            "Open-source AI"
        )

        let md = """
        | # | Story | Points | Comments |
        | :--- | :--- | ---: | ---: |
        | 1 | [Open-source AI backers are organizing for a Washington fight](https://example.com/article) | 1614 | 562 |
        | 10 | [Regolith: desktop environment for Debian/Ubuntu](https://example.com/regolith) | 43 | 12 |
        """

        let blocks = MarkdownBlockParser.parse(md)
        guard case .table(let headers, let alignments, let rows) = blocks.first else {
            return XCTFail("Expected table block")
        }

        XCTAssertEqual(alignments, [.leading, .leading, .trailing, .trailing])

        // Verify all 4 columns fit edge-to-edge on iPhone 16 Pro Max (346pt) and iPhone 17 (308pt)
        let widthsProMax = MarkdownTableLayout.columnWidths(headers: headers, rows: rows, availableWidth: 346)
        XCTAssertEqual(widthsProMax.count, 4)
        XCTAssertLessThanOrEqual(widthsProMax.reduce(0, +), 347)
        XCTAssertGreaterThanOrEqual(widthsProMax[1], 130)

        let widths17 = MarkdownTableLayout.columnWidths(headers: headers, rows: rows, availableWidth: 308)
        XCTAssertEqual(widths17.count, 4)
        XCTAssertLessThanOrEqual(widths17.reduce(0, +), 309)
        XCTAssertGreaterThanOrEqual(widths17[1], 130)

        // Ensure "#" inner width strictly fits "10" on a single line (no 1/0 wrap)
        let hashInnerWidth = widths17[0] - MarkdownTableLayout.cellHorizontalPadding * 2
        let tenWidth = MarkdownTableLayout.measuredWidth("10", font: MarkdownTableLayout.bodyFont)
        XCTAssertGreaterThan(hashInnerWidth, tenWidth)

        XCTAssertTrue(MarkdownTableLayout.isNumericColumn(rows: rows, column: 2))
        XCTAssertTrue(MarkdownTableLayout.isNumericColumn(rows: rows, column: 3))
        XCTAssertFalse(MarkdownTableLayout.isNumericColumn(rows: rows, column: 1))
    }

    func testInlineAttributedHandlesFormattingAndPartialMarkdown() {
        let styled = MarkdownMessageView.inlineAttributed("Hello **bold** and *italic* and `code`")
        XCTAssertEqual(String(styled.characters), "Hello bold and italic and code")

        let partial = MarkdownMessageView.inlineAttributed("Streaming **unclosed")
        XCTAssertTrue(String(partial.characters).contains("unclosed"))
    }
}
