package com.useshoal.demo.features.chat

import android.graphics.BitmapFactory
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import com.useshoal.demo.core.network.BrowserControlMode
import com.useshoal.demo.core.network.BrowserViewport
import com.useshoal.demo.core.network.RemoteBrowserLiveView
import com.useshoal.demo.core.network.RemoteBrowserTab
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import okio.ByteString
import org.json.JSONObject
import java.util.concurrent.TimeUnit
import kotlin.math.min

// MARK: - Wire Protocol Models (Pure Kotlin)

sealed class NativeBrowserFrameID {
    data class IntId(val value: Int) : NativeBrowserFrameID()
    data class StringId(val value: String) : NativeBrowserFrameID()

    fun toJsonValue(): Any = when (this) {
        is IntId -> value
        is StringId -> value
    }
}

data class NativeBrowserFrameMetadata(
    val deviceWidth: Double,
    val deviceHeight: Double,
    val offsetTop: Double? = null,
    val pageScaleFactor: Double? = null
)

data class NativeBrowserFrameHeader(
    val id: NativeBrowserFrameID,
    val metadata: NativeBrowserFrameMetadata
)

data class NativeBrowserBinaryFrame(
    val header: NativeBrowserFrameHeader,
    val jpegBytes: ByteArray
) {
    override fun equals(other: Any?): Boolean =
        other is NativeBrowserBinaryFrame && header == other.header && jpegBytes.contentEquals(other.jpegBytes)

    override fun hashCode(): Int = 31 * header.hashCode() + jpegBytes.contentHashCode()

    companion object {
        /// Wire format: `[4-byte big-endian uint32 headerLen][UTF-8 JSON header][JPEG bytes]`.
        fun parse(data: ByteArray): NativeBrowserBinaryFrame? {
            if (data.size <= 4) return null
            val headerLen = ((data[0].toInt() and 0xFF) shl 24) or
                ((data[1].toInt() and 0xFF) shl 16) or
                ((data[2].toInt() and 0xFF) shl 8) or
                (data[3].toInt() and 0xFF)
            if (headerLen <= 0 || headerLen >= data.size - 4) return null
            val headerJson = String(data, 4, headerLen, Charsets.UTF_8)
            val jpegStart = 4 + headerLen
            val jpegBytes = data.copyOfRange(jpegStart, data.size)
            if (jpegBytes.isEmpty()) return null

            return try {
                val root = JSONObject(headerJson)
                val rawId = root.opt("id") ?: return null
                val frameId = when (rawId) {
                    is Number -> NativeBrowserFrameID.IntId(rawId.toInt())
                    is String -> NativeBrowserFrameID.StringId(rawId)
                    else -> return null
                }
                val metaObj = root.optJSONObject("metadata") ?: return null
                val meta = NativeBrowserFrameMetadata(
                    deviceWidth = metaObj.optDouble("deviceWidth", 0.0),
                    deviceHeight = metaObj.optDouble("deviceHeight", 0.0),
                    offsetTop = if (metaObj.has("offsetTop")) metaObj.optDouble("offsetTop") else null,
                    pageScaleFactor = if (metaObj.has("pageScaleFactor")) metaObj.optDouble("pageScaleFactor") else null
                )
                NativeBrowserBinaryFrame(NativeBrowserFrameHeader(frameId, meta), jpegBytes)
            } catch (_: Exception) {
                null
            }
        }
    }
}

data class NativeBrowserControlHolder(
    val by: String,
    val who: String? = null
)

sealed class NativeBrowserServerEvent {
    data class Hello(val who: String?, val mode: BrowserControlMode, val viewport: BrowserViewport?) : NativeBrowserServerEvent()
    data class Control(val holder: NativeBrowserControlHolder?) : NativeBrowserServerEvent()
    data class Tabs(val tabs: List<RemoteBrowserTab>) : NativeBrowserServerEvent()
    data class Error(val code: String?, val message: String?) : NativeBrowserServerEvent()

    companion object {
        fun parse(text: String): NativeBrowserServerEvent? {
            return try {
                val raw = JSONObject(text)
                when (raw.optString("type")) {
                    "hello" -> Hello(
                        who = raw.optString("who").takeIf { it.isNotBlank() && it != "null" },
                        mode = BrowserControlMode.fromRaw(raw.optString("mode", "view")),
                        viewport = BrowserViewport.fromJson(raw.optJSONObject("viewport"))
                    )
                    "control" -> {
                        val holderObj = raw.optJSONObject("holder")
                        val by = holderObj?.optString("by")?.takeIf { it.isNotBlank() && it != "null" }
                        Control(
                            if (by != null) NativeBrowserControlHolder(by, holderObj.optString("who").takeIf(String::isNotBlank))
                            else null
                        )
                    }
                    "tabs" -> {
                        val activeId = raw.optString("active").takeIf { it.isNotBlank() && it != "null" }
                        val arr = raw.optJSONArray("tabs")
                        val rawList = mutableListOf<JSONObject>()
                        if (arr != null) {
                            for (i in 0 until arr.length()) arr.optJSONObject(i)?.let(rawList::add)
                        }
                        val nonParked = rawList.filter { !it.optBoolean("parked", false) }
                        val items = nonParked.ifEmpty { rawList }
                        val tabs = items.mapIndexed { index, item ->
                            val id = item.optString("target_id").ifBlank {
                                item.optString("id").ifBlank {
                                    item.optString("tab").ifBlank { "tab-$index" }
                                }
                            }
                            val isActive = if (activeId != null) id == activeId else item.optBoolean("active", false)
                            RemoteBrowserTab(
                                id = id,
                                title = item.optString("title", ""),
                                url = item.optString("url", ""),
                                isActive = isActive
                            )
                        }
                        Tabs(tabs)
                    }
                    "error" -> Error(
                        code = raw.optString("code").takeIf { it.isNotBlank() && it != "null" },
                        message = raw.optString("message").takeIf { it.isNotBlank() && it != "null" }
                    )
                    else -> null
                }
            } catch (_: Exception) {
                null
            }
        }
    }
}

