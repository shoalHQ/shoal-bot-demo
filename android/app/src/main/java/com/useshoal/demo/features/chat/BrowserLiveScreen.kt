package com.useshoal.demo.features.chat

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.automirrored.rounded.ArrowForward
import androidx.compose.material.icons.automirrored.rounded.Send
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Keyboard
import androidx.compose.material.icons.rounded.Lock
import androidx.compose.material.icons.rounded.MoreVert
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.StopCircle
import androidx.compose.material.icons.rounded.TouchApp
import androidx.compose.material.icons.rounded.Visibility
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledIconButton
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ListItem
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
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
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.useshoal.demo.core.network.BrowserControlMode
import com.useshoal.demo.core.network.BrowserViewport
import com.useshoal.demo.core.theme.ShoalGreen
import com.useshoal.demo.core.theme.ShoalHangupRed
import com.useshoal.demo.core.theme.ShoalSans
import kotlinx.coroutines.launch

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun BrowserLiveDialog(
    controller: ChatController,
    botName: String,
    initialMode: BrowserControlMode,
    onDismiss: () -> Unit
) {
    val scope = rememberCoroutineScope()
    val stream = remember {
        NativeBrowserStreamClient(scope = scope) { tabs ->
            controller.applyPushedBrowserTabs(tabs)
        }
    }
    var mode by remember { mutableStateOf(initialMode) }
    var isLoading by remember { mutableStateOf(true) }
    var loadError by remember { mutableStateOf<String?>(null) }
    var showMenu by remember { mutableStateOf(false) }
    var showTabSheet by remember { mutableStateOf(false) }
    var showKeyboardBar by remember { mutableStateOf(false) }
    var showUrlBar by remember { mutableStateOf(false) }
    var typingDraft by remember { mutableStateOf("") }
    var urlDraft by remember { mutableStateOf("") }
    var viewportSize by remember { mutableStateOf(IntSize.Zero) }

    val displayedTabs = if (stream.liveTabs.isNotEmpty()) stream.liveTabs else controller.browserTabs
    val activeTab = displayedTabs.firstOrNull { it.isActive } ?: displayedTabs.firstOrNull()

    suspend fun reconnect(targetMode: BrowserControlMode) {
        isLoading = true
        loadError = null
        try {
            val vp = BrowserViewport(width = 390, height = 740, mobile = true, touch = true, scale = 2.0)
            val lv = controller.requestBrowserLiveView(mode = targetMode, viewport = vp)
            stream.connect(lv)
        } catch (e: Exception) {
            loadError = e.message ?: "Unable to connect to browser."
        } finally {
            isLoading = false
        }
    }

    LaunchedEffect(mode) {
        reconnect(mode)
    }

    DisposableEffect(Unit) {
        onDispose {
            stream.disconnect(sendRelease = true)
            scope.launch { controller.releaseBrowserControl() }
        }
    }

    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)
    ) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .background(MaterialTheme.colorScheme.background)
        ) {
            // Android Chrome Custom Tab-style Top Bar
            Surface(
                color = MaterialTheme.colorScheme.surfaceContainer,
                modifier = Modifier.fillMaxWidth()
            ) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .statusBarsPadding()
                        .padding(horizontal = 4.dp, vertical = 6.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    IconButton(onClick = onDismiss) {
                        Icon(
                            Icons.Rounded.Close,
                            contentDescription = "Close browser",
                            tint = MaterialTheme.colorScheme.onSurface
                        )
                    }

                    // Chrome-style rounded URL pill (expands to inline URL input)
                    Surface(
                        shape = RoundedCornerShape(24.dp),
                        color = MaterialTheme.colorScheme.surfaceContainerHigh,
                        modifier = Modifier
                            .weight(1f)
                            .height(40.dp)
                            .clickable(enabled = !showUrlBar) {
                                urlDraft = activeTab?.url ?: ""
                                showUrlBar = true
                            }
                    ) {
                        if (showUrlBar) {
                            Row(
                                modifier = Modifier
                                    .fillMaxSize()
                                    .padding(start = 14.dp, end = 4.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                BasicTextField(
                                    value = urlDraft,
                                    onValueChange = { urlDraft = it },
                                    singleLine = true,
                                    cursorBrush = SolidColor(MaterialTheme.colorScheme.primary),
                                    textStyle = TextStyle(
                                        color = MaterialTheme.colorScheme.onSurface,
                                        fontSize = 14.5.sp,
                                        fontFamily = ShoalSans
                                    ),
                                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Go),
                                    keyboardActions = KeyboardActions(onGo = {
                                        val target = urlDraft.trim()
                                        if (target.isNotEmpty()) {
                                            val normalized = if (target.startsWith("http://") || target.startsWith("https://")) target else "https://$target"
                                            stream.sendNavigate(normalized)
                                        }
                                        showUrlBar = false
                                    }),
                                    modifier = Modifier.weight(1f),
                                    decorationBox = { inner ->
                                        if (urlDraft.isEmpty()) {
                                            Text(
                                                "Enter URL…",
                                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                                fontSize = 14.5.sp
                                            )
                                        }
                                        inner()
                                    }
                                )
                                IconButton(
                                    onClick = { showUrlBar = false },
                                    modifier = Modifier.size(32.dp)
                                ) {
                                    Icon(
                                        Icons.Rounded.Close,
                                        contentDescription = "Cancel",
                                        tint = MaterialTheme.colorScheme.onSurfaceVariant,
                                        modifier = Modifier.size(16.dp)
                                    )
                                }
                            }
                        } else {
                            Row(
                                modifier = Modifier
                                    .fillMaxSize()
                                    .padding(start = 12.dp, end = 4.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Icon(
                                    Icons.Rounded.Lock,
                                    contentDescription = null,
                                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                                    modifier = Modifier.size(14.dp)
                                )
                                Spacer(Modifier.width(8.dp))
                                Text(
                                    text = activeTab?.displayHost ?: "Live Browser",
                                    color = MaterialTheme.colorScheme.onSurface,
                                    style = MaterialTheme.typography.bodyMedium.copy(fontWeight = FontWeight.Medium),
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                    modifier = Modifier.weight(1f)
                                )
                                IconButton(
                                    onClick = { stream.sendReload() },
                                    modifier = Modifier.size(32.dp)
                                ) {
                                    Icon(
                                        Icons.Rounded.Refresh,
                                        contentDescription = "Reload",
                                        tint = MaterialTheme.colorScheme.onSurfaceVariant,
                                        modifier = Modifier.size(18.dp)
                                    )
                                }
                            }
                        }
                    }

                    // Android Chrome square tab counter button
                    IconButton(onClick = { showTabSheet = true }) {
                        Box(
                            modifier = Modifier
                                .size(22.dp)
                                .border(
                                    width = 1.5.dp,
                                    color = MaterialTheme.colorScheme.onSurface,
                                    shape = RoundedCornerShape(5.dp)
                                ),
                            contentAlignment = Alignment.Center
                        ) {
                            Text(
                                text = displayedTabs.size.coerceAtLeast(1).toString(),
                                color = MaterialTheme.colorScheme.onSurface,
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Bold
                            )
                        }
                    }

                    Box {
                        IconButton(onClick = { showMenu = true }) {
                            Icon(
                                Icons.Rounded.MoreVert,
                                contentDescription = "More options",
                                tint = MaterialTheme.colorScheme.onSurface
                            )
                        }
                        DropdownMenu(
                            expanded = showMenu,
                            onDismissRequest = { showMenu = false },
                            containerColor = MaterialTheme.colorScheme.surfaceContainerHigh
                        ) {
                            DropdownMenuItem(
                                leadingIcon = { Icon(Icons.Rounded.Refresh, contentDescription = null, modifier = Modifier.size(18.dp)) },
                                text = { Text("Reload") },
                                onClick = {
                                    showMenu = false
                                    stream.sendReload()
                                }
                            )
                            if (mode == BrowserControlMode.CONTROL) {
                                DropdownMenuItem(
                                    leadingIcon = { Icon(Icons.Rounded.Visibility, contentDescription = null, modifier = Modifier.size(18.dp)) },
                                    text = { Text("Hand Back to $botName") },
                                    onClick = {
                                        showMenu = false
                                        mode = BrowserControlMode.VIEW
                                    }
                                )
                            }
                            DropdownMenuItem(
                                leadingIcon = { Icon(Icons.Rounded.StopCircle, contentDescription = null, tint = ShoalHangupRed, modifier = Modifier.size(18.dp)) },
                                text = { Text("Stop Browser", color = ShoalHangupRed) },
                                onClick = {
                                    showMenu = false
                                    scope.launch {
                                        runCatching { controller.stopBrowser() }
                                        onDismiss()
                                    }
                                }
                            )
                        }
                    }
                }
            }

            HorizontalDivider(thickness = 0.5.dp, color = MaterialTheme.colorScheme.outlineVariant)

            // Native WebSocket Viewport
            Box(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxWidth()
                    .padding(horizontal = 6.dp, vertical = 6.dp)
                    .clip(RoundedCornerShape(12.dp))
                    .background(MaterialTheme.colorScheme.surfaceContainerLowest)
                    .onSizeChanged { viewportSize = it }
                    .pointerInput(mode, stream.frameMetadata, viewportSize) {
                        if (mode != BrowserControlMode.CONTROL) return@pointerInput
                        detectTapGestures { offset ->
                            val meta = stream.frameMetadata ?: return@detectTapGestures
                            val mapped = NativeBrowserCoordinateMapper.mapToViewport(
                                offset.x, offset.y,
                                viewportSize.width.toFloat(), viewportSize.height.toFloat(),
                                meta.deviceWidth, meta.deviceHeight
                            ) ?: return@detectTapGestures
                            stream.sendTap(mapped.first, mapped.second)
                        }
                    }
                    .pointerInput(mode, stream.frameMetadata, viewportSize) {
                        if (mode != BrowserControlMode.CONTROL) return@pointerInput
                        detectDragGestures { change, dragAmount ->
                            change.consume()
                            val meta = stream.frameMetadata ?: return@detectDragGestures
                            val mapped = NativeBrowserCoordinateMapper.mapToViewport(
                                change.position.x, change.position.y,
                                viewportSize.width.toFloat(), viewportSize.height.toFloat(),
                                meta.deviceWidth, meta.deviceHeight
                            ) ?: return@detectDragGestures
                            stream.sendScroll(mapped.first, mapped.second, -dragAmount.y.toDouble() * 1.4)
                        }
                    },
                contentAlignment = Alignment.Center
            ) {
                val frame = stream.currentFrame
                if (frame != null) {
                    Image(
                        bitmap = frame,
                        contentDescription = "Live browser",
                        modifier = Modifier.fillMaxSize(),
                        contentScale = ContentScale.Fit
                    )
                } else if (isLoading) {
                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        CircularProgressIndicator(
                            color = MaterialTheme.colorScheme.primary,
                            strokeWidth = 2.5.dp,
                            modifier = Modifier.size(30.dp)
                        )
                        Spacer(Modifier.height(12.dp))
                        Text(
                            "Connecting to live browser…",
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            style = MaterialTheme.typography.bodyMedium
                        )
                    }
                } else {
                    val err = loadError ?: stream.errorMessage ?: "Waiting for browser frame…"
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        modifier = Modifier.padding(24.dp)
                    ) {
                        Text(
                            err,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            style = MaterialTheme.typography.bodyMedium
                        )
                        Spacer(Modifier.height(12.dp))
                        Button(onClick = { scope.launch { reconnect(mode) } }) {
                            Text("Retry")
                        }
                    }
                }
            }

            HorizontalDivider(thickness = 0.5.dp, color = MaterialTheme.colorScheme.outlineVariant)

            // Material 3 Bottom Control Bar with Segmented Watch / Take Control
            Surface(
                color = MaterialTheme.colorScheme.surfaceContainer,
                modifier = Modifier.fillMaxWidth()
            ) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .navigationBarsPadding()
                        .imePadding()
                        .padding(horizontal = 8.dp, vertical = 8.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    if (showKeyboardBar && mode == BrowserControlMode.CONTROL) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 4.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            OutlinedTextField(
                                value = typingDraft,
                                onValueChange = { typingDraft = it },
                                placeholder = { Text("Type into active field…") },
                                singleLine = true,
                                shape = RoundedCornerShape(24.dp),
                                keyboardOptions = KeyboardOptions(imeAction = ImeAction.Send),
                                keyboardActions = KeyboardActions(onSend = {
                                    if (typingDraft.isNotEmpty()) {
                                        stream.sendType(typingDraft)
                                        stream.sendKey("Enter")
                                        typingDraft = ""
                                    }
                                }),
                                modifier = Modifier.weight(1f)
                            )
                            FilledIconButton(
                                onClick = {
                                    if (typingDraft.isNotEmpty()) {
                                        stream.sendType(typingDraft)
                                        typingDraft = ""
                                    }
                                }
                            ) {
                                Icon(Icons.AutoMirrored.Rounded.Send, contentDescription = "Send text")
                            }
                        }
                    }

                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.SpaceBetween
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            IconButton(onClick = { stream.sendBack() }) {
                                Icon(Icons.AutoMirrored.Rounded.ArrowBack, contentDescription = "Back")
                            }
                            IconButton(onClick = { stream.sendForward() }) {
                                Icon(Icons.AutoMirrored.Rounded.ArrowForward, contentDescription = "Forward")
                            }
                            if (mode == BrowserControlMode.CONTROL) {
                                IconButton(onClick = { showKeyboardBar = !showKeyboardBar }) {
                                    Icon(
                                        Icons.Rounded.Keyboard,
                                        contentDescription = "Keyboard",
                                        tint = if (showKeyboardBar) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurface
                                    )
                                }
                            }
                        }

                        SingleChoiceSegmentedButtonRow {
                            SegmentedButton(
                                selected = mode == BrowserControlMode.VIEW,
                                onClick = { mode = BrowserControlMode.VIEW },
                                shape = SegmentedButtonDefaults.itemShape(index = 0, count = 2),
                                icon = {
                                    SegmentedButtonDefaults.Icon(active = mode == BrowserControlMode.VIEW) {
                                        Icon(Icons.Rounded.Visibility, contentDescription = null, modifier = Modifier.size(16.dp))
                                    }
                                }
                            ) {
                                Text("Watch", maxLines = 1)
                            }
                            SegmentedButton(
                                selected = mode == BrowserControlMode.CONTROL,
                                onClick = { mode = BrowserControlMode.CONTROL },
                                shape = SegmentedButtonDefaults.itemShape(index = 1, count = 2),
                                icon = {
                                    SegmentedButtonDefaults.Icon(active = mode == BrowserControlMode.CONTROL) {
                                        Icon(Icons.Rounded.TouchApp, contentDescription = null, modifier = Modifier.size(16.dp))
                                    }
                                }
                            ) {
                                Text("Control", maxLines = 1)
                            }
                        }
                    }
                }
            }
        }
    }

    if (showTabSheet) {
        ModalBottomSheet(
            onDismissRequest = { showTabSheet = false },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
            containerColor = MaterialTheme.colorScheme.surfaceContainerLow
        ) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(bottom = 24.dp)
            ) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 20.dp, vertical = 6.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.SpaceBetween
                ) {
                    Text(
                        "Tabs (${displayedTabs.size})",
                        style = MaterialTheme.typography.headlineSmall,
                        color = MaterialTheme.colorScheme.onSurface
                    )
                    FilledTonalButton(
                        onClick = {
                            scope.launch {
                                stream.sendRelease()
                                runCatching { controller.openBrowserTab("https://www.google.com") }
                                reconnect(mode)
                            }
                            showTabSheet = false
                        }
                    ) {
                        Icon(Icons.Rounded.Add, contentDescription = null, modifier = Modifier.size(18.dp))
                        Spacer(Modifier.width(6.dp))
                        Text("New Tab")
                    }
                }

                Spacer(Modifier.height(8.dp))
                HorizontalDivider(thickness = 0.5.dp, color = MaterialTheme.colorScheme.outlineVariant)

                LazyColumn(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 12.dp, vertical = 8.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    items(displayedTabs, key = { it.id }) { tab ->
                        Surface(
                            onClick = {
                                stream.sendSwitchTab(tab.id)
                                showTabSheet = false
                            },
                            shape = RoundedCornerShape(14.dp),
                            color = if (tab.isActive) {
                                MaterialTheme.colorScheme.secondaryContainer
                            } else {
                                MaterialTheme.colorScheme.surfaceContainer
                            },
                            border = if (tab.isActive) {
                                BorderStroke(1.dp, ShoalGreen)
                            } else null
                        ) {
                            ListItem(
                                headlineContent = {
                                    Text(
                                        tab.title.ifBlank { tab.displayHost },
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                        fontWeight = if (tab.isActive) FontWeight.SemiBold else FontWeight.Normal
                                    )
                                },
                                supportingContent = {
                                    Text(
                                        tab.displayHost,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                },
                                trailingContent = if (displayedTabs.size > 1) {
                                    {
                                        IconButton(
                                            onClick = {
                                                scope.launch {
                                                    stream.sendRelease()
                                                    runCatching { controller.closeBrowserTab(tab.id) }
                                                    reconnect(mode)
                                                }
                                            }
                                        ) {
                                            Icon(Icons.Rounded.Close, contentDescription = "Close tab")
                                        }
                                    }
                                } else null,
                                colors = ListItemDefaults.colors(containerColor = Color.Transparent)
                            )
                        }
                    }
                }
            }
        }
    }
}
