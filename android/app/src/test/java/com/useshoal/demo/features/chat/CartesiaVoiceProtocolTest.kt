package com.useshoal.demo.features.chat

import com.useshoal.demo.core.network.RemoteVoiceSession
import com.useshoal.demo.core.network.RemoteVoiceToken
import org.json.JSONObject
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Base64
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.sin

class CartesiaVoiceProtocolTest {
    @Test
    fun `agentSessionWebSocketURL appends version and access_token`() {
        val session = RemoteVoiceSession(
            url = "wss://api.cartesia.ai/v1/agents/websocket/agent_abc",
            token = "sess_tok_123",
            callId = "ac_1",
            agentId = "agent_abc",
            expiresAt = "2026-12-26T00:05:00Z",
            version = "2026-08-14",
            sampleRate = 24000,
            inputFormat = "pcm_24000"
        )
        val url = CartesiaVoiceURLBuilder.agentSessionWebSocketURL(session)
        assertNotNull(url)
        assertTrue(url!!.startsWith("wss://api.cartesia.ai/v1/agents/websocket/agent_abc?"))
        assertTrue(url.contains("cartesia_version=2026-08-14"))
        assertTrue(url.contains("access_token=sess_tok_123"))
    }

    @Test
    fun `sttWebSocketURL targets ink-whisper for dictation`() {
        val token = RemoteVoiceToken(
            token = "tok_1",
            expiresIn = 300,
            version = "2026-08-14",
            ttsModel = "sonic-3",
            sttModel = "ink-whisper",
            defaultVoiceId = "v1",
            ttsSampleRate = 24000,
            sttSampleRate = 16000
        )
        val url = CartesiaVoiceURLBuilder.sttWebSocketURL(token)
        assertTrue(url.startsWith("wss://api.cartesia.ai/stt/websocket?"))
        assertTrue(url.contains("model=ink-whisper"))
        assertTrue(url.contains("sample_rate=16000"))
    }

    @Test
    fun `agent server events parse cleanly`() {
        val ready = CartesiaAgentServerEvent.parse(
            """{"type":"session_ready","call_id":"ac_1","agent_id":"ag_1","audio":{"input_format":"pcm_24000"}}"""
        )
        assertEquals(CartesiaAgentServerEvent.SessionReady("ac_1", "ag_1", "pcm_24000"), ready)

        val pcm = byteArrayOf(1, 2, 3, 4)
        val b64 = Base64.getEncoder().encodeToString(pcm)
        assertEquals(
            CartesiaAgentServerEvent.AudioOutput(pcm),
            CartesiaAgentServerEvent.parse("""{"type":"audio_output","audio":"$b64"}""")
        )
        assertEquals(
            CartesiaAgentServerEvent.AudioOutputClear,
            CartesiaAgentServerEvent.parse("""{"type":"audio_output_clear"}""")
        )
        assertEquals(
            CartesiaAgentServerEvent.TurnOutputTextDelta(2, "Got it"),
            CartesiaAgentServerEvent.parse("""{"type":"turn_output_text_delta","turn":2,"text":"Got it"}""")
        )
        val toolEvt = CartesiaAgentServerEvent.parse(
            """{"type":"client_tool_call","tool_call_id":"tc_9","tool_name":"instruct_shoal_bot","parameters":{"instruction":"Grab contacts"},"expects_response":true}"""
        ) as CartesiaAgentServerEvent.ClientToolCall
        assertEquals("tc_9", toolEvt.call.toolCallId)
        assertEquals("instruct_shoal_bot", toolEvt.call.toolName)
        assertEquals("Grab contacts", toolEvt.call.parameters["instruction"])
    }

    @Test
    fun `client tool result truncates UTF-8 safely at 4096 bytes`() {
        val longText = "é".repeat(3000) // 6000 bytes
        val truncated = CartesiaAgentClientFrame.truncateUTF8(longText, CartesiaAgentClientFrame.MAX_TOOL_RESULT_BYTES)
        assertTrue(truncated.toByteArray(Charsets.UTF_8).size <= 4096)

        val frame = JSONObject(
            CartesiaAgentClientFrame.clientToolResult(
                "tc_1",
                CartesiaAgentToolResult(longText, isError = true, errorType = "Overflow")
            )
        )
        assertEquals("client_tool_result", frame.getString("type"))
        assertTrue(frame.getBoolean("is_error"))
        assertTrue(frame.getString("result").toByteArray(Charsets.UTF_8).size <= 4096)
    }

    @Test
    fun `resampler chunker and carry decoder handle PCM boundaries`() {
        val resampler = CartesiaPCMResampler(48_000.0, 24_000.0)
        val input = FloatArray(4800) { i -> (sin(2.0 * PI * 440.0 * i / 48_000.0) * 0.5).toFloat() }
        val output = resampler.process(input)
        assertTrue(abs(output.size - 2400) <= 2)

        val chunker = CartesiaPCMChunker(sampleRate = 24_000, chunkMs = 40)
        assertEquals(1920, chunker.bytesPerChunk)
        val chunks = chunker.push(ByteArray(4000))
        assertEquals(2, chunks.size)
        assertEquals(160, chunker.flush()?.size)

        val carry = CartesiaPCMCarryDecoder()
        assertArrayEquals(byteArrayOf(1, 2), carry.decode(byteArrayOf(1, 2, 3)))
        assertArrayEquals(byteArrayOf(3, 4), carry.decode(byteArrayOf(4, 5)))
        carry.reset()
        assertArrayEquals(byteArrayOf(9, 10), carry.decode(byteArrayOf(9, 10)))
    }
}
