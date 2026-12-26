package com.useshoal.demo.core.network

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.flowOn
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONArray
import org.json.JSONObject
import java.io.BufferedReader
import java.io.InputStreamReader
import java.net.URI
import java.net.URLEncoder
import java.util.concurrent.TimeUnit

// MARK: - Remote DTOs

data class RemoteBot(
    val agentId: String,
    val computerId: String,
    val name: String,
    val tagline: String,
    val persona: String,
    val mascot: String,
    val style: String,
    val isStarred: Boolean,
    val status: String,
    val internet: Boolean,
    val mailAddress: String?,
    val provider: String,
    val model: String,
    val agentEnabled: Boolean,
    val storageBytes: Long,
    val updatedAt: String
)

data class RemoteQuestion(
    val id: String,
    val choices: List<String>?,
    val state: String,
    val answer: String?
)

data class RemoteApproval(
    val id: String,
    val tool: String?,
    val action: String?,
    val state: String
)

data class RemoteMessage(
    val id: String,
    val run: String,
    val seq: Int,
    val at: String?,
    val from: String,
    val type: String,
    val text: String,
    val question: RemoteQuestion?,
    val approval: RemoteApproval?,
    val files: List<String>?
)

data class RemoteRun(
    val id: String,
    val state: String,
    val answer: String?,
    val error: String?,
    val continuedFrom: String?
)

data class ConversationResponse(
    val run: RemoteRun?,
    val messages: List<RemoteMessage>
)

enum class BrowserControlMode(val rawValue: String) {
    VIEW("view"),
    CONTROL("control");

    companion object {
        fun fromRaw(raw: String?): BrowserControlMode =
            if (raw.equals("control", ignoreCase = true)) CONTROL else VIEW
    }
}

data class BrowserViewport(
    val width: Int,
    val height: Int,
    val mobile: Boolean = true,
    val touch: Boolean? = true,
    val scale: Double? = 2.0
) {
    fun toJson(): JSONObject = JSONObject().apply {
        put("width", width)
        put("height", height)
        put("mobile", mobile)
        if (touch != null) put("touch", touch)
        if (scale != null) put("scale", scale)
    }

    companion object {
        fun fromJson(obj: JSONObject?): BrowserViewport? {
            if (obj == null || !obj.has("width") || !obj.has("height")) return null
            return BrowserViewport(
                width = obj.optDouble("width").toInt(),
                height = obj.optDouble("height").toInt(),
                mobile = obj.optBoolean("mobile", false),
                touch = if (obj.has("touch")) obj.optBoolean("touch") else null,
                scale = if (obj.has("scale")) obj.optDouble("scale") else null
            )
        }
    }
}

data class RemoteBrowserTab(
    val id: String,
    val title: String,
    val url: String,
    val isActive: Boolean
) {
    val displayHost: String
        get() {
            val host = runCatching { URI(url).host }.getOrNull()
            if (!host.isNullOrBlank()) {
                return if (host.startsWith("www.")) host.removePrefix("www.") else host
            }
            val t = title.trim()
            if (t.isNotEmpty()) return t
            return if (url.isEmpty()) "New Tab" else url
        }
}

