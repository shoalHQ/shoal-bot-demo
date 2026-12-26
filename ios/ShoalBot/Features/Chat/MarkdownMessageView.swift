import SwiftUI
import UIKit

// MARK: - Block AST

enum MarkdownColumnAlignment: Equatable, Sendable {
    case leading
    case center
    case trailing
}

enum MarkdownBlock: Equatable, Sendable {
    case heading(level: Int, text: String)
    case paragraph(String)
    case codeBlock(language: String?, code: String)
    case bulletItem(indent: Int, text: String)
    case numberedItem(indent: Int, number: String, text: String)
    case blockquote(String)
    case divider
    case table(headers: [String], alignments: [MarkdownColumnAlignment], rows: [[String]])
}

// MARK: - Single-pass Parser (streaming-safe)

enum MarkdownBlockParser {
    static func parse(_ raw: String) -> [MarkdownBlock] {
        guard !raw.isEmpty else { return [] }
        let normalized = raw.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let lines = normalized.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)

        var blocks: [MarkdownBlock] = []
        var paragraphBuffer: [String] = []
        var i = 0

        func flushParagraph() {
            guard !paragraphBuffer.isEmpty else { return }
            blocks.append(.paragraph(paragraphBuffer.joined(separator: "\n")))
            paragraphBuffer.removeAll(keepingCapacity: true)
        }

        while i < lines.count {
            let line = lines[i]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            // Blank line
            if trimmed.isEmpty {
                flushParagraph()
                i += 1
                continue
            }

            // Fenced code block (``` or ~~~), streaming-safe if unclosed
            if let fence = parseFenceHeader(trimmed) {
                flushParagraph()
                var codeLines: [String] = []
                i += 1
                while i < lines.count {
                    let candidate = lines[i].trimmingCharacters(in: .whitespaces)
                    if isFenceClose(candidate, marker: fence.marker, minLength: fence.length) {
                        i += 1
                        break
                    }
                    codeLines.append(lines[i])
                    i += 1
                }
                blocks.append(.codeBlock(language: fence.language, code: codeLines.joined(separator: "\n")))
                continue
            }

            // Horizontal rule (---, ***, ___)
            if isHorizontalRule(trimmed) {
                flushParagraph()
                blocks.append(.divider)
                i += 1
                continue
            }

            // ATX heading (# ... ######)
            if let heading = parseHeading(trimmed) {
                flushParagraph()
                blocks.append(.heading(level: heading.level, text: heading.text))
                i += 1
                continue
            }

            // Pipe table (header row followed by separator row)
            if trimmed.contains("|"), i + 1 < lines.count, isTableSeparator(lines[i + 1]) {
                flushParagraph()
                let headers = splitTableRow(trimmed)
                let alignments = parseTableAlignments(lines[i + 1], count: headers.count)
                i += 2
                var rows: [[String]] = []
                while i < lines.count {
                    let rowTrimmed = lines[i].trimmingCharacters(in: .whitespaces)
                    if rowTrimmed.isEmpty || !rowTrimmed.contains("|") {
                        break
                    }
                    rows.append(splitTableRow(rowTrimmed))
                    i += 1
                }
                blocks.append(.table(headers: headers, alignments: alignments, rows: rows))
                continue
            }

            // Blockquote (> ...)
            if trimmed.hasPrefix(">") {
                flushParagraph()
                var quoteLines: [String] = []
                while i < lines.count {
                    let qTrimmed = lines[i].trimmingCharacters(in: .whitespaces)
                    guard qTrimmed.hasPrefix(">") else { break }
                    var content = String(qTrimmed.dropFirst())
                    if content.hasPrefix(" ") {
                        content.removeFirst()
                    }
                    quoteLines.append(content)
                    i += 1
                }
                blocks.append(.blockquote(quoteLines.joined(separator: "\n")))
                continue
            }

            // Bullet list item (-, *, +, •)
            if let bullet = parseBulletItem(line) {
                flushParagraph()
                blocks.append(.bulletItem(indent: bullet.indent, text: bullet.text))
                i += 1
                continue
            }

            // Numbered list item (1. or 1))
            if let numbered = parseNumberedItem(line) {
                flushParagraph()
                blocks.append(.numberedItem(indent: numbered.indent, number: numbered.number, text: numbered.text))
                i += 1
                continue
            }

            // Regular paragraph line
            paragraphBuffer.append(line)
            i += 1
        }

