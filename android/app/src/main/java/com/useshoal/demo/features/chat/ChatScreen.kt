package com.useshoal.demo.features.chat

import android.Manifest
import android.content.pm.PackageManager
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.scaleIn
import androidx.compose.animation.scaleOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowForward
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.ArrowUpward
import androidx.compose.material.icons.rounded.Call
import androidx.compose.material.icons.rounded.CallEnd
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Computer
import androidx.compose.material.icons.rounded.Description
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.Image
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.Language
import androidx.compose.material.icons.rounded.Menu
import androidx.compose.material.icons.rounded.Mic
import androidx.compose.material.icons.rounded.MicOff
import androidx.compose.material.icons.rounded.MoreVert
import androidx.compose.material.icons.rounded.Person
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.Settings
import androidx.compose.material.icons.rounded.Star
import androidx.compose.material.icons.rounded.Stop
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledIconButton
import androidx.compose.material3.FilledTonalIconButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.InputChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedCard
import androidx.compose.material3.Scaffold
import androidx.compose.material3.SmallFloatingActionButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import com.useshoal.demo.core.config.AppConfig
import com.useshoal.demo.core.network.BrowserControlMode
import com.useshoal.demo.core.theme.ShoalGreen
import com.useshoal.demo.core.theme.ShoalHangupRed
import com.useshoal.demo.core.theme.ShoalSans
import kotlinx.coroutines.launch
import java.io.File

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ChatScreen(
    config: AppConfig,
    controller: ChatController,
    onOpenDrawer: () -> Unit,
    onOpenBotProfile: () -> Unit,
    onOpenCreateBot: () -> Unit,
    onOpenEditBot: (Bot) -> Unit,
    onOpenComputer: () -> Unit,
    onOpenFindInChat: (Bot) -> Unit,
    onOpenBrowser: (BrowserControlMode) -> Unit
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val listState = rememberLazyListState()
    var showTopMenu by remember { mutableStateOf(false) }
    var showAttachMenu by remember { mutableStateOf(false) }
    var previewFileRef by remember { mutableStateOf<MessageFileRef?>(null) }
    var previewLocalFile by remember { mutableStateOf<File?>(null) }
    var previewLoading by remember { mutableStateOf(false) }
    var previewError by remember { mutableStateOf<String?>(null) }
    var pendingAudioAction by remember { mutableStateOf<(() -> Unit)?>(null) }

    val micPermissionLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.RequestPermission()
    ) { granted ->
        if (granted) {
            pendingAudioAction?.invoke()
        } else {
            controller.voiceError = "Microphone permission is required for voice."
        }
        pendingAudioAction = null
    }

    fun runWithMicPermission(action: () -> Unit) {
        val granted = ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED
        if (granted) action()
        else {
            pendingAudioAction = action
            micPermissionLauncher.launch(Manifest.permission.RECORD_AUDIO)
        }
    }

    val showScrollToBottom by remember {
        derivedStateOf {
            val total = listState.layoutInfo.totalItemsCount
            val lastVisible = listState.layoutInfo.visibleItemsInfo.lastOrNull()?.index ?: 0
            total > 0 && lastVisible < total - 2
        }
    }

    // Always scroll to bottom on initial conversation load, bot switch, or user send
    LaunchedEffect(controller.scrollToBottomEpoch) {
        if (controller.messages.isNotEmpty()) {
            if (controller.scrollToBottomAnimated) {
                listState.animateScrollToItem(controller.messages.lastIndex)
            } else {
                listState.scrollToItem(controller.messages.lastIndex, scrollOffset = 100_000)
            }
        }
    }

    // Keep anchored to bottom while streaming only when already near bottom
    val lastMessageTextLength = controller.messages.lastOrNull()?.text?.length
    LaunchedEffect(controller.messages.size, lastMessageTextLength) {
        if (controller.messages.isNotEmpty() && !showScrollToBottom) {
            listState.scrollToItem(controller.messages.lastIndex, scrollOffset = 100_000)
        }
    }

    LaunchedEffect(controller.highlightedMessageId) {
        val id = controller.highlightedMessageId ?: return@LaunchedEffect
        val idx = controller.messages.indexOfFirst { it.id == id }
        if (idx >= 0) listState.animateScrollToItem(idx)
    }

    val activeBotName = controller.activeBot?.name ?: "Shoal Bot"
    val activeBotMascot = controller.activeBot?.mascot ?: BotMascotStyle.BLUE_BEAN
    val statusSubtitle = when {
        controller.voiceCallPhase != VoiceCallPhase.IDLE -> "Voice call active"
        controller.isResponding -> "Working…"
        controller.isBrowserRunning -> "Browser active · ${controller.displayedBrowserTabCount} tabs"
        controller.isBackendConnected -> "Connected"
        else -> "Offline"
    }

    Scaffold(
        containerColor = MaterialTheme.colorScheme.background,
        contentWindowInsets = WindowInsets(0, 0, 0, 0),
        topBar = {
            Column {
                TopAppBar(
                    colors = TopAppBarDefaults.topAppBarColors(
                        containerColor = MaterialTheme.colorScheme.surface,
                        titleContentColor = MaterialTheme.colorScheme.onSurface,
                        navigationIconContentColor = MaterialTheme.colorScheme.onSurface,
                        actionIconContentColor = MaterialTheme.colorScheme.onSurfaceVariant
                    ),
                    navigationIcon = {
                        IconButton(onClick = onOpenDrawer) {
                            Icon(
                                Icons.Rounded.Menu,
                                contentDescription = "Open navigation drawer"
                            )
                        }
                    },
                    title = {
                        Row(
                            modifier = Modifier
                                .clip(RoundedCornerShape(12.dp))
                                .clickable { onOpenBotProfile() }
                                .padding(horizontal = 4.dp, vertical = 4.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            BotMascotView(mascot = activeBotMascot, size = 32.dp)
                            Spacer(Modifier.width(12.dp))
                            Column {
                                Row(
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(4.dp)
                                ) {
                                    Text(
                                        text = activeBotName,
                                        style = MaterialTheme.typography.titleMedium,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                    if (controller.activeBot?.isStarred == true) {
                                        Icon(
                                            Icons.Rounded.Star,
                                            contentDescription = "Starred",
                                            tint = MaterialTheme.colorScheme.onSurfaceVariant,
                                            modifier = Modifier.size(13.dp)
                                        )
                                    }
                                }
                                Text(
                                    text = statusSubtitle,
                                    style = MaterialTheme.typography.bodySmall,
                                    color = if (controller.isBrowserRunning && controller.voiceCallPhase == VoiceCallPhase.IDLE) {
                                        ShoalGreen
                                    } else {
                                        MaterialTheme.colorScheme.onSurfaceVariant
                                    },
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis
                                )
                            }
                        }
                    },
                    actions = {
                        if (controller.isBrowserRunning && controller.voiceCallPhase == VoiceCallPhase.IDLE) {
                            FilledTonalIconButton(
                                onClick = {
                                    onOpenBrowser(
                                        if (controller.browserStatus?.controller == "person") BrowserControlMode.CONTROL
                                        else BrowserControlMode.VIEW
                                    )
                                },
                                colors = IconButtonDefaults.filledTonalIconButtonColors(
                                    containerColor = ShoalGreen.copy(alpha = 0.16f),
                                    contentColor = ShoalGreen
                                )
                            ) {
                                Icon(
                                    Icons.Rounded.Language,
                                    contentDescription = "Live browser",
                                    modifier = Modifier.size(20.dp)
                                )
                            }
                        }

                        if (controller.voiceCallPhase == VoiceCallPhase.IDLE) {
                            IconButton(
                                onClick = { runWithMicPermission { controller.startVoiceCall() } }
                            ) {
                                Icon(
                                    Icons.Rounded.Call,
                                    contentDescription = "Start voice call"
                                )
                            }
                        }

                        Box {
                            IconButton(onClick = { showTopMenu = true }) {
                                Icon(
                                    Icons.Rounded.MoreVert,
                                    contentDescription = "More options"
                                )
                            }
                            DropdownMenu(
                                expanded = showTopMenu,
                                onDismissRequest = { showTopMenu = false },
                                containerColor = MaterialTheme.colorScheme.surfaceContainerHigh
                            ) {
                                DropdownMenuItem(
                                    leadingIcon = { Icon(Icons.Rounded.Person, contentDescription = null, modifier = Modifier.size(18.dp)) },
                                    text = { Text("View Profile") },
                                    onClick = { showTopMenu = false; onOpenBotProfile() }
                                )
                                if (controller.isBrowserRunning) {
                                    DropdownMenuItem(
                                        leadingIcon = { Icon(Icons.Rounded.Language, contentDescription = null, tint = ShoalGreen, modifier = Modifier.size(18.dp)) },
                                        text = { Text("Live Browser", color = ShoalGreen) },
                                        onClick = { showTopMenu = false; onOpenBrowser(BrowserControlMode.VIEW) }
                                    )
                                }
                                DropdownMenuItem(
                                    leadingIcon = { Icon(Icons.Rounded.Computer, contentDescription = null, modifier = Modifier.size(18.dp)) },
                                    text = { Text("Computer") },
                                    onClick = { showTopMenu = false; onOpenComputer() }
                                )
                                controller.activeBot?.let { bot ->
                                    DropdownMenuItem(
                                        leadingIcon = { Icon(Icons.Rounded.Edit, contentDescription = null, modifier = Modifier.size(18.dp)) },
                                        text = { Text("Edit / Rename") },
                                        onClick = { showTopMenu = false; onOpenEditBot(bot) }
                                    )
                                    DropdownMenuItem(
                                        leadingIcon = { Icon(Icons.Rounded.Search, contentDescription = null, modifier = Modifier.size(18.dp)) },
                                        text = { Text("Find in Chat") },
                                        onClick = { showTopMenu = false; onOpenFindInChat(bot) }
                                    )
                                }
                            }
                        }
                    }
                )

                HorizontalDivider(
                    thickness = 0.5.dp,
                    color = MaterialTheme.colorScheme.outlineVariant
                )

                // Docked Voice Companion Banner (never floats over messages)
                AnimatedVisibility(
                    visible = controller.voiceCallPhase != VoiceCallPhase.IDLE,
                    enter = expandVertically() + fadeIn(),
                    exit = shrinkVertically() + fadeOut()
                ) {
                    Column {
                        VoiceCallDockedBanner(
                            phase = controller.voiceCallPhase,
                            isMuted = controller.voiceCallMuted,
                            micLevel = controller.voiceMicLevel,
                            isSpeaking = controller.isVoiceSpeaking,
                            liveTranscript = controller.voiceLiveTranscript,
                            errorText = controller.displayedVoiceError,
                            onSettings = onOpenComputer,
                            onInterrupt = { controller.interruptVoiceSpeech() },
                            onToggleMute = { controller.toggleVoiceCallMute() },
                            onEnd = { controller.endVoiceCall(appendHistory = true) }
                        )
                        HorizontalDivider(
                            thickness = 0.5.dp,
                            color = MaterialTheme.colorScheme.outlineVariant
                        )
                    }
                }
            }
        }
    ) { innerPadding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding)
                .navigationBarsPadding()
                .imePadding()
        ) {
            Box(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxWidth()
            ) {
                if (controller.isBootstrappingNewBot && controller.messages.isEmpty()) {
                    Box(
                        modifier = Modifier
                            .fillMaxSize()
                            .padding(24.dp),
                        contentAlignment = Alignment.TopStart
                    ) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(12.dp)
                        ) {
                            BotMascotView(mascot = activeBotMascot, size = 30.dp)
                            Text(
                                "$activeBotName is working…",
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                style = MaterialTheme.typography.bodyLarge
                            )
                        }
                    }
                } else if (controller.messages.isEmpty()) {
                    LazyColumn(
                        modifier = Modifier.fillMaxSize(),
                        contentPadding = PaddingValues(horizontal = 16.dp, vertical = 24.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        item {
                            Column(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(vertical = 20.dp),
                                horizontalAlignment = Alignment.CenterHorizontally,
                                verticalArrangement = Arrangement.spacedBy(12.dp)
                            ) {
                                BotMascotView(mascot = activeBotMascot, size = 56.dp)
                                Text(
                                    "Hey Karthik!",
                                    style = MaterialTheme.typography.headlineMedium,
                                    color = MaterialTheme.colorScheme.onSurface
                                )
                                Text(
                                    "What would you like to use me for first?",
                                    style = MaterialTheme.typography.bodyMedium,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant
                                )
                            }
                        }
                        items(DummyChatData.starterPrompts, key = { it.id }) { starter ->
                            OutlinedCard(
                                onClick = { controller.sendPrompt(starter.prompt) },
                                shape = RoundedCornerShape(16.dp),
                                border = BorderStroke(0.5.dp, MaterialTheme.colorScheme.outlineVariant),
                                modifier = Modifier.fillMaxWidth()
                            ) {
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(horizontal = 16.dp, vertical = 14.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.SpaceBetween
                                ) {
                                    Text(
                                        starter.prompt,
                                        style = MaterialTheme.typography.bodyMedium,
                                        color = MaterialTheme.colorScheme.onSurface,
                                        modifier = Modifier.weight(1f).padding(end = 12.dp)
                                    )
                                    Icon(
                                        Icons.AutoMirrored.Rounded.ArrowForward,
                                        contentDescription = null,
                                        tint = MaterialTheme.colorScheme.onSurfaceVariant,
                                        modifier = Modifier.size(18.dp)
                                    )
                                }
                            }
                        }
                    }
                } else {
                    val latestAssistantId = controller.messages.lastOrNull { it.role == MessageRole.ASSISTANT }?.id
                    LazyColumn(
                        state = listState,
                        modifier = Modifier.fillMaxSize(),
                        contentPadding = PaddingValues(horizontal = 16.dp, vertical = 12.dp),
                        verticalArrangement = Arrangement.spacedBy(0.dp)
                    ) {
                        itemsIndexed(controller.messages, key = { _, msg -> msg.id }) { index, message ->
                            val prev = controller.messages.getOrNull(index - 1)
                            val next = controller.messages.getOrNull(index + 1)
                            val showTime = index == 0 || (prev != null && (message.createdAtMillis - prev.createdAtMillis) > 300_000L)
                            val groupedPrev = !showTime && prev != null && prev.role == message.role && prev.kind is MessageKind.Text && message.kind is MessageKind.Text
                            val groupedNext = next != null && next.role == message.role && next.kind is MessageKind.Text && message.kind is MessageKind.Text
                            val showTakeControl = controller.isBackendConnected &&
                                controller.isBrowserRunning &&
                                BrowserControlPromptDetector.needsHumanBrowserControl(
                                    message = message,
                                    isLatestAssistant = message.id == latestAssistantId,
                                    isBrowserRunning = controller.isBrowserRunning
                                )

                            Column(modifier = Modifier.padding(top = if (index == 0) 0.dp else if (groupedPrev) 4.dp else 14.dp)) {
                                if (showTime && message.kind is MessageKind.Text) {
                                    Box(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .padding(vertical = 8.dp),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        Text(
                                            DummyChatData.messageTimeLabel(message.createdAtMillis),
                                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                                            style = MaterialTheme.typography.labelMedium
                                        )
                                    }
                                }
                                MessageRowView(
                                    message = message,
                                    isHighlighted = controller.highlightedMessageId == message.id,
                                    groupedWithPrevious = groupedPrev,
                                    groupedWithNext = groupedNext,
                                    showBrowserTakeControl = showTakeControl,
                                    botName = activeBotName,
                                    botMascot = activeBotMascot,
                                    onVoiceCallTap = { runWithMicPermission { controller.startVoiceCall() } },
                                    onRegenerate = { controller.regenerateLastReply() },
                                    onDelete = { controller.deleteMessage(message) },
                                    onAnswerQuestion = { controller.answerQuestion(message, it) },
                                    onDecideApproval = { controller.decideApproval(message, it) },
                                    onOpenFile = { fileRef ->
                                        previewFileRef = fileRef
                                        previewLocalFile = null
                                        previewError = null
                                        previewLoading = true
                                        scope.launch {
                                            runCatching { controller.downloadPreviewFile(fileRef) }
                                                .onSuccess { previewLocalFile = it }
                                                .onFailure { previewError = it.message ?: "Unable to download file." }
                                            previewLoading = false
                                        }
                                    },
                                    onTakeControlBrowser = { onOpenBrowser(BrowserControlMode.CONTROL) }
                                )
                            }
                        }
                    }
                }

                // Material 3 scroll-to-bottom FAB
                androidx.compose.animation.AnimatedVisibility(
                    visible = showScrollToBottom && controller.messages.isNotEmpty(),
                    enter = fadeIn() + scaleIn(),
                    exit = fadeOut() + scaleOut(),
                    modifier = Modifier
                        .align(Alignment.BottomEnd)
                        .padding(end = 16.dp, bottom = 12.dp)
                ) {
                    SmallFloatingActionButton(
                        onClick = {
                            scope.launch {
                                if (controller.messages.isNotEmpty()) {
                                    listState.animateScrollToItem(controller.messages.lastIndex)
                                }
                            }
                        },
                        shape = CircleShape,
                        containerColor = MaterialTheme.colorScheme.surfaceContainerHigh,
                        contentColor = MaterialTheme.colorScheme.onSurface
                    ) {
                        Icon(
                            Icons.Rounded.KeyboardArrowDown,
                            contentDescription = "Scroll to bottom"
                        )
                    }
                }
            }

            // Docked Material 3 Bottom Composer
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .background(MaterialTheme.colorScheme.background)
                    .padding(top = 6.dp, bottom = 10.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                if (controller.pendingAttachments.isNotEmpty()) {
                    LazyRow(
                        contentPadding = PaddingValues(horizontal = 16.dp),
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        items(controller.pendingAttachments, key = { it.id }) { att ->
                            InputChip(
                                selected = false,
                                onClick = {},
                                label = { Text(att.name) },
                                trailingIcon = {
                                    Icon(
                                        Icons.Rounded.Close,
                                        contentDescription = "Remove",
                                        modifier = Modifier
                                            .size(16.dp)
                                            .clickable { controller.removeAttachment(att) }
                                    )
                                }
                            )
                        }
                    }
                }

                Surface(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 12.dp),
                    shape = RoundedCornerShape(28.dp),
                    color = MaterialTheme.colorScheme.surfaceContainer,
                    tonalElevation = 2.dp
                ) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(start = 6.dp, end = 6.dp, top = 6.dp, bottom = 6.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Box {
                            IconButton(
                                onClick = { showAttachMenu = true },
                                modifier = Modifier.size(40.dp)
                            ) {
                                Icon(
                                    Icons.Rounded.Add,
                                    contentDescription = "Attach",
                                    tint = MaterialTheme.colorScheme.onSurfaceVariant
                                )
                            }
                            DropdownMenu(
                                expanded = showAttachMenu,
                                onDismissRequest = { showAttachMenu = false },
                                containerColor = MaterialTheme.colorScheme.surfaceContainerHigh
                            ) {
                                DropdownMenuItem(
                                    leadingIcon = { Icon(Icons.Rounded.Image, contentDescription = null, modifier = Modifier.size(18.dp)) },
                                    text = { Text("Photo") },
                                    onClick = { showAttachMenu = false; controller.addAttachment(Attachment(name = "photo.jpg", kind = "image")) }
                                )
                                DropdownMenuItem(
                                    leadingIcon = { Icon(Icons.Rounded.Description, contentDescription = null, modifier = Modifier.size(18.dp)) },
                                    text = { Text("Document") },
                                    onClick = { showAttachMenu = false; controller.addAttachment(Attachment(name = "document.pdf", kind = "file")) }
                                )
                            }
                        }

                        Box(
                            modifier = Modifier
                                .weight(1f)
                                .padding(horizontal = 4.dp)
                        ) {
                            BasicTextField(
                                value = controller.inputText,
                                onValueChange = { controller.inputText = it },
                                enabled = controller.voiceCallPhase == VoiceCallPhase.IDLE,
                                maxLines = 5,
                                cursorBrush = SolidColor(MaterialTheme.colorScheme.primary),
                                textStyle = TextStyle(
                                    color = MaterialTheme.colorScheme.onSurface,
                                    fontSize = 16.sp,
                                    fontFamily = ShoalSans
                                ),
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(vertical = 8.dp),
                                decorationBox = { inner ->
                                    if (controller.inputText.isEmpty()) {
                                        Text(
                                            text = if (controller.isDictating) "Listening…" else "Message $activeBotName",
                                            color = if (controller.isDictating) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant,
                                            fontSize = 16.sp,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis
                                        )
                                    }
                                    inner()
                                }
                            )
                        }

                        if (controller.voiceCallPhase == VoiceCallPhase.IDLE) {
                            if (controller.isDictating) {
                                FilledIconButton(
                                    onClick = { runWithMicPermission { controller.toggleDictation() } },
                                    colors = IconButtonDefaults.filledIconButtonColors(
                                        containerColor = MaterialTheme.colorScheme.error,
                                        contentColor = MaterialTheme.colorScheme.onError
                                    ),
                                    modifier = Modifier.size(40.dp)
                                ) {
                                    Icon(Icons.Rounded.Mic, contentDescription = "Stop dictation", modifier = Modifier.size(20.dp))
                                }
                            } else {
                                IconButton(
                                    onClick = { runWithMicPermission { controller.toggleDictation() } },
                                    modifier = Modifier.size(40.dp)
                                ) {
                                    Icon(
                                        Icons.Rounded.Mic,
                                        contentDescription = "Dictate",
                                        tint = MaterialTheme.colorScheme.onSurfaceVariant,
                                        modifier = Modifier.size(20.dp)
                                    )
                                }
                            }
                            Spacer(Modifier.width(4.dp))
                        }

                        val containerColor = when {
                            controller.isResponding -> MaterialTheme.colorScheme.errorContainer
                            controller.canSend -> MaterialTheme.colorScheme.primary
                            else -> MaterialTheme.colorScheme.secondaryContainer
                        }
                        val contentColor = when {
                            controller.isResponding -> MaterialTheme.colorScheme.onErrorContainer
                            controller.canSend -> MaterialTheme.colorScheme.onPrimary
                            else -> MaterialTheme.colorScheme.onSecondaryContainer
                        }

                        FilledIconButton(
                            onClick = {
                                when {
                                    controller.isResponding -> controller.stopResponding()
                                    controller.canSend -> controller.sendMessage()
                                    else -> runWithMicPermission { controller.startVoiceCall() }
                                }
                            },
                            colors = IconButtonDefaults.filledIconButtonColors(
                                containerColor = containerColor,
                                contentColor = contentColor
                            ),
                            modifier = Modifier.size(40.dp)
                        ) {
                            when {
                                controller.isResponding -> Icon(Icons.Rounded.Stop, contentDescription = "Stop", modifier = Modifier.size(18.dp))
                                controller.canSend -> Icon(Icons.Rounded.ArrowUpward, contentDescription = "Send", modifier = Modifier.size(20.dp))
                                else -> VoiceEqualizerGlyph(color = contentColor)
                            }
                        }
                    }
                }
            }
        }
    }

    previewFileRef?.let { fileRef ->
        FilePreviewDialog(
            fileRef = fileRef,
            localFile = previewLocalFile,
            isLoading = previewLoading,
            errorText = previewError,
            onDismiss = { previewFileRef = null }
        )
    }
}