object RemoteBrowserTabParser {
    fun parse(jsonText: String): List<RemoteBrowserTab> {
        val trimmed = jsonText.trim()
        if (trimmed.isEmpty()) return emptyList()
        val rawItems = mutableListOf<JSONObject>()
        try {
            if (trimmed.startsWith("[")) {
                val arr = JSONArray(trimmed)
                for (i in 0 until arr.length()) arr.optJSONObject(i)?.let(rawItems::add)
            } else {
                val root = JSONObject(trimmed)
                val arr = root.optJSONArray("tabs")
                    ?: root.optJSONObject("data")?.optJSONArray("tabs")
                if (arr != null) {
                    for (i in 0 until arr.length()) arr.optJSONObject(i)?.let(rawItems::add)
                }
            }
        } catch (_: Exception) {
            return emptyList()
        }
        val nonParked = rawItems.filter { !it.optBoolean("parked", false) }
        val items = nonParked.ifEmpty { rawItems }
        return items.mapIndexed { index, item ->
            val id = item.optString("id").ifBlank {
                item.optString("tab").ifBlank {
                    item.optString("target_id").ifBlank { "tab-$index" }
                }
            }
            val isActive = when {
                item.has("active") -> item.optBoolean("active", false)
                item.has("is_active") -> item.optBoolean("is_active", false)
                item.has("current") -> item.optBoolean("current", false)
                else -> false
            }
            RemoteBrowserTab(
                id = id,
                title = item.optString("title", ""),
                url = item.optString("url", ""),
                isActive = isActive
            )
        }
    }
}

data class RemoteBrowserStatus(
    val state: String,
    val tabs: Int,
    val controller: String,
    val idleStopMinutes: Int? = null,
    val runningSince: String? = null,
    val lastActiveAt: String? = null
) {
    val isRunning: Boolean get() = state == "running" || state == "starting"
}

data class RemoteBrowserLiveView(
    val url: String,
    val socketUrl: String?,
    val token: String?,
    val mode: BrowserControlMode,
    val expiresAt: String?,
    val viewport: BrowserViewport?,
    val restarted: Boolean?
)

data class RemoteVoiceToken(
    val token: String,
    val expiresIn: Int,
    val version: String,
    val ttsModel: String,
    val sttModel: String,
    val sttTurnsModel: String? = null,
    val defaultVoiceId: String,
    val ttsSampleRate: Int,
    val sttSampleRate: Int
)

data class RemoteVoiceSession(
    val url: String,
    val token: String,
    val callId: String,
    val agentId: String,
    val expiresAt: String,
    val version: String,
    val sampleRate: Int,
    val inputFormat: String
)

data class RemoteVoiceInfo(
    val id: String,
    val name: String,
    val language: String,
    val gender: String?,
    val description: String
)

sealed class RunStreamEvent {
    data class Text(val thread: String, val piece: String) : RunStreamEvent()
    data class Step(val thread: String, val kind: String, val text: String?) : RunStreamEvent()
}

class ShoalHttpException(val statusCode: Int, override val message: String) : Exception(message)

// MARK: - Client

