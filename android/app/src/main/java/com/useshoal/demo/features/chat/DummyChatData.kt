package com.useshoal.demo.features.chat

import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

object DummyChatData {
    val starterPrompts: List<StarterPrompt> = listOf(
        StarterPrompt(
            id = "summarize",
            title = "Summarize",
            subtitle = "Quick brief on my workspace",
            prompt = "Give me a quick summary of what you can do on your Shoal computer."
        ),
        StarterPrompt(
            id = "browse",
            title = "Browse",
            subtitle = "Open a page and check updates",
            prompt = "Check Hacker News top 5 stories right now."
        ),
        StarterPrompt(
            id = "files",
            title = "Files",
            subtitle = "Inspect saved workspace files",
            prompt = "List the files currently saved in your data directory."
        ),
        StarterPrompt(
            id = "plan",
            title = "Plan",
            subtitle = "Break a goal into next steps",
            prompt = "Help me plan our next sprint milestone cleanly."
        )
    )

    fun bots(): List<Bot> {
        val now = System.currentTimeMillis()
        val shoalGreeting = ChatMessage(
            role = MessageRole.ASSISTANT,
            text = "Hey! I'm Shoal Bot — ready with my own cloud computer, browser, and live voice companion.",
            createdAtMillis = now - 60_000L
        )
        return listOf(
            Bot(
                name = "Shoal Bot",
                tagline = "General assistant with a Shoal computer",
                persona = "You are Shoal Bot, a sharp, helpful personal assistant.",
                icon = BotIcon.SPARKLES,
                style = BotStyle.CONCISE,
                mascot = BotMascotStyle.BLUE_BEAN,
                isStarred = true,
                preview = shoalGreeting.text,
                updatedAtMillis = now,
                messages = listOf(shoalGreeting)
            )
        )
    }

    private val timeFormatter = SimpleDateFormat("h:mm a", Locale.getDefault())

    fun messageTimeLabel(millis: Long): String = timeFormatter.format(Date(millis))
}