@Composable
private fun VoiceCallDockedBanner(
    phase: VoiceCallPhase,
    isMuted: Boolean,
    micLevel: Double,
    isSpeaking: Boolean,
    liveTranscript: String,
    errorText: String?,
    onSettings: () -> Unit,
    onInterrupt: () -> Unit,
    onToggleMute: () -> Unit,
    onEnd: () -> Unit
) {
    Surface(
        color = MaterialTheme.colorScheme.surfaceContainerHigh,
        modifier = Modifier.fillMaxWidth()
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Column(
                modifier = Modifier.weight(1f),
                verticalArrangement = Arrangement.spacedBy(3.dp)
            ) {
                when {
                    !errorText.isNullOrBlank() -> Text(
                        errorText,
                        color = ShoalHangupRed,
                        style = MaterialTheme.typography.bodySmall,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                    phase == VoiceCallPhase.CONNECTING -> Text(
                        "Connecting voice…",
                        color = MaterialTheme.colorScheme.onSurface,
                        style = MaterialTheme.typography.labelLarge
                    )
                    phase == VoiceCallPhase.START_TALKING -> Text(
                        "Start talking",
                        color = ShoalGreen,
                        style = MaterialTheme.typography.labelLarge
                    )
                    isSpeaking -> Row(
                        modifier = Modifier.clickable(onClick = onInterrupt),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        LiveWaveform(isMuted = false, level = 0.85, isSpeaking = true)
                        Text(
                            "Speaking…",
                            color = ShoalGreen,
                            style = MaterialTheme.typography.bodySmall
                        )
                    }
                    liveTranscript.isNotBlank() -> Text(
                        liveTranscript,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        style = MaterialTheme.typography.bodySmall,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                    else -> Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        LiveWaveform(isMuted = isMuted, level = micLevel, isSpeaking = false)
                        Text(
                            if (isMuted) "Muted" else "Listening",
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            style = MaterialTheme.typography.bodySmall
                        )
                    }
                }
            }

            Spacer(Modifier.width(8.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                FilledTonalIconButton(
                    onClick = onSettings,
                    modifier = Modifier.size(38.dp)
                ) {
                    Icon(Icons.Rounded.Settings, contentDescription = "Settings", modifier = Modifier.size(18.dp))
                }
                FilledTonalIconButton(
                    onClick = onToggleMute,
                    colors = if (isMuted) {
                        IconButtonDefaults.filledTonalIconButtonColors(
                            containerColor = MaterialTheme.colorScheme.onSurface,
                            contentColor = MaterialTheme.colorScheme.surface
                        )
                    } else {
                        IconButtonDefaults.filledTonalIconButtonColors()
                    },
                    modifier = Modifier.size(38.dp)
                ) {
                    Icon(
                        if (isMuted) Icons.Rounded.MicOff else Icons.Rounded.Mic,
                        contentDescription = if (isMuted) "Unmute" else "Mute",
                        modifier = Modifier.size(18.dp)
                    )
                }
                FilledIconButton(
                    onClick = onEnd,
                    colors = IconButtonDefaults.filledIconButtonColors(
                        containerColor = MaterialTheme.colorScheme.error,
                        contentColor = MaterialTheme.colorScheme.onError
                    ),
                    modifier = Modifier.size(38.dp)
                ) {
                    Icon(Icons.Rounded.CallEnd, contentDescription = "End call", modifier = Modifier.size(18.dp))
                }
            }
        }
    }
}

@Composable
private fun LiveWaveform(isMuted: Boolean, level: Double, isSpeaking: Boolean) {
    val peaks = listOf(4f, 7f, 11f, 6f, 13f, 8f, 5f, 10f, 14f, 7f, 4f, 9f)
    val transition = rememberInfiniteTransition(label = "wave")
    val phase by transition.animateFloat(
        initialValue = 0f,
        targetValue = 1f,
        animationSpec = infiniteRepeatable(tween(420, easing = LinearEasing), RepeatMode.Reverse),
        label = "wave-phase"
    )
    val energy = (if (level > 0.02) level else 0.35).coerceIn(0.25, 1.0).toFloat()
    val color = when {
        isMuted -> MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.45f)
        isSpeaking -> ShoalGreen
        else -> MaterialTheme.colorScheme.primary
    }
    Row(
        horizontalArrangement = Arrangement.spacedBy(2.5.dp),
        verticalAlignment = Alignment.CenterVertically,
        modifier = Modifier.height(16.dp)
    ) {
        peaks.forEachIndexed { idx, p ->
            val factor = if (idx % 2 == 0) 0.4f + 0.6f * phase else 1.0f - 0.6f * phase
            val h = if (isMuted) 3f else (p * energy * factor).coerceAtLeast(3f)
            Box(
                modifier = Modifier
                    .width(2.5.dp)
                    .height(h.dp)
                    .clip(RoundedCornerShape(999.dp))
                    .background(color)
            )
        }
    }
}