object NativeBrowserSocketURLBuilder {
    fun build(
        socketUrl: String?,
        pageUrl: String?,
        token: String?,
        target: String? = null
    ): String? {
        val resolvedToken = resolveToken(token, pageUrl) ?: return null
        val base = socketUrl?.trim()?.takeIf(String::isNotEmpty) ?: deriveSocketUrl(pageUrl) ?: return null
        val isWs = base.startsWith("ws://")
        val httpLike = base
            .replaceFirst(Regex("^wss://"), "https://")
            .replaceFirst(Regex("^ws://"), "http://")
        val parsed = httpLike.toHttpUrlOrNull() ?: return null
        val builder = parsed.newBuilder()
            .removeAllQueryParameters("token")
            .removeAllQueryParameters("target")
            .addQueryParameter("token", resolvedToken)
        if (!target.isNullOrBlank()) {
            builder.addQueryParameter("target", target)
        }
        val rebuilt = builder.build().toString()
        return if (isWs) rebuilt.replaceFirst(Regex("^http://"), "ws://")
        else rebuilt.replaceFirst(Regex("^https://"), "wss://")
    }

    fun resolveToken(explicitToken: String?, pageUrl: String?): String? {
        if (!explicitToken.isNullOrBlank()) return explicitToken
        if (pageUrl.isNullOrBlank()) return null
        val parsed = pageUrl.toHttpUrlOrNull()
        parsed?.queryParameter("token")?.takeIf(String::isNotBlank)?.let { return it }
        val frag = pageUrl.substringAfter('#', "")
        if (frag.isNotEmpty()) {
            frag.split('&').forEach { part ->
                val eq = part.indexOf('=')
                if (eq > 0) {
                    val k = part.substring(0, eq)
                    val v = part.substring(eq + 1)
                    if ((k == "t" || k == "token") && v.isNotBlank()) return v
                }
            }
        }
        return null
    }

    private fun deriveSocketUrl(pageUrl: String?): String? {
        if (pageUrl.isNullOrBlank()) return null
        val isHttp = pageUrl.startsWith("http://") || pageUrl.startsWith("ws://")
        val httpLike = pageUrl
            .replaceFirst(Regex("^wss://"), "https://")
            .replaceFirst(Regex("^ws://"), "http://")
        val parsed = httpLike.toHttpUrlOrNull() ?: return null
        var path = parsed.encodedPath
            .removeSuffix("/embed/")
            .removeSuffix("/embed")
            .trimEnd('/')
        if (!path.endsWith("/view")) path += "/view"
        val scheme = if (isHttp) "ws" else "wss"
        return "$scheme://${parsed.host}${if (parsed.port != 80 && parsed.port != 443) ":${parsed.port}" else ""}$path"
    }
}

object NativeBrowserCoordinateMapper {
    fun mapToViewport(
        touchX: Float,
        touchY: Float,
        viewWidth: Float,
        viewHeight: Float,
        deviceWidth: Double,
        deviceHeight: Double
    ): Pair<Double, Double>? {
        if (viewWidth <= 0f || viewHeight <= 0f || deviceWidth <= 0.0 || deviceHeight <= 0.0) return null
        val scale = min(viewWidth / deviceWidth.toFloat(), viewHeight / deviceHeight.toFloat())
        val renderedW = deviceWidth.toFloat() * scale
        val renderedH = deviceHeight.toFloat() * scale
        val offsetX = (viewWidth - renderedW) / 2f
        val offsetY = (viewHeight - renderedH) / 2f
        val normX = ((touchX - offsetX) / renderedW).toDouble().coerceIn(0.0, 1.0)
        val normY = ((touchY - offsetY) / renderedH).toDouble().coerceIn(0.0, 1.0)
        return (normX * deviceWidth) to (normY * deviceHeight)
    }
}

// MARK: - Live Stream Client

