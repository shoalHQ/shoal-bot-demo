package com.useshoal.demo.features.chat

import android.annotation.SuppressLint
import android.content.Context
import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.AudioTrack
import android.media.MediaRecorder
import android.media.audiofx.AcousticEchoCanceler
import android.media.audiofx.AutomaticGainControl
import android.media.audiofx.NoiseSuppressor
import android.os.Build
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.useshoal.demo.core.network.RemoteVoiceSession
import com.useshoal.demo.core.network.RemoteVoiceToken
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeout
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import okio.ByteString
import okio.ByteString.Companion.toByteString
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.util.Base64
import java.util.Collections
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sqrt

// MARK: - URL Builder (Pure Kotlin)

object CartesiaVoiceURLBuilder {
    fun agentSessionWebSocketURL(session: RemoteVoiceSession): String? {
        val raw = session.url.trim()
        if (raw.isEmpty()) return null
        val httpLike = raw
            .replaceFirst(Regex("^wss://"), "https://")
            .replaceFirst(Regex("^ws://"), "http://")
        val parsed = httpLike.toHttpUrlOrNull() ?: return null
        val builder = parsed.newBuilder()
        if (parsed.queryParameter("cartesia_version") == null) {
            builder.addQueryParameter("cartesia_version", session.version)
        }
        builder.removeAllQueryParameters("access_token")
        builder.addQueryParameter("access_token", session.token)
        val rebuilt = builder.build().toString()
        return if (raw.startsWith("ws://")) {
            rebuilt.replaceFirst(Regex("^http://"), "ws://")
        } else {
            rebuilt.replaceFirst(Regex("^https://"), "wss://")
        }
    }

    fun sttWebSocketURL(
        token: RemoteVoiceToken,
        language: String = "en",
        minVolume: Double = 0.02,
        maxSilenceDurationSecs: Double = 0.75
    ): String {
        val base = "https://api.cartesia.ai/stt/websocket".toHttpUrlOrNull()!!
        val url = base.newBuilder()
            .addQueryParameter("model", token.sttModel)
            .addQueryParameter("cartesia_version", token.version)
            .addQueryParameter("access_token", token.token)
            .addQueryParameter("encoding", "pcm_s16le")
            .addQueryParameter("sample_rate", token.sttSampleRate.toString())
            .addQueryParameter("language", language)
            .addQueryParameter("min_volume", minVolume.toString())
            .addQueryParameter("max_silence_duration_secs", maxSilenceDurationSecs.toString())
            .build()
            .toString()
        return url.replaceFirst(Regex("^https://"), "wss://")
    }
}

// MARK: - Managed Agent Wire Protocol (Port of packages/agents-web/src/protocol.ts)

data class CartesiaAgentToolCall(
    val toolCallId: String,
    val toolName: String,
    val parameters: Map<String, String>,
    val rawParametersJson: String,
    val expectsResponse: Boolean
)

data class CartesiaAgentToolResult(
    val result: String,
    val isError: Boolean = false,
    val errorType: String? = null
)

sealed class CartesiaAgentServerEvent {
    data class SessionReady(val callId: String, val agentId: String, val inputFormat: String?) : CartesiaAgentServerEvent()
    data class AudioOutput(val pcmData: ByteArray) : CartesiaAgentServerEvent() {
        override fun equals(other: Any?): Boolean = other is AudioOutput && pcmData.contentEquals(other.pcmData)
        override fun hashCode(): Int = pcmData.contentHashCode()
    }
    data object AudioOutputClear : CartesiaAgentServerEvent()
    data class TurnStarted(val turn: Int, val role: String) : CartesiaAgentServerEvent()
    data class TurnOutputTextDelta(val turn: Int, val text: String) : CartesiaAgentServerEvent()
    data class TurnEnded(val turn: Int, val role: String, val text: String, val interrupted: Boolean) : CartesiaAgentServerEvent()
    data class ClientToolCall(val call: CartesiaAgentToolCall) : CartesiaAgentServerEvent()
    data class Error(val code: String, val message: String, val fatal: Boolean) : CartesiaAgentServerEvent()

