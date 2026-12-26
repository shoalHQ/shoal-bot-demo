import Foundation

enum DummyChatData {
    static let starterPrompts: [StarterPrompt] = [
        StarterPrompt(
            id: "shoal",
            icon: "fish.fill",
            title: "Explain a concept",
            subtitle: "How does a shoal of fish stay in sync?",
            prompt: "Explain how a shoal of fish stays in sync."
        ),
        StarterPrompt(
            id: "debug",
            icon: "wrench.and.screwdriver.fill",
            title: "Debug an error",
            subtitle: "503 from the API after deploy",
            prompt: "Debug a 503 API error after deploy."
        ),
        StarterPrompt(
            id: "launch",
            icon: "megaphone.fill",
            title: "Draft a message",
            subtitle: "Launch announcement for Shoal Bot",
            prompt: "Draft a short launch announcement for Shoal Bot."
        ),
        StarterPrompt(
            id: "features",
            icon: "lightbulb.fill",
            title: "Brainstorm features",
            subtitle: "Next ideas for our bot app",
            prompt: "Brainstorm 4 features for our bot app."
        )
    ]

    static let billingSummaryReply = """
    3. **Cash balance last** — pays whatever is left (Wallet activity shows `less credit $X`, or no line if credits covered the full day). The –$10 limit and low-balance email only look at cash, and during the first two days of a month last month settles first.

    **One gap not wired yet:**

    • The **Cost** page and *"Spent this month"* still show cost *after* free tier but *before* credits are subtracted, so a user with credits would see a higher billed number than what actually left their wallet. Claude offered to add a **"Covered by credit"** line to both (design first) if you want it.

    *(All 6 live screenshots—Redeem modal, Wallet, Cost, Compute, Storage, and Network—also finished cleanly, and the test code has been disabled, though the $5 test credit stays on Kloudlite until Dec 26.)*
    """

    static let voiceResearchIntro = "Researching the best live voice models and stacks for Indian languages—checking current speech-to-speech APIs, Indian-language-specialized providers, latency, code-switching quality, and pricing."

    static let voiceModelsReply = """
    Your three strongest picks right now depend on whether you want native Indian accents and code-switching, end-to-end speech-to-speech, or self-hosting:

    • **Best Indian accents, code-switching, and cost — Sarvam:** Pair Saaras v4 speech-to-text (22 Indian languages plus English, `codemix` mode, tuned for 8 kHz phone audio) with Bulbul v4 Flash text-to-speech (11 languages plus natural `enhi` voices) over realtime WebSockets, or use hosted Sarvam Samvaad Voice Agents.

    • **Best end-to-end speech-to-speech — Gemini Live 1** or OpenAI Realtime for natural turn-taking and barge-in without stitching STT → LLM → TTS together.

    • **Best open-source / self-hosted — LiveKit Agents** or **Pipecat** orchestration with IndicConformer and Parler-TTS / Indic-Speak.
    """

    static let voiceOrchestrationOutro = "For wiring up any modular STT → LLM → TTS stack with VAD, barge-in, and telephony, **LiveKit Agents** and **Pipecat** are the standard orchestration layers. Since no vendor publishes directly comparable end-to-end latency for Indian languages, the fastest way to decide is to run a 2-minute Hinglish/Telugu/Tamil audio test comparing **Sarvam (Saaras v4 + Bulbul v4 Flash)** against **Gemini Live 1**."

    static let voiceModelsTable: [ComparisonRow] = [
        ComparisonRow(id: "gemini", model: "Gemini Live 1", link: "Gemini pricing", kind: "Native S2S (full duplex)"),
        ComparisonRow(id: "openai", model: "OpenAI gpt-realtime-2.1 / mini", link: "OpenAI pricing", kind: "Native S2S"),
        ComparisonRow(id: "gptlive", model: "OpenAI GPT-Live-1.2", link: "GPT-Live launch", kind: "Native S2S (full duplex)"),
        ComparisonRow(id: "hume", model: "Hume Octave EVI 3", link: "Hume pricing", kind: "Native S2S"),
        ComparisonRow(id: "nova", model: "Amazon Nova 2 Sonic", link: "Nova Sonic", kind: "Native S2S"),
        ComparisonRow(id: "ultra", model: "Ultravox Realtime", link: "Ultravox pricing", kind: "Native S2S"),
        ComparisonRow(id: "eleven", model: "ElevenLabs Realtime v1 Mini/Max", link: "ElevenLabs API pricing", kind: "Native S2S"),
        ComparisonRow(id: "sarvam", model: "Sarvam Saaras v4 + Bulbul v4 Flash", link: "Sarvam pricing", kind: "STT + TTS"),
        ComparisonRow(id: "samvaad", model: "Sarvam Samvaad Voice Agents", link: "Sarvam Samvaad", kind: "Hosted agents"),
        ComparisonRow(id: "scribe", model: "ElevenLabs Scribe v3 Live + v4 Turbo", link: "ElevenLabs pricing", kind: "STT + TTS"),
        ComparisonRow(id: "cartesia", model: "Cartesia Sonic 3.6 + Cartesia Ink", link: "Cartesia pricing", kind: "STT + TTS"),
        ComparisonRow(id: "deepgram", model: "Deepgram Flux / Nova-3", link: "Deepgram pricing", kind: "STT + TTS"),
        ComparisonRow(id: "smallest", model: "Smallest Lightning v3.1 Pro + Pulse", link: "Smallest pricing", kind: "STT + TTS"),
        ComparisonRow(id: "gnani", model: "Gnani Prisma v3.0 / Timbre v3.0 / Warp v2.0", link: "Gnani API docs", kind: "STT / TTS / S2S"),
        ComparisonRow(id: "indic", model: "IndicConformer-600M + Indic-Parler-TTS / Indic-Speak", link: "Open source", kind: "Open source")
    ]

