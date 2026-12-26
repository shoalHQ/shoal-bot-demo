package com.useshoal.demo.features.chat

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.advanceTimeBy
import kotlinx.coroutines.test.advanceUntilIdle
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test

@OptIn(ExperimentalCoroutinesApi::class)
class ChatControllerTest {
    private fun fixtureBots(): List<Bot> = listOf(
        Bot(
            name = "Shoal Bot",
            tagline = "General assistant",
            persona = "Be helpful and crisp.",
            mascot = BotMascotStyle.BLUE_BEAN,
            isStarred = true,
            messages = listOf(ChatMessage(role = MessageRole.ASSISTANT, text = "Hey there!"))
        ),
        Bot(
            name = "Code Reviewer",
            tagline = "Reviews diffs",
            persona = "Focus on bugs.",
            mascot = BotMascotStyle.EMERALD_DROP,
            messages = listOf(
                ChatMessage(role = MessageRole.USER, text = "Check this PR"),
                ChatMessage(role = MessageRole.ASSISTANT, text = "Looks good.")
            )
        )
    )

    private fun createController(
        scope: TestScope,
        typingDelayMs: Long = 50L,
        streamDelayMs: Long = 10L
    ): ChatController = ChatController(
        scope = scope,
        typingDelayMs = typingDelayMs,
        streamDelayMs = streamDelayMs,
        initialBots = fixtureBots()
    )

    @Test
    fun `sendMessage appends user and streams assistant reply`() = runTest {
        val controller = createController(this, typingDelayMs = 100L, streamDelayMs = 10L)
        val bot = requireNotNull(controller.activeBot)
        val initialCount = controller.messages.size
        controller.sendPrompt("Explain how a shoal stays in sync.")

        assertTrue(controller.isResponding)
        assertEquals(initialCount + 2, controller.messages.size)
        assertEquals(MessageRole.USER, controller.messages[controller.messages.size - 2].role)

        advanceUntilIdle()

        assertFalse(controller.isResponding)
        val answer = controller.messages.last()
        assertEquals(MessageRole.ASSISTANT, answer.role)
        assertFalse(answer.isStreaming)
        assertEquals(GrokbotResponder.reply("Explain how a shoal stays in sync.", bot), answer.text)
    }

    @Test
    fun `stopResponding keeps partial reply and cleans orphaned placeholders`() = runTest {
        val controller = createController(this, typingDelayMs = 100L, streamDelayMs = 100L)
        val initialCount = controller.messages.size
        controller.sendPrompt("Debug a 503 API error after deploy.")

        advanceTimeBy(150L)
        runCurrent()

        assertEquals(initialCount + 2, controller.messages.size)
        assertTrue(controller.messages.last().text.isNotEmpty())
        controller.stopResponding()

        assertFalse(controller.isResponding)
        assertFalse(controller.messages.last().isStreaming)
        assertTrue(controller.messages.last().text.isNotEmpty())
    }

    @Test
    fun `createBot updateBot selectBot and deleteBot work`() = runTest {
        val controller = createController(this)
        val reviewer = controller.bots.first { it.name == "Code Reviewer" }
        controller.selectBot(reviewer)
        assertEquals(reviewer.id, controller.activeBotId)
        assertEquals(2, controller.messages.size)

        val created = controller.createBot("Research Bot", "Digs deep", "Be thorough.", BotIcon.SPARKLES, BotStyle.DETAILED, BotMascotStyle.VIOLET_STAR)
        assertEquals(created.id, controller.activeBotId)
        assertEquals(BotMascotStyle.VIOLET_STAR, controller.activeBot?.mascot)

        controller.updateBot(created, "Research Pro", "Faster", "Concise.", BotIcon.CODE, BotStyle.CONCISE, BotMascotStyle.AMBER_SUN)
        assertEquals("Research Pro", controller.activeBot?.name)
        assertEquals(BotMascotStyle.AMBER_SUN, controller.activeBot?.mascot)

        controller.deleteBot(requireNotNull(controller.activeBot))
        assertNotNull(controller.activeBot)
    }

    @Test
    fun `isVoiceStopCommand matches explicit stop phrases only`() {
        assertTrue(ChatController.isVoiceStopCommand("Stop"))
        assertTrue(ChatController.isVoiceStopCommand("Cancel!"))
        assertTrue(ChatController.isVoiceStopCommand("never mind."))
        assertTrue(ChatController.isVoiceStopCommand("Stop that"))
        assertFalse(ChatController.isVoiceStopCommand("Stop and summarize instead"))
        assertFalse(ChatController.isVoiceStopCommand("Yeah go ahead"))
    }

    @Test
    fun `voice companion tools return status delegate stop and handle empty prompts`() = runTest {
        val controller = createController(this, typingDelayMs = 20L, streamDelayMs = 5L)

        val status = controller.handleVoiceToolCall(
            CartesiaAgentToolCall("tc_1", "get_workspace_status", emptyMap(), "{}", true)
        )
        assertFalse(status.isError)
        assertTrue(status.result.contains("Shoal Bot"))

        val stop = controller.handleVoiceToolCall(
            CartesiaAgentToolCall("tc_2", "stop_shoal_bot", emptyMap(), "{}", true)
        )
        assertFalse(stop.isError)
        assertTrue(stop.result.contains("stopped"))

        val prompt = controller.handleVoiceToolCall(
            CartesiaAgentToolCall("tc_3", "respond_to_bot_prompt", mapOf("decision" to "approve"), "{}", true)
        )
        assertFalse(prompt.isError)
        assertTrue(prompt.result.contains("no_pending_prompt"))

        val missing = controller.handleVoiceToolCall(
            CartesiaAgentToolCall("tc_4", "instruct_shoal_bot", emptyMap(), "{}", true)
        )
        assertTrue(missing.isError)

        val unknown = controller.handleVoiceToolCall(
            CartesiaAgentToolCall("tc_5", "does_not_exist", emptyMap(), "{}", true)
        )
        assertTrue(unknown.isError)
        assertEquals("UnknownTool", unknown.errorType)
    }

    @Test
    fun `removeOrphanedStreamingPlaceholders strips empty streaming bubbles`() = runTest {
        val controller = createController(this, typingDelayMs = 5000L, streamDelayMs = 50L)
        controller.sendPrompt("Long task")
        assertTrue(controller.messages.any { it.isStreaming && it.text.isEmpty() })

        controller.removeOrphanedStreamingPlaceholders()
        assertFalse(controller.messages.any { it.isStreaming && it.text.isEmpty() })
        controller.stopResponding(cancelRemote = false)
    }
}