    companion object {
        fun parse(text: String): CartesiaAgentServerEvent? {
            return try {
                val json = JSONObject(text)
                when (json.optString("type")) {
                    "session_ready" -> SessionReady(
                        callId = json.optString("call_id", ""),
                        agentId = json.optString("agent_id", ""),
                        inputFormat = json.optJSONObject("audio")?.optString("input_format")?.takeIf(String::isNotBlank)
                    )
                    "audio_output" -> {
                        val b64 = json.optString("audio", "")
                        if (b64.isEmpty()) return null
                        val pcm = Base64.getDecoder().decode(b64)
                        if (pcm.isEmpty()) null else AudioOutput(pcm)
                    }
                    "audio_output_clear" -> AudioOutputClear
                    "turn_started" -> TurnStarted(
                        turn = json.optInt("turn", 0),
                        role = json.optString("role", "assistant")
                    )
                    "turn_output_text_delta" -> TurnOutputTextDelta(
                        turn = json.optInt("turn", 0),
                        text = json.optString("text", "")
                    )
                    "turn_ended" -> TurnEnded(
                        turn = json.optInt("turn", 0),
                        role = json.optString("role", "assistant"),
                        text = json.optString("text", ""),
                        interrupted = json.optBoolean("interrupted", false)
                    )
                    "client_tool_call" -> {
                        val rawParams = json.optJSONObject("parameters") ?: JSONObject()
                        val map = LinkedHashMap<String, String>()
                        val keys = rawParams.keys()
                        while (keys.hasNext()) {
                            val k = keys.next()
                            val v = rawParams.opt(k)
                            if (v != null && v != JSONObject.NULL) {
                                map[k] = v.toString()
                            }
                        }
                        ClientToolCall(
                            CartesiaAgentToolCall(
                                toolCallId = json.optString("tool_call_id", ""),
                                toolName = json.optString("tool_name", ""),
                                parameters = map,
                                rawParametersJson = rawParams.toString(),
                                expectsResponse = json.optBoolean("expects_response", true)
                            )
                        )
                    }
                    "error" -> Error(
                        code = json.optString("code", "server_error"),
                        message = json.optString("message", "Voice session error."),
                        fatal = json.optBoolean("fatal", false)
                    )
                    else -> null
                }
            } catch (_: Exception) {
                null
            }
        }
    }
}

object CartesiaAgentClientFrame {
    const val MAX_TOOL_RESULT_BYTES = 4096
    const val MAX_ERROR_TYPE_BYTES = 256

    fun truncateUTF8(value: String, maxBytes: Int): String {
        val bytes = value.toByteArray(Charsets.UTF_8)
        if (bytes.size <= maxBytes) return value
        var end = maxBytes
        while (end > 0 && (bytes[end].toInt() and 0xC0) == 0x80) {
            end -= 1
        }
        return String(bytes, 0, end, Charsets.UTF_8)
    }

    fun sessionCreate(inputFormat: String, outputDelivery: String = "as_available"): String =
        JSONObject()
            .put("type", "session_create")
            .put(
                "audio",
                JSONObject()
                    .put("input_format", inputFormat)
                    .put("output_delivery", outputDelivery)
            )
            .toString()

    fun audioInput(pcmData: ByteArray): String =
        JSONObject()
            .put("type", "audio_input")
            .put("audio", Base64.getEncoder().encodeToString(pcmData))
            .toString()

    fun clientToolResult(toolCallId: String, result: CartesiaAgentToolResult): String =
        JSONObject().apply {
            put("type", "client_tool_result")
            put("tool_call_id", toolCallId)
            put("result", truncateUTF8(result.result, MAX_TOOL_RESULT_BYTES))
            if (result.isError) {
                put("is_error", true)
                if (!result.errorType.isNullOrBlank()) {
                    put("error_type", truncateUTF8(result.errorType, MAX_ERROR_TYPE_BYTES))
                }
            }
        }.toString()
}