        flushParagraph()
        return blocks
    }

    private static func leadingSpaceCount(_ line: String) -> Int {
        var count = 0
        for ch in line {
            if ch == " " {
                count += 1
            } else if ch == "\t" {
                count += 2
            } else {
                break
            }
        }
        return count
    }

    private static func parseFenceHeader(_ trimmed: String) -> (marker: Character, length: Int, language: String?)? {
        guard let first = trimmed.first, first == "`" || first == "~" else { return nil }
        var count = 0
        var idx = trimmed.startIndex
        while idx < trimmed.endIndex, trimmed[idx] == first {
            count += 1
            idx = trimmed.index(after: idx)
        }
        guard count >= 3 else { return nil }
        let rest = String(trimmed[idx...]).trimmingCharacters(in: .whitespaces)
        if first == "`" && rest.contains("`") { return nil }
        let lang = rest.split(separator: " ").first.map(String.init)
        return (first, count, (lang?.isEmpty == false) ? lang : nil)
    }

    private static func isFenceClose(_ trimmed: String, marker: Character, minLength: Int) -> Bool {
        var count = 0
        for ch in trimmed {
            if ch == marker {
                count += 1
            } else if ch == " " || ch == "\t" {
                continue
            } else {
                return false
            }
        }
        return count >= minLength
    }

    private static func isHorizontalRule(_ trimmed: String) -> Bool {
        let stripped = trimmed.filter { $0 != " " && $0 != "\t" }
        guard stripped.count >= 3, let first = stripped.first, first == "-" || first == "*" || first == "_" else {
            return false
        }
        return stripped.allSatisfy { $0 == first }
    }

    private static func parseHeading(_ trimmed: String) -> (level: Int, text: String)? {
        var level = 0
        var idx = trimmed.startIndex
        while idx < trimmed.endIndex, trimmed[idx] == "#" {
            level += 1
            idx = trimmed.index(after: idx)
        }
        guard level >= 1, level <= 6, idx < trimmed.endIndex, trimmed[idx] == " " || trimmed[idx] == "\t" else {
            return nil
        }
        var content = String(trimmed[idx...]).trimmingCharacters(in: .whitespaces)
        // Strip optional trailing closing hashes (e.g. "## Title ##")
        while content.hasSuffix("#") {
            let withoutHash = content.dropLast()
            if withoutHash.isEmpty || withoutHash.last == " " || withoutHash.last == "\t" {
                content = withoutHash.trimmingCharacters(in: .whitespaces)
            } else {
                break
            }
        }
        return (level, content)
    }

    private static func parseBulletItem(_ line: String) -> (indent: Int, text: String)? {
        let spaces = leadingSpaceCount(line)
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.count >= 2 else { return nil }
        let markers: [Character] = ["-", "*", "+", "•"]
        guard let first = trimmed.first, markers.contains(first) else { return nil }
        let afterMarker = trimmed.index(after: trimmed.startIndex)
        guard trimmed[afterMarker] == " " || trimmed[afterMarker] == "\t" else { return nil }
        let text = String(trimmed[afterMarker...]).trimmingCharacters(in: .whitespaces)
        return (spaces / 2, text)
    }

    private static func parseNumberedItem(_ line: String) -> (indent: Int, number: String, text: String)? {
        let spaces = leadingSpaceCount(line)
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        var idx = trimmed.startIndex
        while idx < trimmed.endIndex, trimmed[idx].isNumber {
            idx = trimmed.index(after: idx)
        }
        guard idx > trimmed.startIndex, idx < trimmed.endIndex else { return nil }
        let sep = trimmed[idx]
        guard sep == "." || sep == ")" else { return nil }
        let afterSep = trimmed.index(after: idx)
        guard afterSep < trimmed.endIndex, trimmed[afterSep] == " " || trimmed[afterSep] == "\t" else { return nil }
        let number = String(trimmed[..<idx])
        let text = String(trimmed[afterSep...]).trimmingCharacters(in: .whitespaces)
        return (spaces / 2, number, text)
    }

    private static func isTableSeparator(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.contains("-"), trimmed.contains("|") else { return false }
        let cells = splitTableRow(trimmed)
        guard !cells.isEmpty else { return false }
        for cell in cells {
            let c = cell.trimmingCharacters(in: .whitespaces)
            guard !c.isEmpty else { return false }
            let allowed = c.allSatisfy { $0 == "-" || $0 == ":" }
            guard allowed, c.contains("-") else { return false }
        }
        return true
    }

    private static func parseTableAlignments(_ line: String, count: Int) -> [MarkdownColumnAlignment] {
        let cells = splitTableRow(line.trimmingCharacters(in: .whitespaces))
        return (0..<count).map { index in
            guard index < cells.count else { return .leading }
            let c = cells[index].trimmingCharacters(in: .whitespaces)
            let startsColon = c.hasPrefix(":")
            let endsColon = c.hasSuffix(":")
            if startsColon && endsColon { return .center }
            if endsColon { return .trailing }
            return .leading
        }
    }

    private static func splitTableRow(_ line: String) -> [String] {
        var working = line.trimmingCharacters(in: .whitespaces)
        if working.hasPrefix("|") { working.removeFirst() }
        if working.hasSuffix("|") { working.removeLast() }
        return working.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
    }
}

