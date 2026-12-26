package com.useshoal.demo.core.network

import org.junit.Assert.assertEquals
import org.junit.Assert.fail
import org.junit.Test

class ApiClientTest {
    private val client = ApiClient("https://api.shoalbot.app")

    @Test
    fun `parseHealthResponse decodes status and service`() {
        val response = client.parseHealthResponse(
            """{"status":"ok","service":"shoal-bot"}"""
        )
        assertEquals("ok", response.status)
        assertEquals("shoal-bot", response.service)
    }

    @Test
    fun `parseHealthResponse allows missing service`() {
        val response = client.parseHealthResponse("""{"status":"ok"}""")
        assertEquals("ok", response.status)
        assertEquals(null, response.service)
    }

    @Test
    fun `parseHealthResponse throws when status missing`() {
        try {
            client.parseHealthResponse("""{"service":"shoal-bot"}""")
            fail("Expected ApiException")
        } catch (expected: ApiException) {
            assertEquals("Missing status field in response.", expected.message)
        }
    }
}
