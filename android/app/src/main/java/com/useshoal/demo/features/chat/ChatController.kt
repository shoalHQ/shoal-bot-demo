package com.useshoal.demo.features.chat

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.useshoal.demo.core.network.BrowserControlMode
import com.useshoal.demo.core.network.BrowserViewport
import com.useshoal.demo.core.network.RemoteBot
import com.useshoal.demo.core.network.RemoteBrowserLiveView
import com.useshoal.demo.core.network.RemoteBrowserStatus
import com.useshoal.demo.core.network.RemoteBrowserTab
import com.useshoal.demo.core.network.RemoteMessage
import com.useshoal.demo.core.network.RunStreamEvent
import com.useshoal.demo.core.network.ShoalBackendClient
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.time.Instant
import java.util.UUID

class ChatController(
    private val scope: CoroutineScope,
    private val backend: ShoalBackendClient? = null,
    val voiceManager: CartesiaVoiceManager? = null,
    private val cacheDir: File? = null,
    private val typingDelayMs: Long = 550L,
    private val streamDelayMs: Long = 28L,
    private val voiceConnectDelayMs: Long = 800L,
    initialBots: List<Bot> = DummyChatData.bots()
) {
    val bots = mutableStateListOf<Bot>().apply { addAll(initialBots) }
    val messages = mutableStateListOf<ChatMessage>()
    val pendingAttachments = mutableStateListOf<Attachment>()

    var activeBotId by mutableStateOf<String?>(initialBots.firstOrNull()?.id)
        private set
    var inputText by mutableStateOf("")
    var isResponding by mutableStateOf(false)
        private set
    var streamingMessageId by mutableStateOf<String?>(null)
        private set
    var voiceCallPhase by mutableStateOf(VoiceCallPhase.IDLE)
        private set
    var voiceCallMuted by mutableStateOf(false)
        private set
    var isDictating by mutableStateOf(false)
        private set
    var isBootstrappingNewBot by mutableStateOf(false)
        private set
    var isBackendConnected by mutableStateOf(false)
        private set
    var isLoadingRemote by mutableStateOf(false)
        private set
    var activeRunId by mutableStateOf<String?>(null)
        private set
    var browserStatus by mutableStateOf<RemoteBrowserStatus?>(null)
        private set
    var browserTabs by mutableStateOf<List<RemoteBrowserTab>>(emptyList())
        private set
    var hasLoadedBrowserTabs by mutableStateOf(false)
        private set
    var backendError by mutableStateOf<String?>(null)
    var voiceError by mutableStateOf<String?>(null)
    var highlightedMessageId by mutableStateOf<String?>(null)
    var scrollToBottomEpoch by mutableStateOf(0)
        private set
    var scrollToBottomAnimated by mutableStateOf(false)
        private set

    val displayedVoiceError: String? get() = voiceError ?: voiceManager?.lastError
    val voiceMicLevel: Double get() = voiceManager?.micLevel ?: 0.0
    val isVoiceSpeaking: Boolean get() = voiceManager?.isSpeaking ?: false
    val voiceLiveTranscript: String get() = voiceManager?.liveTranscript ?: ""
    val isBrowserRunning: Boolean get() = browserStatus?.isRunning == true
    val displayedBrowserTabCount: Int
        get() = if (hasLoadedBrowserTabs) browserTabs.size else (browserStatus?.tabs ?: 0)

    private var responseJob: Job? = null
    private var voiceJob: Job? = null
    private var dictationJob: Job? = null
    private var browserPollJob: Job? = null
    private var activeBrowserWatchJob: Job? = null
    private var voiceCallStartedAtMs: Long = 0L
    private var dictationBaseText = ""

    init {
        initialBots.firstOrNull()?.let { messages.addAll(it.messages) }
    }

    val activeBot: Bot?
        get() = activeBotId?.let { id -> bots.firstOrNull { it.id == id } }

    val canSend: Boolean
        get() = (inputText.trim().isNotEmpty() || pendingAttachments.isNotEmpty()) &&
            !isResponding &&
            voiceCallPhase == VoiceCallPhase.IDLE

    companion object {
        fun isVoiceStopCommand(text: String): Boolean {
            val normalized = text.lowercase()
                .replace(Regex("[^a-z0-9\\s]"), " ")
                .trim()
                .replace(Regex("\\s+"), " ")
            return normalized in setOf("stop", "cancel", "never mind", "nevermind", "stop that", "cancel that")
        }

        private fun normalizeBrowserUrl(raw: String): String {
            val t = raw.trim()
            if (t.isEmpty()) return ""
            return if (t.startsWith("http://") || t.startsWith("https://")) t else "https://$t"
        }

        private fun parseIsoMillis(raw: String?): Long {
            if (raw.isNullOrBlank()) return System.currentTimeMillis()
            return runCatching { Instant.parse(raw).toEpochMilli() }.getOrDefault(System.currentTimeMillis())
        }

        private fun mapRemoteBot(remote: RemoteBot): Bot = Bot(
            agentId = remote.agentId,
            computerId = remote.computerId,
            computerStatus = remote.status,
            mailAddress = remote.mailAddress,
            provider = remote.provider,
            model = remote.model,
            name = remote.name,
            tagline = remote.tagline,
            persona = remote.persona,
            icon = BotIcon.SPARKLES,
            style = BotStyle.fromRaw(remote.style),
            mascot = BotMascotStyle.fromRaw(remote.mascot),
            isStarred = remote.isStarred,
            preview = remote.tagline,
            updatedAtMillis = parseIsoMillis(remote.updatedAt),
            messages = emptyList()
        )
    }

    // MARK: - Backend Sync

    fun connectAndLoadBots() {
        val client = backend ?: return
        scope.launch {
            isLoadingRemote = true
            backendError = null
            try {
                val remoteBots = client.listBots()
                if (remoteBots.isEmpty()) {
                    isBackendConnected = true
                    return@launch
                }
                val mapped = remoteBots.map(::mapRemoteBot)
                bots.clear()
                bots.addAll(mapped)
                isBackendConnected = true
                val first = mapped.first()
                activeBotId = first.id
                loadConversation(first)
            } catch (e: Exception) {
                isBackendConnected = false
                backendError = e.message ?: "Unable to connect to backend."
                runCatching { android.util.Log.e("ShoalBot", "connectAndLoadBots failed: ${e.message}", e) }
            } finally {
                isLoadingRemote = false
            }
        }
    }

    fun loadConversation(bot: Bot) {
        val client = backend ?: return
        val agentId = bot.agentId ?: return
        if (!isBackendConnected) return

        scope.launch {
            isLoadingRemote = true
            try {
                val response = client.fetchConversation(agentId)
                if (activeBotId != bot.id) return@launch
                val mapped = reconcileRemoteMessages(response.messages)
                messages.clear()
                messages.addAll(mapped)
                scrollToBottomAnimated = false
                scrollToBottomEpoch++
                val run = response.run
                val running = run != null && (run.state == "queued" || run.state == "running")
                activeRunId = if (running) run.id else null
                val idx = bots.indexOfFirst { it.id == bot.id }
                if (idx >= 0) {
                    bots[idx] = bots[idx].copy(messages = mapped, lastRunId = run?.id)
                }
                if (run != null && (run.state == "queued" || run.state == "running")) {
                    isResponding = true
                    startBrowserPollingIfNeeded()
                    streamOrPollRun(client, agentId, run.id, bot.id, placeholderId = null)
                }
                refreshBrowserStatus()
            } catch (e: Exception) {
                backendError = e.message
            } finally {
                isLoadingRemote = false
            }
        }
    }

    // MARK: - Browser Controls

    suspend fun refreshBrowserStatus() {
        val client = backend ?: return
        val agentId = activeBot?.agentId ?: return
        if (!isBackendConnected) return
        val status = runCatching { client.fetchBrowserStatus(agentId) }.getOrNull() ?: return
        if (activeBot?.agentId != agentId) return
        browserStatus = status
        if (status.isRunning && !isResponding) {
            startActiveBrowserWatchIfNeeded()
        } else if (!status.isRunning) {
            browserTabs = emptyList()
            hasLoadedBrowserTabs = false
            stopActiveBrowserWatch()
        }
    }

    fun applyPushedBrowserTabs(tabs: List<RemoteBrowserTab>) {
        if (!isBrowserRunning) return
        browserTabs = tabs
        hasLoadedBrowserTabs = true
    }

    suspend fun refreshBrowserTabs() {
        val client = backend ?: return
        val agentId = activeBot?.agentId ?: return
        if (!isBackendConnected || !isBrowserRunning) {
            if (!isBrowserRunning) {
                browserTabs = emptyList()
                hasLoadedBrowserTabs = false
            }
            return
        }
        val tabs = runCatching { client.fetchBrowserTabs(agentId) }.getOrNull() ?: return
        if (activeBot?.agentId == agentId) {
            browserTabs = tabs
            hasLoadedBrowserTabs = true
        }
    }

    suspend fun requestBrowserLiveView(
        mode: BrowserControlMode,
        viewport: BrowserViewport
    ): RemoteBrowserLiveView {
        val client = backend ?: throw IllegalStateException("Backend unavailable.")
        val agentId = activeBot?.agentId ?: throw IllegalStateException("No active bot.")
        refreshBrowserStatus()
        if (!isBrowserRunning) throw IllegalStateException("The browser session has closed.")
        val lv = client.createBrowserLiveView(agentId, mode, viewport, embed = true)
        refreshBrowserStatus()
        refreshBrowserTabs()
        return lv
    }

    suspend fun releaseBrowserControl() {
        val client = backend ?: return
        val agentId = activeBot?.agentId ?: return
        if (isBrowserRunning) {
            runCatching {
                client.createBrowserLiveView(
                    agentId,
                    BrowserControlMode.VIEW,
                    BrowserViewport(390, 740, mobile = true, touch = true, scale = 2.0),
                    embed = true
                )
            }
        }
        refreshBrowserStatus()
    }

    suspend fun openBrowserTab(rawUrl: String) {
        val client = backend ?: return
        val agentId = activeBot?.agentId ?: return
        val url = normalizeBrowserUrl(rawUrl)
        if (url.isEmpty()) return
        client.openBrowserTab(agentId, url)
        refreshBrowserTabs()
        refreshBrowserStatus()
    }

    suspend fun closeBrowserTab(tabId: String) {
        val client = backend ?: return
        val agentId = activeBot?.agentId ?: return
        browserTabs = browserTabs.filterNot { it.id == tabId }
        hasLoadedBrowserTabs = true
        client.closeBrowserTab(agentId, tabId)
        refreshBrowserTabs()
        refreshBrowserStatus()
    }

    suspend fun stopBrowser() {
        val client = backend ?: return
        val agentId = activeBot?.agentId ?: return
        client.stopBrowser(agentId)
        browserTabs = emptyList()
        hasLoadedBrowserTabs = false
        refreshBrowserStatus()
    }

    private fun startBrowserPollingIfNeeded() {
        if (!isBackendConnected || activeBot?.agentId == null) return
        stopActiveBrowserWatch()
        browserPollJob?.cancel()
        browserPollJob = scope.launch {
            while (isActive && isResponding) {
                refreshBrowserStatus()
                delay(2500L)
            }
        }
    }

    private fun stopBrowserPolling() {
        browserPollJob?.cancel()
        browserPollJob = null
    }

    private fun startActiveBrowserWatchIfNeeded() {
        if (!isBackendConnected || !isBrowserRunning || isResponding || activeBrowserWatchJob != null) return
        activeBrowserWatchJob = scope.launch {
            while (isActive && isBrowserRunning && !isResponding) {
                delay(10_000L)
                refreshBrowserStatus()
            }
            activeBrowserWatchJob = null
        }
    }

    private fun stopActiveBrowserWatch() {
        activeBrowserWatchJob?.cancel()
        activeBrowserWatchJob = null
    }

    // MARK: - Attachments

    fun addAttachment(attachment: Attachment) {
        pendingAttachments.add(attachment)
    }

    fun removeAttachment(attachment: Attachment) {
        pendingAttachments.removeAll { it.id == attachment.id }
    }

    // MARK: - File Previews

    suspend fun downloadPreviewFile(fileRef: MessageFileRef): File = withContext(Dispatchers.IO) {
        val client = backend ?: throw IllegalStateException("Backend unavailable.")
        val agentId = activeBot?.agentId ?: throw IllegalStateException("No active bot.")
        val dir = File(cacheDir ?: File(System.getProperty("java.io.tmpdir") ?: "/tmp"), "shoal_previews/$agentId")
        if (!dir.exists()) dir.mkdirs()
        val safeName = fileRef.path.replace(Regex("[^A-Za-z0-9._-]"), "_")
        val target = File(dir, safeName)
        if (target.exists() && target.length() > 0L) {
            return@withContext target
        }
        val bytes = client.downloadFile(agentId, fileRef.path)
        target.writeBytes(bytes)
        target
    }

    // MARK: - Managed Cartesia Voice Companion Calls

    fun startVoiceCall() {
        if (voiceCallPhase != VoiceCallPhase.IDLE) return
        voiceCallMuted = false
        voiceError = null
        voiceCallStartedAtMs = System.currentTimeMillis()
        voiceCallPhase = VoiceCallPhase.CONNECTING
        voiceJob?.cancel()

        val client = backend
        val vm = voiceManager
        if (client == null || vm == null || !isBackendConnected) {
            voiceJob = scope.launch {
                delay(voiceConnectDelayMs)
                if (voiceCallPhase != VoiceCallPhase.CONNECTING) return@launch
                voiceCallPhase = VoiceCallPhase.START_TALKING
                delay(650L)
                if (voiceCallPhase == VoiceCallPhase.START_TALKING) {
                    voiceCallPhase = VoiceCallPhase.ACTIVE
                }
            }
            return
        }

        vm.onClientToolCall = { call -> handleVoiceToolCall(call) }
        vm.onSessionEnded = {
            if (voiceCallPhase != VoiceCallPhase.IDLE) {
                endVoiceCall(appendHistory = true)
            }
        }

        voiceJob = scope.launch {
            try {
                val session = client.createVoiceSession(activeBot?.agentId)
                if (voiceCallPhase != VoiceCallPhase.CONNECTING) return@launch
                vm.startAgentCall(session)
                if (voiceCallPhase != VoiceCallPhase.CONNECTING) {
                    vm.stopAll()
                    return@launch
                }
                voiceCallPhase = VoiceCallPhase.START_TALKING
                delay(650L)
                if (voiceCallPhase == VoiceCallPhase.START_TALKING) {
                    voiceCallPhase = VoiceCallPhase.ACTIVE
                }
            } catch (e: Exception) {
                val msg = e.message ?: "Unable to start voice call."
                voiceError = msg
                backendError = msg
                vm.stopAll()
                delay(2200L)
                if (voiceCallPhase == VoiceCallPhase.CONNECTING) {
                    endVoiceCall(appendHistory = false)
                }
            }
        }
    }

    fun toggleVoiceCallMute() {
        if (voiceCallPhase == VoiceCallPhase.IDLE) return
        voiceCallMuted = !voiceCallMuted
        voiceManager?.setMuted(voiceCallMuted)
    }

    fun interruptVoiceSpeech() {
        if (voiceCallPhase == VoiceCallPhase.IDLE) return
        voiceManager?.clearAgentPlayback()
    }

    fun endVoiceCall(appendHistory: Boolean = false) {
        val previous = voiceCallPhase
        val started = voiceCallStartedAtMs
        voiceJob?.cancel()
        voiceJob = null
        voiceManager?.stopAll()
        voiceError = null
        voiceCallPhase = VoiceCallPhase.IDLE
        voiceCallMuted = false
        voiceCallStartedAtMs = 0L

        if (appendHistory && (previous == VoiceCallPhase.START_TALKING || previous == VoiceCallPhase.ACTIVE)) {
            val elapsedSec = ((System.currentTimeMillis() - started) / 1000L).coerceAtLeast(1L)
            val formatted = "%d:%02d".format(elapsedSec / 60L, elapsedSec % 60L)
            messages.add(
                ChatMessage(
                    role = MessageRole.ASSISTANT,
                    text = "",
                    kind = MessageKind.VoiceCall(duration = formatted)
                )
            )
            syncActiveBot()
        }
    }

    // MARK: - Voice Companion Workspace Watcher Tools

    suspend fun handleVoiceToolCall(call: CartesiaAgentToolCall): CartesiaAgentToolResult {
        return when (call.toolName) {
            "get_workspace_status" -> CartesiaAgentToolResult(buildWorkspaceStatusJson())

            "instruct_shoal_bot" -> {
                val instruction = call.parameters["instruction"]?.trim().orEmpty()
                if (instruction.isEmpty()) {
                    CartesiaAgentToolResult("""{"error":"instruction is required"}""", isError = true, errorType = "InvalidArguments")
                } else {
                    delegateInstructionToBot(instruction)
                }
            }

            "stop_shoal_bot" -> {
                stopResponding(cancelRemote = true)
                CartesiaAgentToolResult("""{"status":"stopped"}""")
            }

            "respond_to_bot_prompt" -> {
                val decision = call.parameters["decision"]?.lowercase()
                val approvalMsg = messages.lastOrNull { it.approval?.state == "waiting" }
                if ((decision == "approve" || decision == "deny") && approvalMsg != null) {
                    decideApproval(approvalMsg, approve = decision == "approve")
                    return CartesiaAgentToolResult(
                        JSONObject()
                            .put("status", if (decision == "approve") "approved" else "denied")
                            .put("kind", "approval")
                            .toString()
                    )
                }
                val answer = call.parameters["answer"]?.trim().orEmpty()
                val questionMsg = messages.lastOrNull { it.question?.state == "waiting" }
                if (answer.isNotEmpty() && questionMsg != null) {
                    answerQuestion(questionMsg, answer)
                    return CartesiaAgentToolResult(
                        JSONObject()
                            .put("status", "answered")
                            .put("kind", "question")
                            .toString()
                    )
                }
                CartesiaAgentToolResult("""{"status":"no_pending_prompt"}""")
            }

            else -> CartesiaAgentToolResult(
                JSONObject().put("error", "Unknown tool: ${call.toolName}").toString(),
                isError = true,
                errorType = "UnknownTool"
            )
        }
    }

    private fun buildWorkspaceStatusJson(): String {
        val obj = JSONObject()
        obj.put("bot_name", activeBot?.name ?: "Shoal Bot")
        obj.put("is_working", isResponding)
        obj.put("active_run_state", if (activeRunId != null) (if (isResponding) "running" else "active") else "idle")

        val browser = JSONObject()
            .put("running", isBrowserRunning)
            .put("tabs", displayedBrowserTabCount)
            .put("controller", browserStatus?.controller ?: "agent")
        val activeTab = browserTabs.firstOrNull { it.isActive } ?: browserTabs.firstOrNull()
        if (activeTab != null) {
            browser.put("active_tab_host", activeTab.displayHost)
            browser.put("active_tab_title", activeTab.title.take(80))
        }
        obj.put("browser", browser)

        messages.lastOrNull { it.question?.state == "waiting" }?.let { q ->
            obj.put(
                "pending_question",
                JSONObject()
                    .put("text", q.text.take(240))
                    .put("choices", JSONArray(q.question?.choices ?: emptyList<String>()))
            )
        }
        messages.lastOrNull { it.approval?.state == "waiting" }?.let { a ->
            obj.put(
                "pending_approval",
                JSONObject()
                    .put("tool", a.approval?.tool ?: "action")
                    .put("action", (a.approval?.action ?: a.text).take(200))
            )
        }
        val tail = JSONArray()
        messages.takeLast(8).forEach { msg ->
            val cleaned = msg.text.replace('\n', ' ').trim()
            if (cleaned.isNotEmpty()) {
                tail.put(
                    JSONObject()
                        .put("role", if (msg.role == MessageRole.USER) "user" else "assistant")
                        .put("text", cleaned.take(260))
                )
            }
        }
        obj.put("recent_messages", tail)
        return CartesiaAgentClientFrame.truncateUTF8(obj.toString(), 3800)
    }

    private suspend fun delegateInstructionToBot(instruction: String): CartesiaAgentToolResult {
        val bot = activeBot ?: return CartesiaAgentToolResult(
            """{"error":"no_active_bot"}""",
            isError = true,
            errorType = "NoActiveBot"
        )

        // Preserve activeRunId so running Shoal tasks are steered rather than stopped
        responseJob?.cancel()
        responseJob = null
        finalizeStreamingFlags()
        removeOrphanedStreamingPlaceholders()
        streamingMessageId = null

        messages.add(ChatMessage(role = MessageRole.USER, text = instruction))
        syncActiveBot()

        val client = backend
        val agentId = bot.agentId
        if (client != null && isBackendConnected && agentId != null) {
            sendRemoteMessage(client, agentId, bot, instruction)
        } else {
            streamLocalReply(bot, instruction)
        }

        val started = System.currentTimeMillis()
        var needsInput = false
        while (System.currentTimeMillis() - started < 48_000L) {
            delay(250L)
            if (!isResponding) break
            if (messages.any { it.question?.state == "waiting" || it.approval?.state == "waiting" }) {
                needsInput = true
                break
            }
        }

        val status = when {
            needsInput -> "needs_input"
            isResponding -> "still_running"
            else -> "completed"
        }

        val out = JSONObject()
            .put("status", status)
            .put("browser_running", isBrowserRunning)
        messages.lastOrNull { it.role == MessageRole.ASSISTANT && it.text.isNotBlank() }?.let {
            out.put("latest_assistant_reply", it.text.take(1600))
        }
        messages.lastOrNull { it.question?.state == "waiting" }?.let {
            out.put("pending_question", it.text.take(240))
        }
        messages.lastOrNull { it.approval?.state == "waiting" }?.let {
            out.put("pending_approval", (it.approval?.action ?: it.text).take(200))
        }
        return CartesiaAgentToolResult(CartesiaAgentClientFrame.truncateUTF8(out.toString(), 3800))
    }

    // MARK: - Dictation (ink-whisper)

    fun toggleDictation() {
        val vm = voiceManager
        val client = backend
        if (isDictating) {
            dictationJob?.cancel()
            dictationJob = null
            if (client != null && vm != null && isBackendConnected && vm.isListening) {
                scope.launch {
                    val finalText = vm.finishDictation()
                    if (finalText.isNotEmpty()) {
                        inputText = combineDictation(finalText)
                    }
                    dictationBaseText = ""
                    isDictating = false
                }
            } else {
                isDictating = false
            }
            return
        }

        if (voiceCallPhase != VoiceCallPhase.IDLE || isResponding) return
        isDictating = true
        voiceError = null

        if (client == null || vm == null || !isBackendConnected) {
            dictationJob = scope.launch {
                delay(750L)
                if (!isDictating) return@launch
                val phrase = "What files do you have on your computer?"
                inputText = if (inputText.isBlank()) phrase else "$inputText $phrase"
                isDictating = false
            }
            return
        }

        dictationBaseText = inputText.trim()
        vm.onInterimTranscript = { transcript ->
            if (isDictating) inputText = combineDictation(transcript)
        }
        dictationJob = scope.launch {
            try {
                val token = client.fetchVoiceToken()
                if (!isDictating) return@launch
                vm.startDictation(token)
            } catch (e: Exception) {
                voiceError = e.message ?: "Dictation failed."
                vm.stopAll()
                dictationBaseText = ""
                isDictating = false
            }
        }
    }

    private fun combineDictation(transcript: String): String {
        val t = transcript.trim()
        if (t.isEmpty()) return dictationBaseText
        return if (dictationBaseText.isEmpty()) t else "$dictationBaseText $t"
    }

    // MARK: - Bot Management

    fun selectBot(bot: Bot) {
        stopResponding(cancelRemote = false)
        stopBrowserPolling()
        stopActiveBrowserWatch()
        endVoiceCall()
        activeBotId = bot.id
        activeRunId = null
        browserStatus = null
        browserTabs = emptyList()
        hasLoadedBrowserTabs = false
        messages.clear()
        messages.addAll(bot.messages)
        scrollToBottomAnimated = false
        scrollToBottomEpoch++
        inputText = ""
        pendingAttachments.clear()
        highlightedMessageId = null
        if (backend != null && isBackendConnected && bot.agentId != null) {
            loadConversation(bot)
        }
    }

    fun quickCreateNewBot(): Bot {
        stopResponding(cancelRemote = false)
        endVoiceCall()
        val existingNames = bots.map { it.name }.toSet()
        var candidate = "New Bot"
        var suffix = 2
        while (candidate in existingNames) {
            candidate = "New Bot $suffix"
            suffix++
        }
        val bot = Bot(
            name = candidate,
            tagline = "Personal assistant",
            persona = "You are a helpful, concise new bot with your own Shoal computer.",
            icon = BotIcon.SPARKLES,
            style = BotStyle.CONCISE,
            mascot = BotMascotStyle.BLUE_BEAN,
            preview = "Setting up…",
            updatedAtMillis = System.currentTimeMillis(),
            messages = emptyList()
        )
        bots.add(0, bot)
        activeBotId = bot.id
        messages.clear()
        inputText = ""
        pendingAttachments.clear()
        isBootstrappingNewBot = true

        val client = backend
        if (client != null && isBackendConnected) {
            scope.launch {
                try {
                    val remote = client.createBot(bot.name, bot.tagline, bot.persona, bot.mascot.rawValue, bot.style.rawValue)
                    applyRemoteMetadata(remote, bot.id)
                    if (activeBotId == bot.id) {
                        messages.add(ChatMessage(role = MessageRole.ASSISTANT, text = GrokbotResponder.greeting(bot)))
                        isBootstrappingNewBot = false
                        syncActiveBot()
                    }
                } catch (e: Exception) {
                    backendError = e.message
                    if (activeBotId == bot.id) {
                        messages.add(ChatMessage(role = MessageRole.ASSISTANT, text = "Couldn't provision Shoal computer: ${e.message}"))
                        isBootstrappingNewBot = false
                        syncActiveBot()
                    }
                }
            }
        } else {
            scope.launch {
                delay(650L)
                if (activeBotId == bot.id) {
                    messages.add(ChatMessage(role = MessageRole.ASSISTANT, text = GrokbotResponder.greeting(bot)))
                    isBootstrappingNewBot = false
                    syncActiveBot()
                }
            }
        }
        return bot
    }

    fun createBot(
        name: String,
        tagline: String,
        persona: String,
        icon: BotIcon,
        style: BotStyle,
        mascot: BotMascotStyle = BotMascotStyle.BLUE_BEAN
    ): Bot {
        stopResponding(cancelRemote = false)
        endVoiceCall()
        val trimmedName = name.trim()
        val trimmedTagline = tagline.trim().ifEmpty { "Custom bot" }
        var bot = Bot(
            name = trimmedName,
            tagline = trimmedTagline,
            persona = persona.trim(),
            icon = icon,
            style = style,
            mascot = mascot,
            preview = "New bot created",
            updatedAtMillis = System.currentTimeMillis(),
            messages = emptyList()
        )
        val intro = ChatMessage(role = MessageRole.ASSISTANT, text = GrokbotResponder.greeting(bot))
        bot = bot.copy(preview = intro.text, messages = listOf(intro))
        bots.add(0, bot)
        activeBotId = bot.id
        messages.clear()
        messages.addAll(bot.messages)
        scrollToBottomAnimated = false
        scrollToBottomEpoch++
        inputText = ""
        pendingAttachments.clear()

        val client = backend
        if (client != null && isBackendConnected) {
            scope.launch {
                runCatching {
                    client.createBot(bot.name, bot.tagline, bot.persona, bot.mascot.rawValue, bot.style.rawValue)
                }.onSuccess { applyRemoteMetadata(it, bot.id) }
                    .onFailure { backendError = it.message }
            }
        }
        return bot
    }

    fun updateBot(
        bot: Bot,
        name: String,
        tagline: String,
        persona: String,
        icon: BotIcon,
        style: BotStyle,
        mascot: BotMascotStyle? = null
    ) {
        val index = bots.indexOfFirst { it.id == bot.id }
        if (index < 0) return
        val updated = bots[index].copy(
            name = name.trim().ifEmpty { bot.name },
            tagline = tagline.trim().ifEmpty { "Custom bot" },
            persona = persona.trim(),
            icon = icon,
            style = style,
            mascot = mascot ?: bot.mascot,
            updatedAtMillis = System.currentTimeMillis()
        )
        bots[index] = updated
        if (activeBotId == bot.id && messages.isEmpty()) {
            messages.addAll(updated.messages)
        }
        val client = backend
        val agentId = updated.agentId
        if (client != null && isBackendConnected && agentId != null) {
            scope.launch {
                runCatching {
                    client.updateBot(agentId, updated.name, updated.tagline, updated.persona, updated.mascot.rawValue, updated.style.rawValue)
                }.onSuccess { applyRemoteMetadata(it, updated.id) }
                    .onFailure { backendError = it.message }
            }
        }
    }

    fun deleteBot(bot: Bot) {
        val index = bots.indexOfFirst { it.id == bot.id }
        if (index < 0) return
        val agentId = bot.agentId
        if (activeBotId == bot.id) {
            stopResponding(cancelRemote = false)
            endVoiceCall()
            bots.removeAt(index)
            val next = bots.firstOrNull()
            activeBotId = next?.id
            messages.clear()
            if (next != null) {
                messages.addAll(next.messages)
                if (backend != null && isBackendConnected && next.agentId != null) {
                    loadConversation(next)
                }
            }
        } else {
            bots.removeAt(index)
        }
        val client = backend
        if (client != null && isBackendConnected && agentId != null) {
            scope.launch { runCatching { client.deleteBot(agentId) } }
        }
    }

    private fun applyRemoteMetadata(remote: RemoteBot, localId: String) {
        val idx = bots.indexOfFirst { it.id == localId }
        if (idx < 0) return
        bots[idx] = bots[idx].copy(
            agentId = remote.agentId,
            computerId = remote.computerId,
            computerStatus = remote.status,
            mailAddress = remote.mailAddress,
            provider = remote.provider,
            model = remote.model
        )
    }

    // MARK: - Messaging

    fun removeOrphanedStreamingPlaceholders() {
        messages.removeAll { it.isStreaming && it.text.trim().isEmpty() }
    }

    private fun finalizeStreamingFlags() {
        for (i in messages.indices) {
            if (messages[i].isStreaming) {
                messages[i] = messages[i].copy(isStreaming = false)
            }
        }
    }

    fun sendPrompt(prompt: String) {
        inputText = prompt
        sendMessage()
    }

    fun sendMessage() {
        val prompt = inputText.trim()
        val bot = activeBot ?: return
        if ((prompt.isEmpty() && pendingAttachments.isEmpty()) || isResponding) return

        val composed = if (pendingAttachments.isNotEmpty()) {
            val names = pendingAttachments.joinToString(", ") { it.name }
            if (prompt.isEmpty()) "Attached: $names" else "$prompt\nAttached: $names"
        } else prompt

        inputText = ""
        pendingAttachments.clear()
        removeOrphanedStreamingPlaceholders()
        messages.add(ChatMessage(role = MessageRole.USER, text = composed))
        scrollToBottomAnimated = true
        scrollToBottomEpoch++
        syncActiveBot()

        val client = backend
        val agentId = bot.agentId
        if (client != null && isBackendConnected && agentId != null) {
            sendRemoteMessage(client, agentId, bot, composed)
        } else {
            streamLocalReply(bot, composed)
        }
    }

    private fun sendRemoteMessage(
        client: ShoalBackendClient,
        agentId: String,
        bot: Bot,
        prompt: String
    ) {
        val placeholderId = UUID.randomUUID().toString()
        removeOrphanedStreamingPlaceholders()
        messages.add(ChatMessage(id = placeholderId, role = MessageRole.ASSISTANT, text = "", isStreaming = true))
        streamingMessageId = placeholderId
        isResponding = true
        startBrowserPollingIfNeeded()
        backendError = null

        val botId = bot.id
        val prevRunId = bot.lastRunId
        val activeRun = activeRunId

        responseJob = scope.launch {
            try {
                val run = client.sendMessage(
                    agentId = agentId,
                    input = prompt,
                    activeRunId = activeRun,
                    continueFrom = if (activeRun == null) prevRunId else null
                )
                if (activeBotId != botId) return@launch
                activeRunId = run.id
                val bIdx = bots.indexOfFirst { it.id == botId }
                if (bIdx >= 0) bots[bIdx] = bots[bIdx].copy(lastRunId = run.id)
                streamOrPollRun(client, agentId, run.id, botId, placeholderId)
            } catch (e: Exception) {
                backendError = e.message
                val idx = messages.indexOfFirst { it.id == placeholderId }
                if (idx >= 0) {
                    messages[idx] = messages[idx].copy(text = "Failed to send: ${e.message}", isStreaming = false)
                }
                streamingMessageId = null
                isResponding = false
                stopBrowserPolling()
                syncActiveBot()
                refreshBrowserStatus()
            }
        }
    }

    private fun streamOrPollRun(
        client: ShoalBackendClient,
        agentId: String,
        runId: String,
        botId: String,
        placeholderId: String?
    ) {
        var currentBubbleId: String = if (placeholderId != null && messages.any { it.id == placeholderId }) {
            placeholderId
        } else {
            removeOrphanedStreamingPlaceholders()
            UUID.randomUUID().toString().also {
                messages.add(ChatMessage(id = it, role = MessageRole.ASSISTANT, text = "", isStreaming = true))
            }
        }
        streamingMessageId = currentBubbleId
        isResponding = true
        startBrowserPollingIfNeeded()

        responseJob = scope.launch {
            var finalizedCurrent = false
            try {
                client.streamRunEvents(agentId, runId).collect { event ->
                    if (activeBotId != botId) return@collect
                    when (event) {
                        is RunStreamEvent.Text -> {
                            if (event.thread != "main") return@collect
                            if (finalizedCurrent) {
                                currentBubbleId = UUID.randomUUID().toString()
                                messages.add(ChatMessage(id = currentBubbleId, role = MessageRole.ASSISTANT, text = "", isStreaming = true))
                                streamingMessageId = currentBubbleId
                                finalizedCurrent = false
                            }
                            val idx = messages.indexOfFirst { it.id == currentBubbleId }
                            if (idx >= 0) {
                                messages[idx] = messages[idx].copy(text = messages[idx].text + event.piece)
                            }
                        }
                        is RunStreamEvent.Step -> {
                            if (event.thread != "main") return@collect
                            if (event.kind == "assistant" && !event.text.isNullOrEmpty()) {
                                val idx = messages.indexOfFirst { it.id == currentBubbleId }
                                if (idx >= 0) {
                                    messages[idx] = messages[idx].copy(text = event.text, isStreaming = false)
                                } else {
                                    currentBubbleId = UUID.randomUUID().toString()
                                    messages.add(ChatMessage(id = currentBubbleId, role = MessageRole.ASSISTANT, text = event.text, isStreaming = false))
                                }
                                finalizedCurrent = true
                            }
                        }
                    }
                }
                if (activeBotId != botId) return@launch
                applyFinalRunState(client, agentId, runId, botId)
            } catch (_: Exception) {
                if (!isActive || activeBotId != botId) return@launch
                pollRunUntilDone(client, agentId, runId, botId)
            }
        }
    }

    private suspend fun applyFinalRunState(client: ShoalBackendClient, agentId: String, runId: String, botId: String) {
        val response = client.fetchRun(agentId, runId)
        if (activeBotId != botId) return
        val mapped = reconcileRemoteMessages(response.messages).toMutableList()
        val state = response.run?.state ?: "waiting"
        if (state == "queued" || state == "running") {
            pollRunUntilDone(client, agentId, runId, botId)
            return
        }
        val err = response.run?.error
        if (state == "failed" && !err.isNullOrBlank()) {
            mapped.add(ChatMessage(role = MessageRole.ASSISTANT, text = "Error: $err"))
        }
        messages.clear()
        messages.addAll(mapped)
        streamingMessageId = null
        isResponding = false
        stopBrowserPolling()
        activeRunId = if (state in setOf("waiting", "failed", "cancelled")) null else runId
        val idx = bots.indexOfFirst { it.id == botId }
        if (idx >= 0) bots[idx] = bots[idx].copy(lastRunId = runId)
        syncActiveBot()
        refreshBrowserStatus()
    }

    private suspend fun pollRunUntilDone(client: ShoalBackendClient, agentId: String, runId: String, botId: String) {
        var attempts = 0
        while (attempts < 120) {
            attempts++
            try {
                val response = client.fetchRun(agentId, runId)
                if (activeBotId != botId) return
                val mapped = reconcileRemoteMessages(response.messages).toMutableList()
                val state = response.run?.state ?: "waiting"
                if (state == "queued" || state == "running") {
                    val pId = streamingMessageId ?: UUID.randomUUID().toString()
                    streamingMessageId = pId
                    mapped.add(ChatMessage(id = pId, role = MessageRole.ASSISTANT, text = "", isStreaming = true))
                    messages.clear()
                    messages.addAll(mapped)
                    isResponding = true
                    delay(1200L)
                    continue
                }
                val err = response.run?.error
                if (state == "failed" && !err.isNullOrBlank()) {
                    mapped.add(ChatMessage(role = MessageRole.ASSISTANT, text = "Error: $err"))
                }
                messages.clear()
                messages.addAll(mapped)
                streamingMessageId = null
                isResponding = false
                stopBrowserPolling()
                activeRunId = if (state in setOf("waiting", "failed", "cancelled")) null else runId
                val idx = bots.indexOfFirst { it.id == botId }
                if (idx >= 0) bots[idx] = bots[idx].copy(lastRunId = runId)
                syncActiveBot()
                refreshBrowserStatus()
                return
            } catch (e: Exception) {
                backendError = e.message
                delay(1500L)
            }
        }
        streamingMessageId = null
        isResponding = false
        stopBrowserPolling()
        refreshBrowserStatus()
    }

    fun answerQuestion(message: ChatMessage, answer: String) {
        val client = backend ?: return
        val agentId = activeBot?.agentId ?: return
        val botId = activeBotId ?: return
        val q = message.question ?: return
        val idx = messages.indexOfFirst { it.id == message.id }
        if (idx >= 0) {
            messages[idx] = messages[idx].copy(question = q.copy(state = "answered", answer = answer))
        }
        scope.launch {
            runCatching {
                client.answerQuestion(agentId, q.runId, q.id, answer)
                activeRunId = q.runId
                isResponding = true
                streamOrPollRun(client, agentId, q.runId, botId, placeholderId = null)
            }.onFailure { backendError = it.message }
        }
    }

    fun decideApproval(message: ChatMessage, approve: Boolean) {
        val client = backend ?: return
        val agentId = activeBot?.agentId ?: return
        val botId = activeBotId ?: return
        val a = message.approval ?: return
        val idx = messages.indexOfFirst { it.id == message.id }
        if (idx >= 0) {
            messages[idx] = messages[idx].copy(approval = a.copy(state = if (approve) "approved" else "denied"))
        }
        scope.launch {
            runCatching {
                client.decideApproval(agentId, a.runId, a.id, approve)
                activeRunId = a.runId
                isResponding = true
                streamOrPollRun(client, agentId, a.runId, botId, placeholderId = null)
            }.onFailure { backendError = it.message }
        }
    }

    fun regenerateLastReply() {
        val bot = activeBot ?: return
        if (isResponding) return
        val lastUserIdx = messages.indexOfLast { it.role == MessageRole.USER && it.kind == MessageKind.Text }
        if (lastUserIdx < 0) return
        val prompt = messages[lastUserIdx].text
        val client = backend
        val agentId = bot.agentId
        if (client != null && isBackendConnected && agentId != null) {
            sendRemoteMessage(client, agentId, bot, prompt)
            return
        }
        while (messages.size > lastUserIdx + 1) messages.removeAt(messages.lastIndex)
        streamLocalReply(bot, prompt)
    }

    fun deleteMessage(message: ChatMessage) {
        messages.removeAll { it.id == message.id }
        syncActiveBot()
    }

    private fun streamLocalReply(bot: Bot, prompt: String) {
        val assistantId = UUID.randomUUID().toString()
        messages.add(ChatMessage(id = assistantId, role = MessageRole.ASSISTANT, text = "", isStreaming = true))
        streamingMessageId = assistantId
        isResponding = true
        val reply = GrokbotResponder.reply(prompt, bot)

        responseJob = scope.launch {
            delay(typingDelayMs)
            val chunks = reply.split(" ")
            var acc = ""
            for ((idx, chunk) in chunks.withIndex()) {
                acc = if (idx == 0) chunk else "$acc $chunk"
                updateStreamingMessage(assistantId, acc)
                delay(streamDelayMs)
            }
            finishStream(assistantId)
        }
    }

    fun stopResponding(cancelRemote: Boolean = true) {
        if (!isResponding && streamingMessageId == null) return
        responseJob?.cancel()
        responseJob = null

        val client = backend
        val agentId = activeBot?.agentId
        val runId = activeRunId
        if (cancelRemote && client != null && isBackendConnected && agentId != null && runId != null) {
            scope.launch { runCatching { client.cancelRun(agentId, runId) } }
            activeRunId = null
        }

        streamingMessageId?.let { id ->
            val idx = messages.indexOfFirst { it.id == id }
            if (idx >= 0) {
                if (messages[idx].text.isEmpty()) messages.removeAt(idx)
                else messages[idx] = messages[idx].copy(isStreaming = false)
            }
        }
        removeOrphanedStreamingPlaceholders()
        streamingMessageId = null
        isResponding = false
        stopBrowserPolling()
        syncActiveBot()
    }

    private fun updateStreamingMessage(id: String, text: String) {
        val idx = messages.indexOfFirst { it.id == id }
        if (idx >= 0) messages[idx] = messages[idx].copy(text = text)
    }

    private fun finishStream(assistantId: String) {
        val idx = messages.indexOfFirst { it.id == assistantId }
        if (idx >= 0) messages[idx] = messages[idx].copy(isStreaming = false)
        if (streamingMessageId != assistantId) {
            syncActiveBot()
            return
        }
        streamingMessageId = null
        isResponding = false
        responseJob = null
        syncActiveBot()
    }

    private fun syncActiveBot() {
        val id = activeBotId ?: return
        val idx = bots.indexOfFirst { it.id == id }
        if (idx < 0) return
        val lastAssistant = messages.lastOrNull { it.role == MessageRole.ASSISTANT && it.text.isNotEmpty() }?.text
        val lastUser = messages.lastOrNull { it.role == MessageRole.USER }?.text
        val existing = bots.removeAt(idx)
        bots.add(
            0,
            existing.copy(
                messages = messages.toList(),
                updatedAtMillis = System.currentTimeMillis(),
                preview = lastAssistant ?: lastUser ?: existing.preview
            )
        )
    }

    private fun reconcileRemoteMessages(remoteMessages: List<RemoteMessage>): List<ChatMessage> {
        val byRemoteId = HashMap<String, String>()
        val optimisticByRole = HashMap<MessageRole, ArrayDeque<String>>()
        for (msg in messages) {
            if (msg.remoteId != null) byRemoteId[msg.remoteId] = msg.id
            else optimisticByRole.getOrPut(msg.role) { ArrayDeque() }.addLast(msg.id)
        }
        return remoteMessages.mapNotNull { rm ->
            val trimmed = rm.text.trim()
            if (rm.type == "status" && trimmed.isEmpty()) return@mapNotNull null
            val role = if (rm.from == "person") MessageRole.USER else MessageRole.ASSISTANT
            val resolvedId = byRemoteId.remove(rm.id)
                ?: optimisticByRole[role]?.takeIf { it.isNotEmpty() }?.removeFirst()
                ?: UUID.randomUUID().toString()
            ChatMessage(
                id = resolvedId,
                remoteId = rm.id,
                role = role,
                text = if (trimmed.isEmpty() && rm.type == "approval") "Approval requested" else rm.text,
                kind = MessageKind.Text,
                isStreaming = false,
                question = rm.question?.let {
                    PendingQuestion(it.id, rm.run, it.choices ?: emptyList(), it.state, it.answer)
                },
                approval = rm.approval?.let {
                    PendingApproval(it.id, rm.run, it.tool, it.action, it.state)
                },
                files = MessageFileExtractor.extract(rm.text, rm.files),
                createdAtMillis = parseIsoMillis(rm.at)
            )
        }
    }
}