// MARK: - Native SwiftUI Markdown Renderer

struct MarkdownMessageView: View {
    let text: String

    private var blocks: [MarkdownBlock] {
        MarkdownBlockParser.parse(text)
    }

    var body: some View {
        let parsed = blocks
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(parsed.enumerated()), id: \.offset) { index, block in
                blockView(block)
                    .padding(.top, topSpacing(for: block, previous: index > 0 ? parsed[index - 1] : nil))
            }
        }
        .textSelection(.enabled)
    }

    private func isListItem(_ block: MarkdownBlock) -> Bool {
        switch block {
        case .bulletItem, .numberedItem: return true
        default: return false
        }
    }

    private func topSpacing(for block: MarkdownBlock, previous: MarkdownBlock?) -> CGFloat {
        guard let previous else { return 0 }
        if isListItem(block) && isListItem(previous) {
            return 4
        }
        if case .heading = block {
            return 16
        }
        return 10
    }

    @ViewBuilder
    private func blockView(_ block: MarkdownBlock) -> some View {
        switch block {
        case .heading(let level, let content):
            let size: CGFloat = level == 1 ? 20.5 : (level == 2 ? 18 : (level == 3 ? 16.5 : 16))
            let weight: Font.Weight = level == 1 ? .bold : .semibold
            Text(Self.inlineAttributed(content, baseSize: size, baseWeight: weight))
                .foregroundStyle(AppTheme.textPrimary)
                .lineSpacing(2.5)
                .fixedSize(horizontal: false, vertical: true)

        case .paragraph(let content):
            Text(Self.inlineAttributed(content))
                .foregroundStyle(AppTheme.textPrimary)
                .lineSpacing(3.5)
                .fixedSize(horizontal: false, vertical: true)

        case .divider:
            Rectangle()
                .fill(Color.white.opacity(0.14))
                .frame(height: 1)
                .padding(.vertical, 4)

        case .bulletItem(let indent, let content):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("•")
                    .font(AppTheme.font(16, weight: .semibold))
                    .foregroundStyle(AppTheme.textSecondary)
                    .frame(width: 10, alignment: .center)
                Text(Self.inlineAttributed(content))
                    .foregroundStyle(AppTheme.textPrimary)
                    .lineSpacing(3.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, CGFloat(min(indent, 3)) * 14)

        case .numberedItem(let indent, let number, let content):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(number).")
                    .font(AppTheme.font(15, weight: .medium))
                    .foregroundStyle(AppTheme.textSecondary)
                    .frame(minWidth: 18, alignment: .trailing)
                Text(Self.inlineAttributed(content))
                    .foregroundStyle(AppTheme.textPrimary)
                    .lineSpacing(3.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, CGFloat(min(indent, 3)) * 14)

        case .blockquote(let content):
            HStack(alignment: .top, spacing: 10) {
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(Color.white.opacity(0.26))
                    .frame(width: 2.5)
                Text(Self.inlineAttributed(content, baseColor: AppTheme.textPrimary.opacity(0.86)))
                    .foregroundStyle(AppTheme.textPrimary.opacity(0.86))
                    .lineSpacing(3.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 2)

        case .codeBlock(let language, let code):
            MarkdownCodeBlockView(language: language, code: code)

        case .table(let headers, let alignments, let rows):
            MarkdownTableBlockView(headers: headers, alignments: alignments, rows: rows)
        }
    }

    // Inline Markdown using standard Apple SF Pro; monospace strictly for inline code spans.
    static func inlineAttributed(
        _ raw: String,
        baseSize: CGFloat = 16,
        baseWeight: Font.Weight = .regular,
        baseColor: Color = AppTheme.textPrimary,
        underlineLinks: Bool = true
    ) -> AttributedString {
        var result = AttributedString()
        let lines = raw.components(separatedBy: "\n")

        for (index, line) in lines.enumerated() {
            if index > 0 {
                result.append(AttributedString("\n"))
            }
            let options = AttributedString.MarkdownParsingOptions(
                interpretedSyntax: .inlineOnlyPreservingWhitespace
            )
            if var parsed = try? AttributedString(markdown: line, options: options) {
                for run in parsed.runs {
                    let isBold = run.inlinePresentationIntent?.contains(.stronglyEmphasized) ?? false
                    let isItalic = run.inlinePresentationIntent?.contains(.emphasized) ?? false
                    let isCode = run.inlinePresentationIntent?.contains(.code) ?? false
                    let isStrikethrough = run.inlinePresentationIntent?.contains(.strikethrough) ?? false
                    let hasLink = run.link != nil

                    if isCode {
                        parsed[run.range].font = AppTheme.code(max(13.5, baseSize - 1), weight: .medium)
                        parsed[run.range].foregroundColor = AppTheme.inlineCodeOrange
                    } else if isBold && isItalic {
                        parsed[run.range].font = AppTheme.font(baseSize, weight: .semibold).italic()
                        parsed[run.range].foregroundColor = hasLink ? AppTheme.accent : baseColor
                    } else if isBold {
                        parsed[run.range].font = AppTheme.font(baseSize, weight: baseWeight == .bold ? .bold : .semibold)
                        parsed[run.range].foregroundColor = hasLink ? AppTheme.accent : baseColor
                    } else if isItalic {
                        parsed[run.range].font = AppTheme.font(baseSize, weight: baseWeight).italic()
                        parsed[run.range].foregroundColor = hasLink ? AppTheme.accent : baseColor
                    } else {
                        parsed[run.range].font = AppTheme.font(baseSize, weight: baseWeight)
                        parsed[run.range].foregroundColor = hasLink ? AppTheme.accent : (isStrikethrough ? AppTheme.textSecondary : baseColor)
                    }

                    if isStrikethrough {
                        parsed[run.range].strikethroughStyle = .single
                        if !isCode {
                            parsed[run.range].foregroundColor = AppTheme.textSecondary
                        }
                    }

                    if hasLink && underlineLinks {
                        parsed[run.range].underlineStyle = .single
                    }
                }
                result.append(parsed)
            } else {
                var plain = AttributedString(line)
                plain.font = AppTheme.font(baseSize, weight: baseWeight)
                plain.foregroundColor = baseColor
                result.append(plain)
            }
        }
        return result
    }
}

