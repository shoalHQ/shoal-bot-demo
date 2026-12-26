package com.useshoal.demo.core.config

import com.useshoal.demo.BuildConfig

enum class AppEnvironment(val displayName: String) {
    DEVELOPMENT("Development"),
    STAGING("Staging"),
    PRODUCTION("Production");

    companion object {
        fun fromRaw(value: String): AppEnvironment =
            entries.firstOrNull { it.name.equals(value.trim(), ignoreCase = true) }
                ?: DEVELOPMENT

        fun defaultBaseUrl(environment: AppEnvironment): String = when (environment) {
            DEVELOPMENT -> "http://10.0.2.2:8787"
            STAGING -> "https://staging-api.shoalbot.app"
            PRODUCTION -> "https://api.shoalbot.app"
        }
    }
}

data class AppConfig(
    val environment: AppEnvironment,
    val apiBaseUrl: String,
    val versionName: String,
    val versionCode: Int
) {
    val normalizedBaseUrl: String
        get() = apiBaseUrl.trimEnd('/')

    companion object {
        fun fromBuildConfig(): AppConfig {
            val env = AppEnvironment.fromRaw(BuildConfig.APP_ENV)
            val url = BuildConfig.API_BASE_URL.trim().ifEmpty {
                AppEnvironment.defaultBaseUrl(env)
            }
            return AppConfig(
                environment = env,
                apiBaseUrl = url,
                versionName = BuildConfig.VERSION_NAME,
                versionCode = BuildConfig.VERSION_CODE
            )
        }
    }
}