// MARK: - Dictation STT Event Parser

sealed class CartesiaSTTEvent {
    data class Transcript(val text: String, val isFinal: Boolean) : CartesiaSTTEvent()
    data object FlushDone : CartesiaSTTEvent()
    data object Done : CartesiaSTTEvent()
    data class Error(val message: String) : CartesiaSTTEvent()

    companion object {
        fun parse(text: String): CartesiaSTTEvent? = try {
            val json = JSONObject(text)
            when (json.optString("type")) {
                "transcript" -> Transcript(
                    text = json.optString("text", ""),
                    isFinal = json.optBoolean("is_final", false)
                )
                "flush_done" -> FlushDone
                "done" -> Done
                "error" -> Error(
                    json.optString("message").ifBlank {
                        json.optString("error", "Speech-to-text error.")
                    }
                )
                else -> null
            }
        } catch (_: Exception) {
            null
        }
    }
}

// MARK: - Pure-Kotlin PCM Pipeline

class CartesiaPCMResampler(
    val inRate: Double,
    val outRate: Double
) {
    private val ratio: Double = (if (inRate > 0) inRate else outRate) / (if (outRate > 0) outRate else 16_000.0)
    private var buf = ArrayList<Float>()
    private var pos = 0.0

    fun process(input: FloatArray): FloatArray {
        if (input.isEmpty()) return FloatArray(0)
        if (inRate == outRate) return input

        for (s in input) buf.add(s)
        val out = ArrayList<Float>((buf.size / ratio).toInt() + 1)
        val eps = 1e-9

        if (ratio > 1.0) {
            while (pos + ratio <= buf.size + eps) {
                val start = pos
                val end = start + ratio
                var sum = 0.0
                var weight = 0.0
                val kStart = max(0, floor(start).toInt())
                val kEnd = min(buf.size, ceil(end - eps).toInt())
                for (k in kStart until kEnd) {
                    val w = min((k + 1).toDouble(), end) - max(k.toDouble(), start)
                    if (w <= 0.0) continue
                    sum += buf[k].toDouble() * w
                    weight += w
                }
                out.add(if (weight > 0.0) (sum / weight).toFloat() else 0f)
                pos = end
            }
        } else {
            while (floor(pos).toInt() + 1 < buf.size) {
                val i = floor(pos).toInt()
                val frac = (pos - i).toFloat()
                out.add(buf[i] * (1f - frac) + buf[i + 1] * frac)
                pos += ratio
            }
        }

        val drop = floor(pos + eps).toInt()
        if (drop > 0) {
            if (drop >= buf.size) {
                buf.clear()
            } else {
                buf.subList(0, drop).clear()
            }
            pos -= drop.toDouble()
        }
        return out.toFloatArray()
    }

    fun reset() {
        buf.clear()
        pos = 0.0
    }
}

class CartesiaPCMChunker(sampleRate: Int, chunkMs: Int = 40) {
    val bytesPerChunk: Int = max(1, (sampleRate.toDouble() * chunkMs.coerceIn(20, 100) / 1000.0).roundToInt()) * 2
    private var pending = ByteArrayOutputStream()

    fun push(pcmData: ByteArray): List<ByteArray> {
        if (pcmData.isEmpty()) return emptyList()
        pending.write(pcmData)
        val all = pending.toByteArray()
        val chunks = ArrayList<ByteArray>()
        var offset = 0
        while (all.size - offset >= bytesPerChunk) {
            chunks.add(all.copyOfRange(offset, offset + bytesPerChunk))
            offset += bytesPerChunk
        }
        pending = ByteArrayOutputStream()
        if (offset < all.size) {
            pending.write(all, offset, all.size - offset)
        }
        return chunks
    }

    fun flush(): ByteArray? {
        val rest = pending.toByteArray()
        pending = ByteArrayOutputStream()
        return rest.takeIf { it.isNotEmpty() }
    }

    fun reset() {
        pending = ByteArrayOutputStream()
    }
}

class CartesiaPCMCarryDecoder {
    private var carry: Byte? = null