// MARK: - Code Block Card

private struct MarkdownCodeBlockView: View {
    let language: String?
    let code: String
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text((language?.isEmpty == false) ? language!.lowercased() : "code")
                    .font(AppTheme.font(12, weight: .medium))
                    .foregroundStyle(AppTheme.textSecondary)
                Spacer()
                Button {
                    UIPasteboard.general.string = code
                    haptic()
                    withAnimation(.easeOut(duration: 0.16)) {
                        copied = true
                    }
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(1500))
                        withAnimation(.easeOut(duration: 0.16)) {
                            copied = false
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 11, weight: .medium))
                        Text(copied ? "Copied" : "Copy")
                            .font(AppTheme.font(12, weight: .medium))
                    }
                    .foregroundStyle(copied ? AppTheme.iosGreen : AppTheme.textSecondary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(AppTheme.surfaceElevated.opacity(0.65))

            Rectangle()
                .fill(AppTheme.border)
                .frame(height: 0.5)

            ScrollView(.horizontal, showsIndicators: false) {
                Text(code)
                    .font(AppTheme.code(13.5, weight: .regular))
                    .foregroundStyle(AppTheme.textPrimary.opacity(0.95))
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .padding(12)
                    .fixedSize(horizontal: true, vertical: true)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(AppTheme.tableSurface)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(AppTheme.border, lineWidth: 0.75)
                .allowsHitTesting(false)
        )
    }
}

