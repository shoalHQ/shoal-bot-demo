package com.useshoal.demo.features.chat

import java.util.UUID

enum class MessageRole {
    USER,
    ASSISTANT
}

sealed class MessageKind {
    data object Text : MessageKind()
    data class VoiceCall(val duration: String) : MessageKind()
}

enum class VoiceCallPhase {
    IDLE,
    CONNECTING,
    START_TALKING,
    ACTIVE
}

data class PendingQuestion(
    val id: String,
    val runId: String,
    val choices: List<String> = emptyList(),
    val state: String,
    val answer: String? = null
)

data class PendingApproval(
    val id: String,
    val runId: String,
    val tool: String? = null,
    val action: String? = null,
    val state: String
)

data class MessageFileRef(
    val path: String,
    val name: String = path.substringAfterLast('/'),
    val extension: String = path.substringAfterLast('/', path).substringAfterLast('.', "").lowercase()
) {
    val id: String get() = path
    val isImage: Boolean get() = extension in IMAGE_EXTENSIONS
    val isPdf: Boolean get() = extension == "pdf"
    val isTextPreviewable: Boolean get() = extension in TEXT_EXTENSIONS

    companion object {
        private val IMAGE_EXTENSIONS = setOf("png", "jpg", "jpeg", "webp", "gif", "bmp")
        private val TEXT_EXTENSIONS = setOf(
            "md", "txt", "json", "csv", "log", "yaml", "yml",
            "py", "ts", "tsx", "js", "jsx", "swift", "kt", "kts", "java",
            "xml", "html", "css", "sql", "sh", "toml"
        )
    }
}

object MessageFileExtractor {
    private val KNOWN_EXTENSIONS = setOf(
        "pdf", "png", "jpg", "jpeg", "webp", "gif", "bmp",
        "doc", "docx", "xls", "xlsx", "csv", "ppt", "pptx",
        "md", "txt", "json", "yaml", "yml", "xml", "html", "sql",
        "py", "ts", "tsx", "js", "jsx", "swift", "kt", "kts", "java", "sh", "log"
    )

    private val PATH_REGEX = Regex("""(?:^|[\s(`"'\[])((?:/data/|/tmp/|uploads/|data/)[A-Za-z0-9._/\-]+)""")

    fun extract(text: String, explicitFiles: List<String>? = null): List<MessageFileRef> {
        val seen = LinkedHashMap<String, MessageFileRef>()

        fun addCandidate(raw: String) {
            val cleaned = raw
                .trim()
                .trimEnd('.', ',', ';', ':', ')', ']', '"', '\'', '`')
                .removePrefix("/")
            if (cleaned.isEmpty() || cleaned.contains("..")) return
            val name = cleaned.substringAfterLast('/')
            val ext = name.substringAfterLast('.', "").lowercase()
            if (ext.isEmpty() || ext !in KNOWN_EXTENSIONS) return
            seen.putIfAbsent(cleaned, MessageFileRef(path = cleaned, name = name, extension = ext))
        }

        explicitFiles?.forEach(::addCandidate)
        PATH_REGEX.findAll(text).forEach { match ->
            addCandidate(match.groupValues[1])
        }
        return seen.values.toList()
    }
}

object BrowserControlPromptDetector {
    private val DIRECT_PHRASES = listOf(
        "take control",
        "log in",
        "login",
        "sign in",
        "signin",
        "enter your password",
        "enter your credentials",
        "complete the captcha",
        "solve the captcha",
        "2fa",
        "two-factor",
        "one-time code",
        "verification code",
        "approve the login",
        "authenticate in the browser"
    )

    private val AUTH_CHALLENGE_TERMS = listOf(
        "captcha", "cloudflare", "verify you are human", "challenge", "password", "passcode", "otp"
    )

    fun needsHumanBrowserControl(
        message: ChatMessage,
        isLatestAssistant: Boolean,
        isBrowserRunning: Boolean
    ): Boolean {
        if (message.role != MessageRole.ASSISTANT || message.isStreaming) return false
        val approval = message.approval
        if (approval?.state == "waiting" && (approval.tool?.contains("browser", ignoreCase = true) == true)) {
            return true
        }
        val lower = message.text.lowercase()
        if (isLatestAssistant && DIRECT_PHRASES.any { lower.contains(it) }) {
            return isBrowserRunning || lower.contains("browser") || lower.contains("page") || lower.contains("tab")
        }
        if (isBrowserRunning && AUTH_CHALLENGE_TERMS.any { lower.contains(it) }) {
            return true
        }
        return false
    }
}

data class Attachment(
    val id: String = UUID.randomUUID().toString(),
    val name: String,
    val kind: String = "file"
)

data class ChatMessage(
    val id: String = UUID.randomUUID().toString(),
    val remoteId: String? = null,
    val role: MessageRole,
    val text: String,
    val kind: MessageKind = MessageKind.Text,
    val isStreaming: Boolean = false,
    val question: PendingQuestion? = null,
    val approval: PendingApproval? = null,
    val files: List<MessageFileRef> = emptyList(),
    val createdAtMillis: Long = System.currentTimeMillis()
)

enum class BotStyle(val rawValue: String, val displayName: String) {
    CONCISE("concise", "Concise"),
    DETAILED("detailed", "Detailed"),
    WITTY("witty", "Witty"),
    TECHNICAL("technical", "Technical");

    companion object {
        fun fromRaw(raw: String?): BotStyle =
            entries.firstOrNull { it.rawValue.equals(raw?.trim(), ignoreCase = true) } ?: CONCISE
    }
}

enum class BotMascotStyle(val rawValue: String, val displayName: String) {
    WHITE_ORB("whiteOrb", "Orb"),
    BLUE_BEAN("blueBean", "Bean"),
    PINK_HEART("pinkHeart", "Coral"),
    EMERALD_DROP("emeraldDrop", "Drop"),
    AMBER_SUN("amberSun", "Amber"),
    VIOLET_STAR("violetStar", "Star");

    companion object {
        fun fromRaw(raw: String?): BotMascotStyle =
            entries.firstOrNull { it.rawValue.equals(raw?.trim(), ignoreCase = true) } ?: BLUE_BEAN
    }
}

enum class BotIcon(val glyph: String) {
    SPARKLES("sparkles"),
    CODE("code"),
    FISH("fish"),
    MEGAPHONE("megaphone"),
    BULB("bulb"),
    BOT("bot")
}

data class Bot(
    val id: String = UUID.randomUUID().toString(),
    val agentId: String? = null,
    val computerId: String? = null,
    val computerStatus: String? = null,
    val mailAddress: String? = null,
    val provider: String? = null,
    val model: String? = null,
    val lastRunId: String? = null,
    val name: String,
    val tagline: String,
    val persona: String = "",
    val icon: BotIcon = BotIcon.SPARKLES,
    val style: BotStyle = BotStyle.CONCISE,
    val mascot: BotMascotStyle = BotMascotStyle.BLUE_BEAN,
    val isStarred: Boolean = false,
    val preview: String = "",
    val updatedAtMillis: Long = System.currentTimeMillis(),
    val messages: List<ChatMessage> = emptyList()
)

data class StarterPrompt(
    val id: String,
    val title: String,
    val subtitle: String,
    val prompt: String
)