    fun decode(incoming: ByteArray): ByteArray {
        if (incoming.isEmpty()) return ByteArray(0)
        val existing = carry
        val combined = if (existing != null) {
            carry = null
            ByteArray(incoming.size + 1).also {
                it[0] = existing
                System.arraycopy(incoming, 0, it, 1, incoming.size)
            }
        } else {
            incoming
        }
        return if (combined.size % 2 == 1) {
            carry = combined.last()
            combined.copyOfRange(0, combined.size - 1)
        } else {
            combined
        }
    }

    fun reset() {
        carry = null
    }
}

object CartesiaPCMConverter {
    fun normalizedRMS(pcm16Data: ByteArray): Double {
        val sampleCount = pcm16Data.size / 2
        if (sampleCount <= 0) return 0.0
        var sumSquares = 0.0
        var i = 0
        while (i + 1 < pcm16Data.size) {
            val lo = pcm16Data[i].toInt() and 0xFF
            val hi = pcm16Data[i + 1].toInt()
            val sample = ((hi shl 8) or lo).toShort().toDouble() / Short.MAX_VALUE.toDouble()
            sumSquares += sample * sample
            i += 2
        }
        val rms = sqrt(sumSquares / sampleCount)
        return (rms * 6.5).coerceIn(0.0, 1.0)
    }
}

// MARK: - Android Audio Voice Manager (Managed Agent + Dictation)