// MARK: - Table Layout Helpers & Card

enum MarkdownTableLayout {
    static func visibleText(_ raw: String) -> String {
        var result = raw
        // Images ![alt](url) -> alt
        if let imgRegex = try? NSRegularExpression(pattern: #"!\[([^\]]*)\]\([^)]+\)"#) {
            result = imgRegex.stringByReplacingMatches(
                in: result,
                range: NSRange(location: 0, length: (result as NSString).length),
                withTemplate: "$1"
            )
        }
        // Links [label](url) -> label
        if let linkRegex = try? NSRegularExpression(pattern: #"\[([^\]]+)\]\([^)]+\)"#) {
            result = linkRegex.stringByReplacingMatches(
                in: result,
                range: NSRange(location: 0, length: (result as NSString).length),
                withTemplate: "$1"
            )
        }
        // Strip basic inline markers so width tracks visible characters only
        result = result
            .replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "__", with: "")
            .replacingOccurrences(of: "~~", with: "")
            .replacingOccurrences(of: "`", with: "")
            .replacingOccurrences(of: "*", with: "")
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func isNumericColumn(rows: [[String]], column: Int) -> Bool {
        let values = rows.compactMap { row -> String? in
            guard column < row.count else { return nil }
            let text = visibleText(row[column])
            return text.isEmpty ? nil : text
        }
        guard !values.isEmpty else { return false }
        guard let regex = try? NSRegularExpression(pattern: #"^[+\-$€£₹]?\d[\d,.\s]*[%kKmMbB]?$"#) else {
            return false
        }
        return values.allSatisfy { v in
            regex.firstMatch(in: v, range: NSRange(location: 0, length: (v as NSString).length)) != nil
        }
    }

    static let cellHorizontalPadding: CGFloat = 6
    static let headerFont = UIFont.systemFont(ofSize: 12.5, weight: .semibold)
    static let bodyFont = UIFont.monospacedDigitSystemFont(ofSize: 13.5, weight: .regular)