class NativeBrowserStreamClient(
    private val scope: CoroutineScope,
    private val onTabsPushed: (List<RemoteBrowserTab>) -> Unit = {}
) {
    var currentFrame by mutableStateOf<ImageBitmap?>(null)
        private set
    var frameMetadata by mutableStateOf<NativeBrowserFrameMetadata?>(null)
        private set
    var isConnected by mutableStateOf(false)
        private set
    var controlHolder by mutableStateOf<NativeBrowserControlHolder?>(null)
        private set
    var liveTabs by mutableStateOf<List<RemoteBrowserTab>>(emptyList())
        private set
    var errorMessage by mutableStateOf<String?>(null)
        private set

    private val client = OkHttpClient.Builder()
        .connectTimeout(15, TimeUnit.SECONDS)
        .readTimeout(0, TimeUnit.MILLISECONDS)
        .build()
    private var socket: WebSocket? = null
    private var activeGen = 0L

    fun connect(liveView: RemoteBrowserLiveView, target: String? = null) {
        disconnect(sendRelease = false)
        val gen = ++activeGen
        val url = NativeBrowserSocketURLBuilder.build(
            socketUrl = liveView.socketUrl,
            pageUrl = liveView.url,
            token = liveView.token,
            target = target
        )
        if (url == null) {
            errorMessage = "Live view returned no valid WebSocket URL."
            return
        }
        errorMessage = null

        val listener = object : WebSocketListener() {
            override fun onOpen(webSocket: WebSocket, response: Response) {
                if (activeGen != gen) return
                scope.launch { isConnected = true }
            }

            override fun onMessage(webSocket: WebSocket, text: String) {
                if (activeGen != gen) return
                val event = NativeBrowserServerEvent.parse(text) ?: return
                scope.launch {
                    when (event) {
                        is NativeBrowserServerEvent.Hello -> {
                            errorMessage = null
                        }
                        is NativeBrowserServerEvent.Control -> {
                            controlHolder = event.holder
                        }
                        is NativeBrowserServerEvent.Tabs -> {
                            liveTabs = event.tabs
                            onTabsPushed(event.tabs)
                        }
                        is NativeBrowserServerEvent.Error -> {
                            errorMessage = event.message ?: event.code ?: "Browser stream error."
                        }
                    }
                }
            }

            override fun onMessage(webSocket: WebSocket, bytes: ByteString) {
                if (activeGen != gen) return
                val frame = NativeBrowserBinaryFrame.parse(bytes.toByteArray()) ?: return
                // Mandatory frame ack so server continues streaming
                val ack = JSONObject().put("type", "ack").put("id", frame.header.id.toJsonValue()).toString()
                webSocket.send(ack)
                scope.launch(Dispatchers.Default) {
                    val bmp = BitmapFactory.decodeByteArray(frame.jpegBytes, 0, frame.jpegBytes.size) ?: return@launch
                    val img = bmp.asImageBitmap()
                    scope.launch {
                        if (activeGen == gen) {
                            currentFrame = img
                            frameMetadata = frame.header.metadata
                        }
                    }
                }
            }

            override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) {
                if (activeGen != gen) return
                scope.launch {
                    isConnected = false
                    errorMessage = t.message ?: "Disconnected from browser stream."
                }
            }

            override fun onClosed(webSocket: WebSocket, code: Int, reason: String) {
                if (activeGen != gen) return
                scope.launch { isConnected = false }
            }
        }
        socket = client.newWebSocket(Request.Builder().url(url).build(), listener)
    }

    fun sendTap(x: Double, y: Double) {
        sendJson(JSONObject().put("type", "mouse").put("action", "click").put("x", x).put("y", y))
    }

    fun sendScroll(x: Double, y: Double, deltaY: Double) {
        sendJson(JSONObject().put("type", "wheel").put("x", x).put("y", y).put("deltaX", 0).put("deltaY", deltaY))
    }

    fun sendType(text: String) {
        sendJson(JSONObject().put("type", "type").put("text", text))
    }

    fun sendKey(key: String) {
        sendJson(JSONObject().put("type", "key").put("key", key))
    }

    fun sendNavigate(url: String) {
        sendJson(JSONObject().put("type", "navigate").put("url", url))
    }

    fun sendSwitchTab(tabId: String) {
        sendJson(JSONObject().put("type", "tab").put("action", "switch").put("target", tabId))
    }

    fun sendBack() {
        sendJson(JSONObject().put("type", "nav").put("action", "back"))
    }

    fun sendForward() {
        sendJson(JSONObject().put("type", "nav").put("action", "forward"))
    }

    fun sendReload() {
        sendJson(JSONObject().put("type", "nav").put("action", "reload"))
    }

    fun sendRelease() {
        sendJson(JSONObject().put("type", "release"))
    }

    fun disconnect(sendRelease: Boolean = true) {
        activeGen++
        val s = socket
        socket = null
        if (s != null) {
            if (sendRelease) {
                runCatching { s.send(JSONObject().put("type", "release").toString()) }
            }
            runCatching { s.close(1000, "closed") }
        }
        isConnected = false
    }

    private fun sendJson(obj: JSONObject) {
        socket?.send(obj.toString())
    }
}
