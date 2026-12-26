package com.useshoal.demo.core.network

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL

sealed class ApiResult<out T> {
    data class Success<T>(val data: T) : ApiResult<T>()
    data class Failure(val code: Int? = null, val message: String) : ApiResult<Nothing>()
}

data class HealthResponse(
    val status: String,
    val service: String?
)

class ApiException(
    val statusCode: Int? = null,
    message: String
) : IOException(message)

class ApiClient(
    baseUrl: String,
    private val connectionFactory: (URL) -> HttpURLConnection = { url ->
        url.openConnection() as HttpURLConnection
    }
) {
    private val baseUrl: String = baseUrl.trimEnd('/')

    suspend fun healthCheck(): HealthResponse = withContext(Dispatchers.IO) {
        val body = get("/health")
        parseHealthResponse(body)
    }

    suspend fun get(path: String): String = withContext(Dispatchers.IO) {
        val normalizedPath = if (path.startsWith("/")) path else "/$path"
        val url = URL("$baseUrl$normalizedPath")
        val connection = connectionFactory(url).apply {
            requestMethod = "GET"
            connectTimeout = TIMEOUT_MS
            readTimeout = TIMEOUT_MS
            setRequestProperty("Accept", "application/json")
        }

        try {
            val statusCode = connection.responseCode
            if (statusCode !in 200..299) {
                throw ApiException(
                    statusCode = statusCode,
                    message = "Request failed with HTTP status $statusCode."
                )
            }
            connection.inputStream.bufferedReader().use { it.readText() }
        } finally {
            connection.disconnect()
        }
    }

    fun parseHealthResponse(body: String): HealthResponse {
        val json = JSONObject(body)
        val status = json.optString("status", "").ifEmpty {
            throw ApiException(message = "Missing status field in response.")
        }
        val service = if (json.has("service") && !json.isNull("service")) {
            json.optString("service")
        } else {
            null
        }
        return HealthResponse(status = status, service = service)
    }

    private companion object {
        const val TIMEOUT_MS = 10_000
    }
}