    static func measuredWidth(_ text: String, font: UIFont) -> CGFloat {
        ceil((text as NSString).size(withAttributes: [.font: font]).width)
    }

    static func isCompactColumn(headers: [String], rows: [[String]], column: Int) -> Bool {
        guard column < headers.count else { return true }
        let headerChars = visibleText(headers[column]).count
        let maxCellChars = rows.map { row -> Int in
            guard column < row.count else { return 0 }
            return visibleText(row[column]).count
        }.max() ?? 0
        return headerChars <= 12 && maxCellChars <= 10
    }

    static func columnWidths(
        headers: [String],
        rows: [[String]],
        availableWidth: CGFloat = 320
    ) -> [CGFloat] {
        guard !headers.isEmpty else { return [] }
        let paddingAndMargin = cellHorizontalPadding * 2 + 4

        var naturalWidths: [CGFloat] = []
        var compactFlags: [Bool] = []

        for col in 0..<headers.count {
            let headerText = visibleText(headers[col])
            let headerW = measuredWidth(headerText, font: headerFont)
            let maxCellW = rows.map { row -> CGFloat in
                guard col < row.count else { return 0 }
                return measuredWidth(visibleText(row[col]), font: bodyFont)
            }.max() ?? 0

            let compact = isCompactColumn(headers: headers, rows: rows, column: col)
            compactFlags.append(compact)
            let natural = max(headerW, maxCellW) + paddingAndMargin
            naturalWidths.append(compact ? max(32, natural) : natural)
        }

        let compactTotal = zip(naturalWidths, compactFlags).reduce(0) { acc, item in
            item.1 ? acc + item.0 : acc
        }
        let proseIndices = compactFlags.enumerated().compactMap { $0.element ? nil : $0.offset }

        guard !proseIndices.isEmpty else {
            return naturalWidths
        }

        let remaining = availableWidth - compactTotal
        let minFitProseWidth: CGFloat = 112
        var finalWidths = naturalWidths

        if remaining >= CGFloat(proseIndices.count) * minFitProseWidth {
            let share = floor(remaining / CGFloat(proseIndices.count))
            let totalNaturalProse = proseIndices.reduce(0) { $0 + naturalWidths[$1] }
            if totalNaturalProse > remaining {
                for idx in proseIndices {
                    finalWidths[idx] = share
                }
            } else {
                // Keep natural width if it already fits comfortably inside availableWidth
                for idx in proseIndices {
                    finalWidths[idx] = min(naturalWidths[idx], share)
                }
            }
        } else {
            for idx in proseIndices {
                finalWidths[idx] = max(145, min(naturalWidths[idx], 200))
            }
        }

        return finalWidths
    }

    static func resolvedAlignment(
        parsed: MarkdownColumnAlignment,
        rows: [[String]],
        column: Int,
        header: String
    ) -> HorizontalAlignment {
        switch parsed {
        case .center:
            return .center
        case .trailing:
            return .trailing
        case .leading:
            let trimmedHeader = visibleText(header)
            if trimmedHeader != "#" && isNumericColumn(rows: rows, column: column) {
                return .trailing
            }
            return .leading
        }
    }
}

private struct MarkdownTableBlockView: View {
    let headers: [String]
    let alignments: [MarkdownColumnAlignment]
    let rows: [[String]]

    @State private var containerWidth: CGFloat = 320

