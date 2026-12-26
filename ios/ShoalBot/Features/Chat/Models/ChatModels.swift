import Foundation
import SwiftUI

enum MessageRole: String, Equatable, Sendable {
    case user
    case assistant
}

enum MessageKind: Equatable, Sendable {
    case text
    case voiceCall(duration: String)
    case comparisonTable(rows: [ComparisonRow])
}

struct ComparisonRow: Identifiable, Equatable, Sendable {
    let id: String
    let model: String
    let link: String
    let kind: String
}

struct PendingQuestion: Equatable, Sendable {
    let id: String
    let runId: String
    let choices: [String]
    var state: String
    var answer: String?
}

struct PendingApproval: Equatable, Sendable {
    let id: String
    let runId: String
    let tool: String?
    let action: String?
    var state: String
}

enum FilePreviewCategory: String, Equatable, Hashable, Sendable {
    case pdf
    case image
    case document
    case spreadsheet
    case presentation
    case text
    case other
}

struct MessageFileRef: Identifiable, Equatable, Hashable, Sendable {
    let path: String

    init(path: String) {
        self.path = path.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "^/+", with: "", options: .regularExpression)
    }

    var id: String { path }

    var filename: String {
        (path as NSString).lastPathComponent
    }

    var fileExtension: String {
        (filename as NSString).pathExtension.lowercased()
    }

    var category: FilePreviewCategory {
        switch fileExtension {
        case "pdf":
            return .pdf
        case "png", "jpg", "jpeg", "webp", "gif", "heic", "heif", "tiff", "bmp":
            return .image
        case "doc", "docx", "rtf", "pages", "odt":
            return .document
        case "xls", "xlsx", "csv", "numbers", "ods":
            return .spreadsheet
        case "ppt", "pptx", "key", "odp":
            return .presentation
        case "txt", "md", "html", "htm", "json":
            return .text
        default:
            return .other
        }
    }

    var iconName: String {
        switch category {
        case .pdf: return "doc.richtext"
        case .image: return "photo"
        case .document: return "doc.text"
        case .spreadsheet: return "tablecells"
        case .presentation: return "rectangle.on.rectangle"
        case .text: return "doc.plaintext"
        case .other: return "doc"
        }
    }

    var typeLabel: String {
        fileExtension.isEmpty ? "FILE" : fileExtension.uppercased()
    }
}

enum MessageFileExtractor {
    static let supportedExtensions: Set<String> = [
        "pdf",
        "png", "jpg", "jpeg", "webp", "gif", "heic", "heif",
        "doc", "docx", "rtf", "pages",
        "xls", "xlsx", "csv", "numbers",
        "ppt", "pptx", "key",
        "txt", "md", "html"
    ]

    static func extract(text: String, explicitFiles: [String]? = nil) -> [MessageFileRef] {
        var seen: Set<String> = []
        var results: [MessageFileRef] = []

        func add(_ raw: String) {
            let trimmed = raw.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines
                .union(CharacterSet(charactersIn: "\"'()[]{}<>.,;:!?")))
            guard !trimmed.isEmpty else { return }
            let lower = trimmed.lowercased()
            if lower.hasPrefix("http://") || lower.hasPrefix("https://") || lower.hasPrefix("mailto:") {
                return
            }
            if trimmed.contains("@") || trimmed.contains("..") {
                return
            }
            let normalized = trimmed.replacingOccurrences(of: "^/+", with: "", options: .regularExpression)
            guard !normalized.isEmpty else { return }
            let ext = (normalized as NSString).pathExtension.lowercased()
            guard supportedExtensions.contains(ext) else { return }
            if seen.insert(normalized).inserted {
                results.append(MessageFileRef(path: normalized))
            }
        }

        if let explicitFiles {
            for f in explicitFiles { add(f) }
        }

        guard !text.isEmpty else { return results }

        // 1. Inline code spans: `path/to/file.pdf`
        if let codeRegex = try? NSRegularExpression(pattern: #"`([^`\n]+)`"#) {
            let nsText = text as NSString
            for match in codeRegex.matches(in: text, range: NSRange(location: 0, length: nsText.length)) {
                let candidate = nsText.substring(with: match.range(at: 1))
                if !candidate.contains(" ") {
                    add(candidate)
                }
            }
        }

        // 2. Markdown links & images: [label](path) or ![alt](path)
        if let linkRegex = try? NSRegularExpression(pattern: #"!?\[[^\]]*\]\(([^)\s]+)\)"#) {
            let nsText = text as NSString
            for match in linkRegex.matches(in: text, range: NSRange(location: 0, length: nsText.length)) {
                add(nsText.substring(with: match.range(at: 1)))
            }
        }