class ShoalBackendClient(
    baseUrl: String,
    val httpClient: OkHttpClient = defaultHttpClient()
) {
    private val base = baseUrl.trimEnd('/')
    private val jsonMediaType = "application/json; charset=utf-8".toMediaType()

    companion object {
        fun defaultHttpClient(): OkHttpClient = OkHttpClient.Builder()
            .connectTimeout(15, TimeUnit.SECONDS)
            .readTimeout(45, TimeUnit.SECONDS)
            .writeTimeout(30, TimeUnit.SECONDS)
            .build()

        internal fun parseRemoteBot(obj: JSONObject): RemoteBot = RemoteBot(
            agentId = obj.optString("agentId"),
            computerId = obj.optString("computerId"),
            name = obj.optString("name", "Shoal Bot"),
            tagline = obj.optString("tagline", ""),
            persona = obj.optString("persona", ""),
            mascot = obj.optString("mascot", "blueBean"),
            style = obj.optString("style", "concise"),
            isStarred = obj.optBoolean("isStarred", false),
            status = obj.optString("status", "idle"),
            internet = obj.optBoolean("internet", true),
            mailAddress = obj.optString("mailAddress").takeIf { it.isNotBlank() && it != "null" },
            provider = obj.optString("provider", ""),
            model = obj.optString("model", ""),
            agentEnabled = obj.optBoolean("agentEnabled", true),
            storageBytes = obj.optLong("storageBytes", 0L),
            updatedAt = obj.optString("updatedAt", "")
        )

        internal fun parseRemoteRun(obj: JSONObject?): RemoteRun? {
            if (obj == null) return null
            val id = obj.optString("id")
            if (id.isBlank()) return null
            return RemoteRun(
                id = id,
                state = obj.optString("state", "waiting"),
                answer = obj.optString("answer").takeIf { it.isNotBlank() && it != "null" },
                error = obj.optString("error").takeIf { it.isNotBlank() && it != "null" },
                continuedFrom = obj.optString("continued_from").takeIf { it.isNotBlank() && it != "null" }
            )
        }

        internal fun parseRemoteMessage(obj: JSONObject): RemoteMessage {
            val qObj = obj.optJSONObject("question")
            val question = qObj?.let {
                val choicesArr = it.optJSONArray("choices")
                val choices = if (choicesArr != null) {
                    (0 until choicesArr.length()).mapNotNull { i -> choicesArr.optString(i).takeIf(String::isNotBlank) }
                } else null
                RemoteQuestion(
                    id = it.optString("id"),
                    choices = choices,
                    state = it.optString("state", "waiting"),
                    answer = it.optString("answer").takeIf { a -> a.isNotBlank() && a != "null" }
                )
            }
            val aObj = obj.optJSONObject("approval")
            val approval = aObj?.let {
                RemoteApproval(
                    id = it.optString("id"),
                    tool = it.optString("tool").takeIf { t -> t.isNotBlank() && t != "null" },
                    action = it.optString("action").takeIf { a -> a.isNotBlank() && a != "null" },
                    state = it.optString("state", "waiting")
                )
            }
            val filesArr = obj.optJSONArray("files")
            val files = if (filesArr != null) {
                (0 until filesArr.length()).mapNotNull { i -> filesArr.optString(i).takeIf(String::isNotBlank) }
            } else null

            return RemoteMessage(
                id = obj.optString("id"),
                run = obj.optString("run"),
                seq = obj.optInt("seq", 0),
                at = obj.optString("at").takeIf { it.isNotBlank() && it != "null" },
                from = obj.optString("from", "agent"),
                type = obj.optString("type", "message"),
                text = obj.optString("text", ""),
                question = question,
                approval = approval,
                files = files
            )
        }

        internal fun parseConversationResponse(text: String): ConversationResponse {
            val root = JSONObject(text)
            val run = parseRemoteRun(root.optJSONObject("run"))
            val msgsArr = root.optJSONArray("messages") ?: JSONArray()
            val msgs = (0 until msgsArr.length()).mapNotNull { i ->
                msgsArr.optJSONObject(i)?.let(::parseRemoteMessage)
            }
            return ConversationResponse(run = run, messages = msgs)
        }

        internal fun parseSSELine(data: String): RunStreamEvent? {
            return try {
                val obj = JSONObject(data)
                when (obj.optString("type")) {
                    "text" -> {
                        val thread = obj.optString("thread", "main")
                        val piece = obj.optString("text", obj.optString("delta", ""))
                        if (piece.isNotEmpty()) RunStreamEvent.Text(thread, piece) else null
                    }
                    "step" -> {
                        val thread = obj.optString("thread", "main")
                        val step = obj.optJSONObject("step") ?: obj
                        RunStreamEvent.Step(
                            thread = thread,
                            kind = step.optString("kind", ""),
                            text = step.optString("text").takeIf { it.isNotBlank() && it != "null" }
                        )
                    }
                    else -> null
                }
            } catch (_: Exception) {
                null
            }
        }
    }

    suspend fun listBots(): List<RemoteBot> {
        val text = execute("/bots", "GET")
        val arr = JSONObject(text).optJSONArray("bots") ?: JSONArray()
        return (0 until arr.length()).mapNotNull { arr.optJSONObject(it)?.let(::parseRemoteBot) }
    }

    suspend fun createBot(
        name: String,
        tagline: String,
        persona: String,
        mascot: String,
        style: String
    ): RemoteBot {
        val body = JSONObject().apply {
            put("name", name)
            put("tagline", tagline)
            put("persona", persona)
            put("mascot", mascot)
            put("style", style)
        }
        val text = execute("/bots", "POST", body)
        return parseRemoteBot(JSONObject(text).getJSONObject("bot"))
    }

    suspend fun updateBot(
        agentId: String,
        name: String,
        tagline: String,
        persona: String,
        mascot: String,
        style: String
    ): RemoteBot {
        val body = JSONObject().apply {
            put("name", name)
            put("tagline", tagline)
            put("persona", persona)
            put("mascot", mascot)
            put("style", style)
        }
        val text = execute("/bots/${enc(agentId)}", "PATCH", body)
        return parseRemoteBot(JSONObject(text).getJSONObject("bot"))
    }

    suspend fun deleteBot(agentId: String) {
        execute("/bots/${enc(agentId)}", "DELETE")
    }

    suspend fun fetchConversation(agentId: String): ConversationResponse {
        val text = execute("/bots/${enc(agentId)}/messages", "GET")
        return parseConversationResponse(text)
    }

    suspend fun sendMessage(
        agentId: String,
        input: String,
        activeRunId: String? = null,
        continueFrom: String? = null
    ): RemoteRun {
        val body = JSONObject().apply {
            put("input", input)
            if (!activeRunId.isNullOrBlank()) put("activeRunId", activeRunId)
            if (!continueFrom.isNullOrBlank()) put("continueFrom", continueFrom)
        }
        val text = execute("/bots/${enc(agentId)}/messages", "POST", body)
        return parseRemoteRun(JSONObject(text).optJSONObject("run"))
            ?: throw IllegalStateException("Backend returned no run object")
    }

    suspend fun fetchRun(agentId: String, runId: String): ConversationResponse {
        val text = execute("/bots/${enc(agentId)}/runs/${enc(runId)}", "GET")
        return parseConversationResponse(text)
    }

    fun streamRunEvents(agentId: String, runId: String, after: String = "0"): Flow<RunStreamEvent> = flow {
        val sseClient = httpClient.newBuilder()
            .readTimeout(0, TimeUnit.MILLISECONDS)
            .build()
        val request = Request.Builder()
            .url("$base/bots/${enc(agentId)}/runs/${enc(runId)}/events?after=${enc(after)}")
            .header("Accept", "text/event-stream")
            .get()
            .build()
        sseClient.newCall(request).execute().use { response ->
            if (!response.isSuccessful) {
                throw ShoalHttpException(response.code, "SSE HTTP ${response.code}")
            }
            val body = response.body ?: return@use
            BufferedReader(InputStreamReader(body.byteStream())).use { reader ->
                val dataBuffer = StringBuilder()
                while (true) {
                    currentCoroutineContext().ensureActive()
                    val line = reader.readLine() ?: break
                    when {
                        line.startsWith("data:") -> {
                            if (dataBuffer.isNotEmpty()) dataBuffer.append('\n')
                            dataBuffer.append(line.removePrefix("data:").trim())
                        }
                        line.isEmpty() && dataBuffer.isNotEmpty() -> {
                            val event = parseSSELine(dataBuffer.toString())
                            dataBuffer.clear()
                            if (event != null) emit(event)
                        }
                    }
                }
            }
        }
    }.flowOn(Dispatchers.IO)

    suspend fun cancelRun(agentId: String, runId: String) {
        execute("/bots/${enc(agentId)}/runs/${enc(runId)}/cancel", "POST", JSONObject())
    }

    suspend fun answerQuestion(agentId: String, runId: String, questionId: String, answer: String): RemoteRun? {
        val body = JSONObject().put("answer", answer)
        val text = execute("/bots/${enc(agentId)}/runs/${enc(runId)}/questions/${enc(questionId)}", "POST", body)
        return parseRemoteRun(JSONObject(text).optJSONObject("run"))
    }

    suspend fun decideApproval(agentId: String, runId: String, approvalId: String, approve: Boolean) {
        val body = JSONObject().put("decision", if (approve) "approve" else "deny")
        execute("/bots/${enc(agentId)}/runs/${enc(runId)}/approvals/${enc(approvalId)}", "POST", body)
    }

    suspend fun fetchBrowserStatus(agentId: String): RemoteBrowserStatus {
        val root = JSONObject(execute("/bots/${enc(agentId)}/browser", "GET"))
        return RemoteBrowserStatus(
            state = root.optString("state", "stopped"),
            tabs = root.optInt("tabs", 0),
            controller = root.optString("controller", "agent"),
            idleStopMinutes = if (root.has("idle_stop_minutes")) root.optInt("idle_stop_minutes") else null,
            runningSince = root.optString("running_since").takeIf { it.isNotBlank() && it != "null" },
            lastActiveAt = root.optString("last_active_at").takeIf { it.isNotBlank() && it != "null" }
        )
    }

    suspend fun stopBrowser(agentId: String) {
        execute("/bots/${enc(agentId)}/browser/stop", "POST", JSONObject())
    }

    suspend fun createBrowserLiveView(
        agentId: String,
        mode: BrowserControlMode,
        viewport: BrowserViewport,
        embed: Boolean = true
    ): RemoteBrowserLiveView {
        val body = JSONObject().apply {
            put("mode", mode.rawValue)
            put("viewport", viewport.toJson())
            put("embed", embed)
        }
        val root = JSONObject(execute("/bots/${enc(agentId)}/browser/live_view", "POST", body))
        return RemoteBrowserLiveView(
            url = root.optString("url", ""),
            socketUrl = root.optString("socket_url").takeIf { it.isNotBlank() && it != "null" },
            token = root.optString("token").takeIf { it.isNotBlank() && it != "null" },
            mode = BrowserControlMode.fromRaw(root.optString("mode", mode.rawValue)),
            expiresAt = root.optString("expires_at").takeIf { it.isNotBlank() && it != "null" },
            viewport = BrowserViewport.fromJson(root.optJSONObject("viewport")),
            restarted = if (root.has("restarted")) root.optBoolean("restarted") else null
        )
    }

    suspend fun fetchBrowserTabs(agentId: String): List<RemoteBrowserTab> {
        val text = execute("/bots/${enc(agentId)}/browser/actions", "POST", JSONObject().put("action", "tabs"))
        return RemoteBrowserTabParser.parse(text)
    }

    suspend fun switchBrowserTab(agentId: String, tabId: String) {
        execute(
            "/bots/${enc(agentId)}/browser/actions",
            "POST",
            JSONObject().put("action", "switch_tab").put("tab", tabId)
        )
    }

    suspend fun closeBrowserTab(agentId: String, tabId: String) {
        execute(
            "/bots/${enc(agentId)}/browser/actions",
            "POST",
            JSONObject().put("action", "close_tab").put("tab", tabId)
        )
    }

    suspend fun openBrowserTab(agentId: String, url: String) {
        execute(
            "/bots/${enc(agentId)}/browser/actions",
            "POST",
            JSONObject().put("action", "open").put("url", url)
        )
    }

    suspend fun browserBack(agentId: String) {
        execute("/bots/${enc(agentId)}/browser/actions", "POST", JSONObject().put("action", "back"))
    }

    suspend fun browserForward(agentId: String) {
        execute("/bots/${enc(agentId)}/browser/actions", "POST", JSONObject().put("action", "forward"))
    }

    suspend fun navigateBrowser(agentId: String, url: String) {
        execute(
            "/bots/${enc(agentId)}/browser/actions",
            "POST",
            JSONObject().put("action", "navigate").put("url", url)
        )
    }

    suspend fun fetchVoiceToken(voiceId: String? = null): RemoteVoiceToken {
        val body = JSONObject().apply {
            if (!voiceId.isNullOrBlank()) put("voiceId", voiceId)
        }
        val root = JSONObject(execute("/voice/token", "POST", body))
        return RemoteVoiceToken(
            token = root.getString("token"),
            expiresIn = root.optInt("expiresIn", 300),
            version = root.optString("version", "2026-08-14"),
            ttsModel = root.optString("ttsModel", "sonic-3"),
            sttModel = root.optString("sttModel", "ink-whisper"),
            sttTurnsModel = root.optString("sttTurnsModel").takeIf { it.isNotBlank() && it != "null" },
            defaultVoiceId = root.optString("defaultVoiceId", "47c38ca4-5f35-497b-b1a3-415245fb35e1"),
            ttsSampleRate = root.optInt("ttsSampleRate", 24000),
            sttSampleRate = root.optInt("sttSampleRate", 16000)
        )
    }

    suspend fun createVoiceSession(agentId: String?, voiceId: String? = null): RemoteVoiceSession {
        val body = JSONObject().apply {
            if (!agentId.isNullOrBlank()) put("agentId", agentId)
            if (!voiceId.isNullOrBlank()) put("voiceId", voiceId)
        }
        val root = JSONObject(execute("/voice/session", "POST", body))
        return RemoteVoiceSession(
            url = root.getString("url"),
            token = root.getString("token"),
            callId = root.optString("callId", ""),
            agentId = root.optString("agentId", ""),
            expiresAt = root.optString("expiresAt", ""),
            version = root.optString("version", "2026-08-14"),
            sampleRate = root.optInt("sampleRate", 24000),
            inputFormat = root.optString("inputFormat", "pcm_24000")
        )
    }

    suspend fun downloadFile(agentId: String, path: String): ByteArray = withContext(Dispatchers.IO) {
        val clean = path.trim().removePrefix("/")
        val request = Request.Builder()
            .url("$base/bots/${enc(agentId)}/files?path=${enc(clean)}")
            .header("Accept", "*/*")
            .get()
            .build()
        httpClient.newCall(request).execute().use { response ->
            val bytes = response.body?.bytes() ?: ByteArray(0)
            if (!response.isSuccessful) {
                throw ShoalHttpException(response.code, extractErrorMessage(bytes, response.code))
            }
            bytes
        }
    }

    private suspend fun execute(path: String, method: String, body: JSONObject? = null): String =
        withContext(Dispatchers.IO) {
            val builder = Request.Builder()
                .url("$base$path")
                .header("Accept", "application/json")
            val reqBody = body?.toString()?.toRequestBody(jsonMediaType)
            when (method) {
                "GET" -> builder.get()
                "POST" -> builder.post(reqBody ?: "{}".toRequestBody(jsonMediaType))
                "PATCH" -> builder.patch(reqBody ?: "{}".toRequestBody(jsonMediaType))
                "PUT" -> builder.put(reqBody ?: "{}".toRequestBody(jsonMediaType))
                "DELETE" -> builder.delete(reqBody)
                else -> builder.method(method, reqBody)
            }
            httpClient.newCall(builder.build()).execute().use { response ->
                val bytes = response.body?.bytes() ?: ByteArray(0)
                if (!response.isSuccessful) {
                    throw ShoalHttpException(response.code, extractErrorMessage(bytes, response.code))
                }
                bytes.toString(Charsets.UTF_8)
            }
        }

    private fun extractErrorMessage(bytes: ByteArray, statusCode: Int): String {
        val text = bytes.toString(Charsets.UTF_8)
        return try {
            val err = JSONObject(text).optJSONObject("error")
            val msg = err?.optString("message")?.trim()
            if (!msg.isNullOrEmpty()) msg else "HTTP $statusCode"
        } catch (_: Exception) {
            text.ifBlank { "HTTP $statusCode" }
        }
    }

    private fun enc(value: String): String =
        URLEncoder.encode(value, Charsets.UTF_8.name()).replace("+", "%20")
}
