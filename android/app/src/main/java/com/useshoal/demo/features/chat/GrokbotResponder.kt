package com.useshoal.demo.features.chat

object GrokbotResponder {
    const val SHOALING_REPLY = """A shoal stays in sync without a leader by combining three simple rules:

• Alignment — steer toward the heading of nearby neighbors.
• Separation — keep just enough space to avoid collisions.
• Cohesion — pull gently toward the local group center.

Each fish only tracks a handful of neighbors, yet those local reactions produce fast, collective turns. The same idea powers multi-agent bots: small local rules, big coordinated behavior."""

    const val DEBUG_REPLY = """A 503 right after deploy usually means the app is up but the upstream isn't ready.

1. Check health endpoints and startup logs — did the new revision crash or time out?
2. Confirm the load balancer targets pass readiness checks.
3. Inspect DB / Redis connections and pool saturation.
4. Verify the deploy didn't rotate a secret or env var.

Quick check:
curl -i https://api.example.com/health
kubectl logs deploy/api --since=10m

Roll back first to stop the bleeding, then compare config diffs."""

    const val LAUNCH_REPLY = """Grokbot is live.

Ask questions, debug issues, and turn rough ideas into plans — all in one clean, developer-first chat workspace. Demo build is up now, so give it a spin and tell us what to build next.

Built for fast, focused answers. Try the starter prompts to see it in action."""

    const val FEATURES_REPLY = """Here are four features that would make Grokbot feel sharp:

• Threaded context — keep long debugging sessions organized with named threads.
• Slash commands — /explain, /debug, /summarize for one-tap prompts.
• Code-aware replies — render snippets with copy buttons and quick diffs.
• Shareable answers — export a thread to Markdown for docs or team chat."""

    const val DETAILED_SUFFIX =
        "\n\nGoing deeper: break the problem into inputs, constraints, and fast feedback loops before committing to a plan."
    const val WITTY_SUFFIX =
        "\n\nKept it lively — send a follow-up and I'll keep the momentum going."
    const val TECHNICAL_SUFFIX =
        "\n\nImplementation note: validate assumptions with a small spike first, then lock the fix behind a test."

    val CODE_REPLY = """Here's a tiny starting point in Kotlin style:

fun greet(name: String): String {
    return "Hello, ${'$'}name — Grokbot ready."
}

Want me to adapt this to a specific framework or API?"""

    fun greeting(bot: Bot): String =
        "Hey Karthik! What would you like to use me for first?"

    fun greetingReply(bot: Bot): String =
        "Hey — ${bot.name} here. What are we working on today? I can explain concepts, debug errors, draft messages, or sketch out an architecture."

    fun reply(prompt: String, bot: Bot): String {
        val base = baseReply(prompt, bot)
        return styled(base, bot.style)
    }

    private fun baseReply(prompt: String, bot: Bot): String {
        val query = prompt.lowercase()

        if (containsAny(query, listOf("shoal", "fish", "sync"))) return SHOALING_REPLY
        if (containsAny(query, listOf("503", "debug", "error", "deploy"))) return DEBUG_REPLY
        if (containsAny(query, listOf("launch", "announcement"))) return LAUNCH_REPLY
        if (containsAny(query, listOf("feature", "brainstorm", "ideas"))) return FEATURES_REPLY
        if (containsAny(query, listOf("swift", "kotlin", "code", "snippet"))) return CODE_REPLY
        if (containsAny(query, listOf("hi", "hello", "hey"))) return greetingReply(bot)
        return fallbackReply(prompt.trim(), bot)
    }

    private fun styled(base: String, style: BotStyle): String = when (style) {
        BotStyle.CONCISE -> base
        BotStyle.DETAILED -> base + DETAILED_SUFFIX
        BotStyle.WITTY -> base + WITTY_SUFFIX
        BotStyle.TECHNICAL -> base + TECHNICAL_SUFFIX
    }

    private fun fallbackReply(prompt: String, bot: Bot): String =
        """Here's a quick take on "$prompt" from ${bot.name}:

• Start small — define the single outcome you want from this step.
• Break it into a concrete next action you can test right away.
• Iterate with quick feedback loops instead of over-planning.

Ask a follow-up and I'll go deeper. (Demo response — dummy data.)"""

    private fun containsAny(query: String, keywords: List<String>): Boolean =
        keywords.any { query.contains(it) }
}