    var body: some View {
        let pad = MarkdownTableLayout.cellHorizontalPadding
        let widths = MarkdownTableLayout.columnWidths(
            headers: headers,
            rows: rows,
            availableWidth: max(220, containerWidth)
        )
        let compactFlags = (0..<headers.count).map {
            MarkdownTableLayout.isCompactColumn(headers: headers, rows: rows, column: $0)
        }
        let totalWidth = widths.reduce(0, +)
        let overflows = totalWidth > containerWidth + 2
        let resolvedAlignments: [HorizontalAlignment] = headers.enumerated().map { idx, header in
            let parsed = idx < alignments.count ? alignments[idx] : .leading
            return MarkdownTableLayout.resolvedAlignment(
                parsed: parsed,
                rows: rows,
                column: idx,
                header: header
            )
        }

        ScrollView(.horizontal, showsIndicators: overflows) {
            VStack(alignment: .leading, spacing: 0) {
                // Header row
                HStack(alignment: .center, spacing: 0) {
                    ForEach(Array(headers.enumerated()), id: \.offset) { cIndex, header in
                        let colAlign = resolvedAlignments[cIndex]
                        let isCompact = compactFlags[cIndex]
                        let contentWidth = max(12, widths[cIndex] - pad * 2)
                        Text(
                            MarkdownMessageView.inlineAttributed(
                                header,
                                baseSize: 12.5,
                                baseWeight: .semibold,
                                baseColor: AppTheme.textSecondary,
                                underlineLinks: false
                            )
                        )
                        .lineLimit(isCompact ? 1 : nil)
                        .fixedSize(horizontal: isCompact, vertical: !isCompact)
                        .multilineTextAlignment(textAlignment(for: colAlign))
                        .frame(width: contentWidth, alignment: frameAlignment(for: colAlign))
                        .padding(.horizontal, pad)
                        .padding(.vertical, 9)
                    }
                }
                .background(AppTheme.surfaceElevated.opacity(0.75))

                Rectangle()
                    .fill(AppTheme.border)
                    .frame(height: 0.5)

                // Body rows
                ForEach(Array(rows.enumerated()), id: \.offset) { rIndex, row in
                    if rIndex > 0 {
                        Rectangle()
                            .fill(AppTheme.border)
                            .frame(height: 0.5)
                    }
                    HStack(alignment: .top, spacing: 0) {
                        ForEach(0..<headers.count, id: \.self) { cIndex in
                            let cell = cIndex < row.count ? row[cIndex] : ""
                            let colAlign = resolvedAlignments[cIndex]
                            let isCompact = compactFlags[cIndex]
                            let contentWidth = max(12, widths[cIndex] - pad * 2)
                            Text(
                                MarkdownMessageView.inlineAttributed(
                                    cell,
                                    baseSize: 13.5,
                                    underlineLinks: false
                                )
                            )
                            .monospacedDigit()
                            .lineLimit(isCompact ? 1 : nil)
                            .multilineTextAlignment(textAlignment(for: colAlign))
                            .lineSpacing(2.5)
                            .fixedSize(horizontal: isCompact, vertical: !isCompact)
                            .frame(width: contentWidth, alignment: frameAlignment(for: colAlign))
                            .padding(.horizontal, pad)
                            .padding(.vertical, 9)
                        }
                    }
                    .background(rIndex % 2 == 1 ? Color.white.opacity(0.025) : Color.clear)
                }
            }
            .frame(minWidth: containerWidth, alignment: .leading)
        }
        .background(
            GeometryReader { geo in
                Color.clear
                    .onAppear {
                        let w = geo.size.width
                        if w > 0, abs(containerWidth - w) > 0.5 {
                            containerWidth = w
                        }
                    }
                    .onChange(of: geo.size.width) { _, newWidth in
                        if newWidth > 0, abs(containerWidth - newWidth) > 0.5 {
                            containerWidth = newWidth
                        }
                    }
            }
        )
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(AppTheme.tableSurface)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(AppTheme.border, lineWidth: 0.75)
                .allowsHitTesting(false)
        )
    }

    private func frameAlignment(for horizontal: HorizontalAlignment) -> Alignment {
        switch horizontal {
        case .center: return .center
        case .trailing: return .trailing
        default: return .leading
        }
    }

    private func textAlignment(for horizontal: HorizontalAlignment) -> TextAlignment {
        switch horizontal {
        case .center: return .center
        case .trailing: return .trailing
        default: return .leading
        }
    }
}