        // 3. Standalone relative path tokens with supported extensions (e.g., hackernews/report.pdf)
        let extAlternation = supportedExtensions.sorted().joined(separator: "|")
        if let pathRegex = try? NSRegularExpression(
            pattern: #"(?:(?<=^)|(?<=[\s(\["'`]))/?[A-Za-z0-9._-]+(?:/[A-Za-z0-9._-]+)*\.(?:"# + extAlternation + #")(?=$|[\s)\]"'`,;:.!?])"#,
            options: [.caseInsensitive]
        ) {
            let nsText = text as NSString
            for match in pathRegex.matches(in: text, range: NSRange(location: 0, length: nsText.length)) {
                let range = match.range
                // Skip if immediately preceded by "://" or "@"
                if range.location > 0 {
                    let prevChar = nsText.character(at: range.location - 1)
                    if prevChar == 64 || prevChar == 58 { // '@' or ':'
                        continue
                    }
                }
                add(nsText.substring(with: range))
            }
        }

        return results
    }
}

struct ChatMessage: Identifiable, Equatable, Sendable {
    let id: UUID
    var remoteId: String?
    let role: MessageRole
    var text: String
    var kind: MessageKind
    var isStreaming: Bool
    var question: PendingQuestion?
    var approval: PendingApproval?
    var files: [MessageFileRef]
    let createdAt: Date

    init(
        id: UUID = UUID(),
        remoteId: String? = nil,
        role: MessageRole,
        text: String,
        kind: MessageKind = .text,
        isStreaming: Bool = false,
        question: PendingQuestion? = nil,
        approval: PendingApproval? = nil,
        files: [MessageFileRef] = [],
        createdAt: Date = Date()
    ) {
        self.id = id
        self.remoteId = remoteId
        self.role = role
        self.text = text
        self.kind = kind
        self.isStreaming = isStreaming
        self.question = question
        self.approval = approval
        self.files = files
        self.createdAt = createdAt
    }
}

enum BotStyle: String, CaseIterable, Equatable, Sendable {
    case concise
    case detailed
    case witty
    case technical

    var displayName: String {
        rawValue.capitalized
    }
}

enum BotMascotStyle: String, CaseIterable, Equatable, Sendable {
    case whiteOrb
    case blueBean
    case pinkDrop
    case emeraldOrb
    case amberBean
    case violetDrop

    var displayName: String {
        switch self {
        case .whiteOrb: return "Pearl"
        case .blueBean: return "Current"
        case .pinkDrop: return "Coral"
        case .emeraldOrb: return "Seafoam"
        case .amberBean: return "Nautilus"
        case .violetDrop: return "Abyss"
        }
    }

    var swiftUIColor: Color {
        switch self {
        case .whiteOrb: return .white
        case .blueBean: return AppTheme.accent
        case .pinkDrop: return AppTheme.pinkMascot
        case .emeraldOrb: return AppTheme.emeraldMascot
        case .amberBean: return AppTheme.amberMascot
        case .violetDrop: return AppTheme.violetMascot
        }
    }
}

enum BotIcon: String, CaseIterable, Equatable, Sendable {
    case sparkles
    case code
    case fish
    case megaphone
    case bulb
    case bot

    var systemName: String {
        switch self {
        case .sparkles: return "sparkles"
        case .code: return "chevron.left.forwardslash.chevron.right"
        case .fish: return "fish.fill"
        case .megaphone: return "megaphone.fill"
        case .bulb: return "lightbulb.fill"
        case .bot: return "cpu"
        }
    }
}

struct Bot: Identifiable, Equatable, Sendable {
    let id: UUID
    var agentId: String?
    var computerId: String?
    var computerStatus: String
    var mailAddress: String?
    var provider: String
    var model: String
    var lastRunId: String?
    var name: String
    var tagline: String
    var persona: String
    var icon: BotIcon
    var style: BotStyle
    var mascot: BotMascotStyle
    var isStarred: Bool
    var preview: String
    var updatedAt: Date
    var messages: [ChatMessage]

    init(
        id: UUID = UUID(),
        agentId: String? = nil,
        computerId: String? = nil,
        computerStatus: String = "idle",
        mailAddress: String? = nil,
        provider: String = "deepseek",
        model: String = "deepseek-flash",
        lastRunId: String? = nil,
        name: String,
        tagline: String,
        persona: String = "",
        icon: BotIcon = .sparkles,
        style: BotStyle = .concise,
        mascot: BotMascotStyle = .blueBean,
        isStarred: Bool = false,
        preview: String = "",
        updatedAt: Date = Date(),
        messages: [ChatMessage] = []
    ) {
        self.id = id
        self.agentId = agentId
        self.computerId = computerId
        self.computerStatus = computerStatus
        self.mailAddress = mailAddress
        self.provider = provider
        self.model = model
        self.lastRunId = lastRunId
        self.name = name
        self.tagline = tagline
        self.persona = persona
        self.icon = icon
        self.style = style
        self.mascot = mascot
        self.isStarred = isStarred
        self.preview = preview
        self.updatedAt = updatedAt
        self.messages = messages
    }
}

struct StarterPrompt: Identifiable, Equatable, Sendable {
    let id: String
    let icon: String
    let title: String
    let subtitle: String
    let prompt: String
}
