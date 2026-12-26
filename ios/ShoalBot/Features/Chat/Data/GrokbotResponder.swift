import Foundation

enum GrokbotResponder {
    static let shoalingReply = """
    A shoal stays in sync without a leader by combining three simple rules:

    • Alignment — steer toward the heading of nearby neighbors.
    • Separation — keep just enough space to avoid collisions.
    • Cohesion — pull gently toward the local group center.

    Each fish only tracks a handful of neighbors, yet those local reactions produce fast, collective turns. The same idea powers multi-agent bots: small local rules, big coordinated behavior.
    """

    static let debugReply = """
    A 503 right after deploy usually means the app is up but the upstream isn't ready.

    1. Check health endpoints and startup logs — did the new revision crash or time out?
    2. Confirm the load balancer targets pass readiness checks.
    3. Inspect DB / Redis connections and pool saturation.
    4. Verify the deploy didn't rotate a secret or env var.

    Quick check:
    ```
    curl -i https://api.example.com/health
    kubectl logs deploy/api --since=10m
    ```
    Roll back first to stop the bleeding, then compare config diffs.
    """

    static let launchReply = """
    Shoal Bot is live.

    Ask questions, debug issues, and turn rough ideas into plans — all in one clean, developer-first chat workspace. Demo build is up now, so give it a spin and tell us what to build next.

    Built for fast, focused answers. Try the starter prompts to see it in action.
    """

    static let featuresReply = """
    Here are four features that would make Shoal Bot feel sharp:

    • Threaded context — keep long debugging sessions organized with named threads.
    • Slash commands — /explain, /debug, /summarize for one-tap prompts.
    • Code-aware replies — render snippets with copy buttons and quick diffs.
    • Shareable answers — export a thread to Markdown for docs or team chat.
    """

    static let detailedSuffix = "\n\nGoing deeper: break the problem into inputs, constraints, and fast feedback loops before committing to a plan."
    static let wittySuffix = "\n\nKept it lively — send a follow-up and I'll keep the momentum going."
    static let technicalSuffix = "\n\nImplementation note: validate assumptions with a small spike first, then lock the fix behind a test."

    static func greeting(for bot: Bot) -> String {
        "Hey Karthik! What would you like to use me for first?"
    }

    static func greetingReply(for bot: Bot) -> String {
        "Hey — \(bot.name) here. What are we working on today? I can explain concepts, debug errors, draft messages, or sketch out an architecture."
    }

    static func reply(to prompt: String, bot: Bot) -> String {
        let base = baseReply(to: prompt, bot: bot)
        return styled(base, style: bot.style)
    }

    private static func baseReply(to prompt: String, bot: Bot) -> String {
        let query = prompt.lowercased()

        if containsAny(query, ["shoal", "fish", "sync"]) { return shoalingReply }
        if containsAny(query, ["503", "debug", "error", "deploy"]) { return debugReply }
        if containsAny(query, ["launch", "announcement"]) { return launchReply }
        if containsAny(query, ["feature", "brainstorm", "ideas"]) { return featuresReply }
        if containsAny(query, ["swift", "kotlin", "code", "snippet"]) { return codeReply }
        if containsAny(query, ["hi", "hello", "hey"]) { return greetingReply(for: bot) }
        return fallbackReply(for: prompt.trimmingCharacters(in: .whitespacesAndNewlines), bot: bot)
    }

    private static func styled(_ base: String, style: BotStyle) -> String {
        switch style {
        case .concise:
            return base
        case .detailed:
            return base + detailedSuffix
        case .witty:
            return base + wittySuffix
        case .technical:
            return base + technicalSuffix
        }
    }

    private static let codeReply = """
    Here's a tiny starting point in Swift / Kotlin style:

    ```
    fun greet(name: String): String {
        return "Hello, $name — Shoal Bot ready."
    }
    ```

    Want me to adapt this to a specific framework or API?
    """

    private static func fallbackReply(for prompt: String, bot: Bot) -> String {
        """
        Here's a quick take on "\(prompt)" from \(bot.name):

        • Start small — define the single outcome you want from this step.
        • Break it into a concrete next action you can test right away.
        • Iterate with quick feedback loops instead of over-planning.

        Ask a follow-up and I'll go deeper. (Demo response — dummy data.)
        """
    }

    private static func containsAny(_ query: String, _ keywords: [String]) -> Bool {
        keywords.contains { query.contains($0) }
    }
}