    static var bots: [Bot] {
        let now = Date()
        let earlierDay = now.addingTimeInterval(-2 * 86400)

        let shoalBot = Bot(
            name: "Shoal Bot",
            tagline: "General assistant",
            persona: "You are Shoal Bot, a sharp, helpful assistant.",
            icon: .sparkles,
            style: .concise,
            mascot: .whiteOrb,
            isStarred: true,
            preview: "Researching the best live voice models for Indian languages…",
            updatedAt: now.addingTimeInterval(-5 * 60),
            messages: [
                ChatMessage(
                    role: .assistant,
                    text: billingSummaryReply,
                    createdAt: earlierDay.addingTimeInterval(-60 * 60)
                ),
                ChatMessage(
                    role: .assistant,
                    text: "",
                    kind: .voiceCall(duration: "6:56"),
                    createdAt: earlierDay.addingTimeInterval(-47 * 60)
                ),
                ChatMessage(
                    role: .assistant,
                    text: "",
                    kind: .voiceCall(duration: "0:03"),
                    createdAt: earlierDay.addingTimeInterval(-46 * 60)
                ),
                ChatMessage(
                    role: .assistant,
                    text: "",
                    kind: .voiceCall(duration: "0:19"),
                    createdAt: earlierDay.addingTimeInterval(-45 * 60)
                ),
                ChatMessage(
                    role: .user,
                    text: "I need to find best models for live voice communication in Indian languages",
                    createdAt: earlierDay
                ),
                ChatMessage(
                    role: .assistant,
                    text: voiceResearchIntro,
                    createdAt: earlierDay.addingTimeInterval(2)
                ),
                ChatMessage(
                    role: .assistant,
                    text: voiceModelsReply,
                    createdAt: earlierDay.addingTimeInterval(4)
                ),
                ChatMessage(
                    role: .assistant,
                    text: "",
                    kind: .comparisonTable(rows: voiceModelsTable),
                    createdAt: earlierDay.addingTimeInterval(6)
                ),
                ChatMessage(
                    role: .assistant,
                    text: voiceOrchestrationOutro,
                    createdAt: earlierDay.addingTimeInterval(8)
                )
            ]
        )

        let accountant = makeBot(
            name: "Accountant",
            tagline: "Spend tracking & summaries",
            persona: "You help track spend, reconcile invoices, and flag anomalies.",
            icon: .bulb,
            style: .technical,
            mascot: .pinkDrop,
            prompt: "Show a monthly spend summary and flag unusual charges.",
            updatedAt: now.addingTimeInterval(-3 * 3600)
        )

        let codeReviewer = makeBot(
            name: "Code Reviewer",
            tagline: "Spots bugs & suggests diffs",
            persona: "You review code and suggest safe, minimal fixes.",
            icon: .code,
            style: .technical,
            mascot: .emeraldOrb,
            prompt: "Debug a 503 API error after deploy.",
            updatedAt: now.addingTimeInterval(-5 * 3600)
        )

        let shoalScientist = makeBot(
            name: "Shoal Scientist",
            tagline: "Marine biology explainers",
            persona: "You explain marine biology clearly and vividly.",
            icon: .fish,
            style: .detailed,
            mascot: .blueBean,
            prompt: "Explain how a shoal of fish stays in sync.",
            updatedAt: now.addingTimeInterval(-26 * 3600)
        )

        let launchWriter = makeBot(
            name: "Launch Writer",
            tagline: "Drafts sharp announcements",
            persona: "You write punchy, memorable launch copy.",
            icon: .megaphone,
            style: .witty,
            mascot: .amberBean,
            prompt: "Draft a short launch announcement for Shoal Bot.",
            updatedAt: now.addingTimeInterval(-2 * 86400)
        )

        return [shoalBot, accountant, codeReviewer, shoalScientist, launchWriter]
    }

    private static func makeBot(
        name: String,
        tagline: String,
        persona: String,
        icon: BotIcon,
        style: BotStyle,
        mascot: BotMascotStyle,
        prompt: String,
        updatedAt: Date
    ) -> Bot {
        let base = Bot(
            name: name,
            tagline: tagline,
            persona: persona,
            icon: icon,
            style: style,
            mascot: mascot,
            updatedAt: updatedAt
        )
        let reply = GrokbotResponder.reply(to: prompt, bot: base)
        var bot = base
        bot.messages = [
            ChatMessage(
                role: .user,
                text: prompt,
                createdAt: updatedAt.addingTimeInterval(-60)
            ),
            ChatMessage(
                role: .assistant,
                text: reply,
                createdAt: updatedAt.addingTimeInterval(-45)
            )
        ]
        bot.preview = reply
        return bot
    }

    static func messageTimeLabel(for date: Date, now: Date = Date()) -> String {
        let time = date.formatted(.dateTime.hour().minute())
        if Calendar.current.isDate(date, inSameDayAs: now) {
            return time
        }
        return "\(date.formatted(.dateTime.weekday(.wide))) \(time)"
    }

    static func relativeTimeLabel(for date: Date, now: Date = Date()) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(date)))
        if seconds < 60 { return "just now" }
        let minutes = seconds / 60
        if minutes < 60 { return "\(minutes)m ago" }
        let hours = minutes / 60
        if hours < 24 { return "\(hours)h ago" }
        let days = hours / 24
        return "\(days)d ago"
    }
}