class CartesiaVoiceManager(
    private val context: Context,
    private val uiScope: CoroutineScope
) {
    var isListening by mutableStateOf(false)
        private set
    var isSpeaking by mutableStateOf(false)
        private set
    var isAgentSessionReady by mutableStateOf(false)
        private set
    var activeSpeaker by mutableStateOf("none")
        private set
    var micLevel by mutableDoubleStateOf(0.0)
        private set
    var liveTranscript by mutableStateOf("")
        private set
    var lastError by mutableStateOf<String?>(null)
        private set

    var onClientToolCall: (suspend (CartesiaAgentToolCall) -> CartesiaAgentToolResult)? = null
    var onSessionEnded: (() -> Unit)? = null
    var onInterimTranscript: ((String) -> Unit)? = null

    private val wsClient = OkHttpClient.Builder()
        .connectTimeout(15, TimeUnit.SECONDS)
        .readTimeout(0, TimeUnit.MILLISECONDS)
        .build()

    private val audioManager: AudioManager
        get() = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager

    private val sessionGen = AtomicLong(0L)
    private val playbackGen = AtomicLong(0L)
    private val isMutedFlag = AtomicBoolean(false)

    private var agentSocket: WebSocket? = null
    private var sttSocket: WebSocket? = null
    private var audioRecord: AudioRecord? = null
    private var audioTrack: AudioTrack? = null
    private var aec: AcousticEchoCanceler? = null
    private var ns: NoiseSuppressor? = null
    private var agc: AutomaticGainControl? = null
    private var recordJob: Job? = null
    private var playbackJob: Job? = null
    private var playbackChannel: Channel<Pair<Long, ByteArray>>? = null
    private val carryDecoder = CartesiaPCMCarryDecoder()
    private val answeredToolCallIds: MutableSet<String> = Collections.synchronizedSet(mutableSetOf())
    private val activeUserTurns: MutableSet<Int> = Collections.synchronizedSet(mutableSetOf())
    private var assistantCaption = StringBuilder()
    private var isAgentMode = false
    private var dictationAccumulated = ""
    private var dictationFinalDeferred: CompletableDeferred<String>? = null
    private var audioScope: CoroutineScope? = null

    @SuppressLint("MissingPermission")
    suspend fun startAgentCall(session: RemoteVoiceSession) {
        stopAll()
        val gen = sessionGen.get()
        isAgentMode = true
        lastError = null
        liveTranscript = ""
        assistantCaption.clear()
        activeSpeaker = "none"

        val url = CartesiaVoiceURLBuilder.agentSessionWebSocketURL(session)
            ?: throw IllegalArgumentException("Invalid voice session URL.")

        configureCommunicationAudio(enable = true)

        val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
        audioScope = scope

        val sampleRate = session.sampleRate.coerceAtLeast(16_000)
        startAudioTrack(sampleRate = sampleRate, gen = gen, scope = scope)

        val readyDeferred = CompletableDeferred<Unit>()
        val listener = object : WebSocketListener() {
            override fun onOpen(webSocket: WebSocket, response: Response) {
                if (sessionGen.get() != gen) return
                webSocket.send(CartesiaAgentClientFrame.sessionCreate(session.inputFormat, "as_available"))
            }

            override fun onMessage(webSocket: WebSocket, text: String) {
                if (sessionGen.get() != gen) return
                val event = CartesiaAgentServerEvent.parse(text) ?: return
                handleAgentEvent(event, readyDeferred, gen)
            }

            override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) {
                if (sessionGen.get() != gen) return
                val msg = t.message ?: "Voice connection failed."
                if (!readyDeferred.isCompleted) {
                    readyDeferred.completeExceptionally(IllegalStateException(msg))
                } else {
                    uiScope.launch {
                        lastError = msg
                        isAgentSessionReady = false
                        onSessionEnded?.invoke()
                    }
                }
            }

            override fun onClosed(webSocket: WebSocket, code: Int, reason: String) {
                if (sessionGen.get() != gen) return
                if (!readyDeferred.isCompleted) {
                    readyDeferred.completeExceptionally(IllegalStateException("Voice session closed ($code)."))
                } else {
                    uiScope.launch {
                        isAgentSessionReady = false
                        onSessionEnded?.invoke()
                    }
                }
            }
        }

        val socket = wsClient.newWebSocket(Request.Builder().url(url).build(), listener)
        agentSocket = socket

        withTimeout(15_000L) {
            readyDeferred.await()
        }

        startMicCapture(sampleRate = sampleRate, chunkMs = 40, gen = gen, scope = scope) { chunk ->
            if (isAgentSessionReady && sessionGen.get() == gen) {
                agentSocket?.send(CartesiaAgentClientFrame.audioInput(chunk))
            }
        }
        isListening = true
    }

    @SuppressLint("MissingPermission")
    fun startDictation(token: RemoteVoiceToken) {
        stopAll()
        val gen = sessionGen.get()
        isAgentMode = false
        lastError = null
        liveTranscript = ""
        dictationAccumulated = ""

        val url = CartesiaVoiceURLBuilder.sttWebSocketURL(token)
        val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
        audioScope = scope

        val listener = object : WebSocketListener() {
            override fun onMessage(webSocket: WebSocket, text: String) {
                if (sessionGen.get() != gen) return
                when (val event = CartesiaSTTEvent.parse(text)) {
                    is CartesiaSTTEvent.Transcript -> {
                        val trimmed = event.text.trim()
                        uiScope.launch {
                            if (event.isFinal) {
                                if (trimmed.isNotEmpty()) {
                                    dictationAccumulated = if (dictationAccumulated.isEmpty()) trimmed else "$dictationAccumulated $trimmed"
                                }
                                liveTranscript = dictationAccumulated
                                onInterimTranscript?.invoke(dictationAccumulated)
                            } else {
                                val combined = when {
                                    dictationAccumulated.isEmpty() -> trimmed
                                    trimmed.isEmpty() -> dictationAccumulated
                                    else -> "$dictationAccumulated $trimmed"
                                }
                                liveTranscript = combined
                                onInterimTranscript?.invoke(combined)
                            }
                        }
                    }
                    is CartesiaSTTEvent.FlushDone, is CartesiaSTTEvent.Done -> {
                        dictationFinalDeferred?.complete(dictationAccumulated.trim())
                    }
                    is CartesiaSTTEvent.Error -> {
                        uiScope.launch { lastError = event.message }
                    }
                    null -> Unit
                }
            }

            override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) {
                if (sessionGen.get() != gen) return
                uiScope.launch { lastError = t.message ?: "Dictation error." }
                dictationFinalDeferred?.complete(dictationAccumulated.trim())
            }
        }

        sttSocket = wsClient.newWebSocket(Request.Builder().url(url).build(), listener)
        startMicCapture(sampleRate = token.sttSampleRate, chunkMs = 40, gen = gen, scope = scope) { chunk ->
            if (sessionGen.get() == gen) {
                sttSocket?.send(chunk.toByteString(0, chunk.size))
            }
        }
        isListening = true
    }

    suspend fun finishDictation(): String {
        if (!isListening || isAgentMode) {
            stopAll()
            return ""
        }
        recordJob?.cancel()
        recordJob = null
        releaseMic()
        isListening = false
        micLevel = 0.0

        val socket = sttSocket
        if (socket != null) {
            val deferred = CompletableDeferred<String>()
            dictationFinalDeferred = deferred
            socket.send("finalize")
            socket.send("done")
            val result = runCatching {
                withTimeout(1600L) { deferred.await() }
            }.getOrDefault(dictationAccumulated.trim())
            stopAll()
            return result
        }
        val text = dictationAccumulated.trim()
        stopAll()
        return text
    }

    fun setMuted(muted: Boolean) {
        isMutedFlag.set(muted)
        if (muted) micLevel = 0.0
    }

    fun clearAgentPlayback() {
        playbackGen.incrementAndGet()
        carryDecoder.reset()
        try {
            audioTrack?.pause()
            audioTrack?.flush()
            audioTrack?.play()
        } catch (_: Exception) {
        }
        uiScope.launch {
            isSpeaking = false
            assistantCaption.clear()
            if (isAgentMode) liveTranscript = ""
            updateActiveSpeaker()
        }
    }

    fun stopAll() {
        val wasAgent = isAgentMode
        sessionGen.incrementAndGet()
        playbackGen.incrementAndGet()
        isAgentMode = false
        isAgentSessionReady = false
        isListening = false
        isSpeaking = false
        activeSpeaker = "none"
        micLevel = 0.0
        liveTranscript = ""
        assistantCaption.clear()
        activeUserTurns.clear()
        answeredToolCallIds.clear()
        carryDecoder.reset()

        dictationFinalDeferred?.complete(dictationAccumulated.trim())
        dictationFinalDeferred = null

        recordJob?.cancel()
        recordJob = null
        playbackJob?.cancel()
        playbackJob = null
        playbackChannel?.close()
        playbackChannel = null

        try {
            agentSocket?.close(1000, "session completed")
        } catch (_: Exception) {
        }
        agentSocket = null

        try {
            sttSocket?.send("done")
            sttSocket?.close(1000, "done")
        } catch (_: Exception) {
        }
        sttSocket = null

        releaseMic()
        releaseAudioTrack()
        audioScope?.cancel()
        audioScope = null

        if (wasAgent) {
            configureCommunicationAudio(enable = false)
        }
    }

    private fun handleAgentEvent(
        event: CartesiaAgentServerEvent,
        readyDeferred: CompletableDeferred<Unit>,
        gen: Long
    ) {
        when (event) {
            is CartesiaAgentServerEvent.SessionReady -> {
                uiScope.launch {
                    isAgentSessionReady = true
                    lastError = null
                }
                if (!readyDeferred.isCompleted) readyDeferred.complete(Unit)
            }
            is CartesiaAgentServerEvent.AudioOutput -> {
                val aligned = carryDecoder.decode(event.pcmData)
                if (aligned.isNotEmpty()) {
                    val pbGen = playbackGen.get()
                    playbackChannel?.trySend(pbGen to aligned)
                    uiScope.launch {
                        if (sessionGen.get() == gen && playbackGen.get() == pbGen) {
                            lastError = null
                            isSpeaking = true
                            updateActiveSpeaker()
                        }
                    }
                }
            }
            is CartesiaAgentServerEvent.AudioOutputClear -> {
                clearAgentPlayback()
            }
            is CartesiaAgentServerEvent.TurnStarted -> {
                uiScope.launch {
                    if (event.role == "user") {
                        activeUserTurns.add(event.turn)
                    }
                    assistantCaption.clear()
                    updateActiveSpeaker()
                }
            }
            is CartesiaAgentServerEvent.TurnOutputTextDelta -> {
                if (event.text.isNotEmpty()) {
                    uiScope.launch {
                        assistantCaption.append(event.text)
                        liveTranscript = assistantCaption.toString().trim()
                    }
                }
            }
            is CartesiaAgentServerEvent.TurnEnded -> {
                uiScope.launch {
                    if (event.role == "user") {
                        activeUserTurns.remove(event.turn)
                    } else if (!isSpeaking) {
                        assistantCaption.clear()
                        liveTranscript = ""
                    }
                    updateActiveSpeaker()
                }
            }
            is CartesiaAgentServerEvent.ClientToolCall -> {
                val call = event.call
                if (call.toolCallId.isBlank() || !answeredToolCallIds.add(call.toolCallId)) return
                uiScope.launch {
                    if (sessionGen.get() != gen || !isAgentMode) return@launch
                    val handler = onClientToolCall
                    val result = if (handler != null) {
                        handler(call)
                    } else {
                        CartesiaAgentToolResult("""{"error":"handler_unavailable"}""", isError = true, errorType = "HandlerUnavailable")
                    }
                    if (call.expectsResponse && sessionGen.get() == gen && isAgentMode) {
                        val frame = CartesiaAgentClientFrame.clientToolResult(call.toolCallId, result)
                        agentSocket?.send(frame)
                    }
                }
            }
            is CartesiaAgentServerEvent.Error -> {
                if (event.fatal && !readyDeferred.isCompleted) {
                    readyDeferred.completeExceptionally(IllegalStateException(event.message))
                }
                uiScope.launch {
                    lastError = event.message
                    if (event.fatal) onSessionEnded?.invoke()
                }
            }
        }
    }

    private fun updateActiveSpeaker() {
        activeSpeaker = when {
            activeUserTurns.isNotEmpty() -> "user"
            isSpeaking -> "agent"
            else -> "none"
        }
    }

    private fun startAudioTrack(sampleRate: Int, gen: Long, scope: CoroutineScope) {
        val minBuf = AudioTrack.getMinBufferSize(
            sampleRate,
            AudioFormat.CHANNEL_OUT_MONO,
            AudioFormat.ENCODING_PCM_16BIT
        ).coerceAtLeast(4096)

        val track = AudioTrack.Builder()
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                    .build()
            )
            .setAudioFormat(
                AudioFormat.Builder()
                    .setSampleRate(sampleRate)
                    .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                    .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                    .build()
            )
            .setBufferSizeInBytes(minBuf * 2)
            .setTransferMode(AudioTrack.MODE_STREAM)
            .build()
        track.play()
        audioTrack = track

        val channel = Channel<Pair<Long, ByteArray>>(Channel.UNLIMITED)
        playbackChannel = channel

        playbackJob = scope.launch {
            for ((pbGen, bytes) in channel) {
                if (sessionGen.get() != gen) break
                if (playbackGen.get() != pbGen) continue
                try {
                    track.write(bytes, 0, bytes.size, AudioTrack.WRITE_BLOCKING)
                } catch (_: Exception) {
                }
                if (channel.isEmpty) {
                    uiScope.launch {
                        if (sessionGen.get() == gen && playbackGen.get() == pbGen && channel.isEmpty) {
                            isSpeaking = false
                            if (isAgentMode && activeUserTurns.isEmpty()) {
                                assistantCaption.clear()
                                liveTranscript = ""
                            }
                            updateActiveSpeaker()
                        }
                    }
                }
            }
        }
    }

    @SuppressLint("MissingPermission")
    private fun startMicCapture(
        sampleRate: Int,
        chunkMs: Int,
        gen: Long,
        scope: CoroutineScope,
        onChunk: (ByteArray) -> Unit
    ) {
        val minBuf = AudioRecord.getMinBufferSize(
            sampleRate,
            AudioFormat.CHANNEL_IN_MONO,
            AudioFormat.ENCODING_PCM_16BIT
        ).coerceAtLeast(2048)

        val record = AudioRecord(
            MediaRecorder.AudioSource.VOICE_COMMUNICATION,
            sampleRate,
            AudioFormat.CHANNEL_IN_MONO,
            AudioFormat.ENCODING_PCM_16BIT,
            minBuf * 2
        )
        audioRecord = record

        val sessionId = record.audioSessionId
        if (AcousticEchoCanceler.isAvailable()) {
            aec = runCatching { AcousticEchoCanceler.create(sessionId)?.apply { enabled = true } }.getOrNull()
        }
        if (NoiseSuppressor.isAvailable()) {
            ns = runCatching { NoiseSuppressor.create(sessionId)?.apply { enabled = true } }.getOrNull()
        }
        if (AutomaticGainControl.isAvailable()) {
            agc = runCatching { AutomaticGainControl.create(sessionId)?.apply { enabled = true } }.getOrNull()
        }

        val chunker = CartesiaPCMChunker(sampleRate = sampleRate, chunkMs = chunkMs)
        val readBuf = ByteArray(chunker.bytesPerChunk)

        record.startRecording()
        recordJob = scope.launch {
            while (isActive && sessionGen.get() == gen) {
                val read = record.read(readBuf, 0, readBuf.size)
                if (read > 0) {
                    val muted = isMutedFlag.get()
                    val pcm = if (muted) ByteArray(read) else readBuf.copyOf(read)
                    val level = if (muted) 0.0 else CartesiaPCMConverter.normalizedRMS(pcm)
                    uiScope.launch {
                        if (sessionGen.get() == gen) {
                            micLevel = micLevel * 0.55 + level * 0.45
                        }
                    }
                    for (chunk in chunker.push(pcm)) {
                        onChunk(chunk)
                    }
                } else {
                    delay(10L)
                }
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun configureCommunicationAudio(enable: Boolean) {
        try {
            val am = audioManager
            if (enable) {
                am.mode = AudioManager.MODE_IN_COMMUNICATION
                val hasExternal = am.getDevices(AudioManager.GET_DEVICES_OUTPUTS).any { dev ->
                    dev.type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO ||
                        dev.type == AudioDeviceInfo.TYPE_BLUETOOTH_A2DP ||
                        dev.type == AudioDeviceInfo.TYPE_WIRED_HEADSET ||
                        dev.type == AudioDeviceInfo.TYPE_WIRED_HEADPHONES ||
                        dev.type == AudioDeviceInfo.TYPE_USB_HEADSET ||
                        (Build.VERSION.SDK_INT >= 31 && dev.type == AudioDeviceInfo.TYPE_BLE_HEADSET)
                }
                if (!hasExternal) {
                    if (Build.VERSION.SDK_INT >= 31) {
                        val speaker = am.availableCommunicationDevices.firstOrNull {
                            it.type == AudioDeviceInfo.TYPE_BUILTIN_SPEAKER
                        }
                        if (speaker != null) am.setCommunicationDevice(speaker)
                    } else {
                        am.isSpeakerphoneOn = true
                    }
                }
            } else {
                if (Build.VERSION.SDK_INT >= 31) {
                    am.clearCommunicationDevice()
                } else {
                    am.isSpeakerphoneOn = false
                }
                am.mode = AudioManager.MODE_NORMAL
            }
        } catch (_: Exception) {
        }
    }

    private fun releaseMic() {
        runCatching { aec?.release() }
        aec = null
        runCatching { ns?.release() }
        ns = null
        runCatching { agc?.release() }
        agc = null
        runCatching {
            audioRecord?.stop()
            audioRecord?.release()
        }
        audioRecord = null
    }

    private fun releaseAudioTrack() {
        runCatching {
            audioTrack?.stop()
            audioTrack?.release()
        }
        audioTrack = null
    }
}
