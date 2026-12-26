package com.useshoal.demo.core.config

import org.junit.Assert.assertEquals
import org.junit.Test

class AppConfigTest {
    @Test
    fun `fromRaw parses valid environments case-insensitively`() {
        assertEquals(AppEnvironment.STAGING, AppEnvironment.fromRaw("staging"))
        assertEquals(AppEnvironment.PRODUCTION, AppEnvironment.fromRaw("PRODUCTION"))
        assertEquals(AppEnvironment.DEVELOPMENT, AppEnvironment.fromRaw("development"))
    }

    @Test
    fun `fromRaw falls back to development for unknown values`() {
        assertEquals(AppEnvironment.DEVELOPMENT, AppEnvironment.fromRaw("nonexistent"))
    }

    @Test
    fun `normalizedBaseUrl trims trailing slashes`() {
        val config = AppConfig(
            environment = AppEnvironment.DEVELOPMENT,
            apiBaseUrl = "http://10.0.2.2:8080///",
            versionName = "0.1.0",
            versionCode = 1
        )
        assertEquals("http://10.0.2.2:8080", config.normalizedBaseUrl)
    }

    @Test
    fun `development defaultBaseUrl points to emulator shoal backend`() {
        assertEquals("http://10.0.2.2:8787", AppEnvironment.defaultBaseUrl(AppEnvironment.DEVELOPMENT))
    }
}
