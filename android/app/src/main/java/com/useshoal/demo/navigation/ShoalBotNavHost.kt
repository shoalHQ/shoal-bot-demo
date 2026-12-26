package com.useshoal.demo.navigation

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.Star
import androidx.compose.material3.DrawerValue
import androidx.compose.material3.ExtendedFloatingActionButton
import androidx.compose.material3.FloatingActionButtonDefaults
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalDrawerSheet
import androidx.compose.material3.ModalNavigationDrawer
import androidx.compose.material3.NavigationDrawerItem
import androidx.compose.material3.NavigationDrawerItemDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.rememberDrawerState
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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.useshoal.demo.core.config.AppConfig
import com.useshoal.demo.core.network.BrowserControlMode
import com.useshoal.demo.core.network.ShoalBackendClient
import com.useshoal.demo.core.theme.ShoalGreen
import com.useshoal.demo.core.theme.ShoalSans
import com.useshoal.demo.core.theme.ShoalUserAvatarBackground
import com.useshoal.demo.core.theme.ShoalUserAvatarText
import com.useshoal.demo.features.chat.Bot
import com.useshoal.demo.features.chat.BotIcon
import com.useshoal.demo.features.chat.BotMascotView
import com.useshoal.demo.features.chat.BotProfileSheet
import com.useshoal.demo.features.chat.BrowserLiveDialog
import com.useshoal.demo.features.chat.CartesiaVoiceManager
import com.useshoal.demo.features.chat.ChatController
import com.useshoal.demo.features.chat.ChatScreen
import com.useshoal.demo.features.chat.ComputerInfoSheet
import com.useshoal.demo.features.chat.CreateEditBotSheet
import com.useshoal.demo.features.chat.FindInChatSheet
import com.useshoal.demo.features.chat.UserProfileSheet
import kotlinx.coroutines.launch

@Composable
fun ShoalBotNavHost(config: AppConfig) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val drawerState = rememberDrawerState(DrawerValue.Closed)

    val controller = remember(config.normalizedBaseUrl) {
        val client = ShoalBackendClient(baseUrl = config.normalizedBaseUrl)
        val voice = CartesiaVoiceManager(context = context.applicationContext, uiScope = scope)
        ChatController(
            scope = scope,
            backend = client,
            voiceManager = voice,
            cacheDir = context.cacheDir
        )
    }

    DisposableEffect(controller) {
        onDispose { controller.endVoiceCall() }
    }

    LaunchedEffect(controller) {
        controller.connectAndLoadBots()
    }

    var showCreateBot by remember { mutableStateOf(false) }
    var editingBot by remember { mutableStateOf<Bot?>(null) }
    var showBotProfile by remember { mutableStateOf(false) }
    var showComputer by remember { mutableStateOf(false) }
    var showUserProfile by remember { mutableStateOf(false) }
    var findInChatBot by remember { mutableStateOf<Bot?>(null) }
    var browserMode by remember { mutableStateOf<BrowserControlMode?>(null) }

    ModalNavigationDrawer(
        drawerState = drawerState,
        gesturesEnabled = true,
        drawerContent = {
            ShoalNavigationDrawerSheet(
                controller = controller,
                onSelectBot = { bot ->
                    controller.selectBot(bot)
                    scope.launch { drawerState.close() }
                },
                onCreateNewBot = {
                    controller.quickCreateNewBot()
                    scope.launch { drawerState.close() }
                },
                onOpenProfile = {
                    scope.launch { drawerState.close() }
                    showUserProfile = true
                }
            )
        }
    ) {
        ChatScreen(
            config = config,
            controller = controller,
            onOpenDrawer = { scope.launch { drawerState.open() } },
            onOpenBotProfile = { showBotProfile = true },
            onOpenCreateBot = { showCreateBot = true },
            onOpenEditBot = { editingBot = it },
            onOpenComputer = { showComputer = true },
            onOpenFindInChat = { findInChatBot = it },
            onOpenBrowser = { browserMode = it }
        )
    }

    if (showCreateBot) {
        CreateEditBotSheet(
            onDismiss = { showCreateBot = false },
            onSave = { name, tagline, persona, style, mascot ->
                controller.createBot(name, tagline, persona, BotIcon.SPARKLES, style, mascot)
            }
        )
    }

    editingBot?.let { bot ->
        CreateEditBotSheet(
            editingBot = bot,
            onDismiss = { editingBot = null },
            onSave = { name, tagline, persona, style, mascot ->
                controller.updateBot(bot, name, tagline, persona, bot.icon, style, mascot)
            }
        )
    }

    if (showBotProfile) {
        controller.activeBot?.let { bot ->
            BotProfileSheet(
                bot = bot,
                canDelete = controller.bots.size > 1,
                isBrowserRunning = controller.isBrowserRunning,
                onDismiss = { showBotProfile = false },
                onEdit = { editingBot = bot },
                onOpenComputer = { showComputer = true },
                onOpenBrowser = { browserMode = it },
                onStartVoice = { controller.startVoiceCall() },
                onDelete = { controller.deleteBot(bot) }
            )
        }
    }

    if (showComputer) {
        ComputerInfoSheet(
            bot = controller.activeBot,
            isBackendConnected = controller.isBackendConnected,
            isBrowserRunning = controller.isBrowserRunning,
            browserTabCount = controller.displayedBrowserTabCount,
            onDismiss = { showComputer = false },
            onOpenBrowser = { browserMode = it },
            onStartVoice = { controller.startVoiceCall() }
        )
    }

    if (showUserProfile) {
        UserProfileSheet(
            apiBaseUrl = config.normalizedBaseUrl,
            isBackendConnected = controller.isBackendConnected,
            backendError = controller.backendError,
            onRetry = { controller.connectAndLoadBots() },
            onDismiss = { showUserProfile = false }
        )
    }

    findInChatBot?.let { bot ->
        FindInChatSheet(
            bot = bot,
            onDismiss = { findInChatBot = null },
            onSelectMessage = { msg ->
                controller.highlightedMessageId = msg.id
            }
        )
    }

    browserMode?.let { mode ->
        BrowserLiveDialog(
            controller = controller,
            botName = controller.activeBot?.name ?: "Shoal Bot",
            initialMode = mode,
            onDismiss = { browserMode = null }
        )
    }
}

@Composable
private fun ShoalNavigationDrawerSheet(
    controller: ChatController,
    onSelectBot: (Bot) -> Unit,
    onCreateNewBot: () -> Unit,
    onOpenProfile: () -> Unit
) {
    var searchQuery by remember { mutableStateOf("") }
    val filteredBots = remember(searchQuery, controller.bots.toList()) {
        val q = searchQuery.trim().lowercase()
        if (q.isEmpty()) controller.bots.toList()
        else controller.bots.filter { it.name.lowercase().contains(q) }
    }

    ModalDrawerSheet(
        modifier = Modifier.width(308.dp),
        drawerContainerColor = MaterialTheme.colorScheme.surfaceContainerLow,
        drawerContentColor = MaterialTheme.colorScheme.onSurface,
        drawerShape = RoundedCornerShape(topEnd = 24.dp, bottomEnd = 24.dp)
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .weight(1f)
                .statusBarsPadding()
                .padding(top = 12.dp)
        ) {
            // Material 3 search pill
            Surface(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp),
                shape = RoundedCornerShape(28.dp),
                color = MaterialTheme.colorScheme.surfaceContainerHigh
            ) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(46.dp)
                        .padding(start = 16.dp, end = 6.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Icon(
                        Icons.Rounded.Search,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.size(20.dp)
                    )
                    Spacer(Modifier.width(10.dp))
                    Box(modifier = Modifier.weight(1f), contentAlignment = Alignment.CenterStart) {
                        BasicTextField(
                            value = searchQuery,
                            onValueChange = { searchQuery = it },
                            singleLine = true,
                            cursorBrush = SolidColor(MaterialTheme.colorScheme.primary),
                            textStyle = TextStyle(
                                color = MaterialTheme.colorScheme.onSurface,
                                fontSize = 15.sp,
                                fontFamily = ShoalSans
                            ),
                            modifier = Modifier.fillMaxWidth(),
                            decorationBox = { inner ->
                                if (searchQuery.isEmpty()) {
                                    Text(
                                        "Search bots",
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                        fontSize = 15.sp
                                    )
                                }
                                inner()
                            }
                        )
                    }
                    if (searchQuery.isNotEmpty()) {
                        IconButton(
                            onClick = { searchQuery = "" },
                            modifier = Modifier.size(34.dp)
                        ) {
                            Icon(
                                Icons.Rounded.Close,
                                contentDescription = "Clear search",
                                tint = MaterialTheme.colorScheme.onSurfaceVariant,
                                modifier = Modifier.size(18.dp)
                            )
                        }
                    }
                }
            }

            Spacer(Modifier.height(16.dp))

            // Bots section label (bots only — no Automations, Projects, or recent sessions)
            Text(
                text = "BOTS",
                style = MaterialTheme.typography.labelSmall.copy(letterSpacing = 1.sp),
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(horizontal = 24.dp, vertical = 8.dp)
            )

            LazyColumn(
                modifier = Modifier
                    .fillMaxWidth()
                    .weight(1f),
                contentPadding = PaddingValues(vertical = 4.dp),
                verticalArrangement = Arrangement.spacedBy(2.dp)
            ) {
                items(filteredBots, key = { it.id }) { bot ->
                    val selected = controller.activeBotId == bot.id
                    NavigationDrawerItem(
                        selected = selected,
                        onClick = { onSelectBot(bot) },
                        icon = { BotMascotView(mascot = bot.mascot, size = 28.dp) },
                        label = {
                            Text(
                                text = bot.name,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium
                            )
                        },
                        badge = if (bot.isStarred) {
                            {
                                Icon(
                                    Icons.Rounded.Star,
                                    contentDescription = "Starred",
                                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                                    modifier = Modifier.size(14.dp)
                                )
                            }
                        } else null,
                        modifier = Modifier.padding(NavigationDrawerItemDefaults.ItemPadding),
                        colors = NavigationDrawerItemDefaults.colors(
                            selectedContainerColor = MaterialTheme.colorScheme.secondaryContainer,
                            selectedTextColor = MaterialTheme.colorScheme.onSecondaryContainer,
                            unselectedContainerColor = Color.Transparent,
                            unselectedTextColor = MaterialTheme.colorScheme.onSurface
                        )
                    )
                }
            }
        }

        HorizontalDivider(
            thickness = 0.5.dp,
            color = MaterialTheme.colorScheme.outlineVariant
        )

        // Drawer footer (ONLY inside navigation drawer)
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .navigationBarsPadding()
                .padding(horizontal = 16.dp, vertical = 14.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            Row(
                modifier = Modifier
                    .weight(1f)
                    .clip(RoundedCornerShape(14.dp))
                    .clickable(onClick = onOpenProfile)
                    .padding(horizontal = 6.dp, vertical = 6.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Box(
                    modifier = Modifier
                        .size(38.dp)
                        .clip(CircleShape)
                        .background(ShoalUserAvatarBackground),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        "K",
                        color = ShoalUserAvatarText,
                        fontSize = 16.sp,
                        fontWeight = FontWeight.SemiBold
                    )
                }
                Column {
                    Text(
                        "Karthik",
                        style = MaterialTheme.typography.titleMedium.copy(fontSize = 14.5.sp),
                        color = MaterialTheme.colorScheme.onSurface,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(5.dp)
                    ) {
                        Box(
                            modifier = Modifier
                                .size(6.dp)
                                .clip(CircleShape)
                                .background(
                                    if (controller.isBackendConnected) ShoalGreen
                                    else MaterialTheme.colorScheme.onSurfaceVariant
                                )
                        )
                        Text(
                            if (controller.isBackendConnected) "Connected" else "Offline",
                            style = MaterialTheme.typography.bodySmall.copy(fontSize = 11.5.sp),
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
                }
            }

            Spacer(Modifier.width(8.dp))

            ExtendedFloatingActionButton(
                onClick = onCreateNewBot,
                icon = {
                    Icon(
                        Icons.Rounded.Add,
                        contentDescription = null,
                        modifier = Modifier.size(18.dp)
                    )
                },
                text = { Text("New Bot", maxLines = 1) },
                containerColor = MaterialTheme.colorScheme.primaryContainer,
                contentColor = MaterialTheme.colorScheme.onPrimaryContainer,
                shape = RoundedCornerShape(16.dp),
                elevation = FloatingActionButtonDefaults.elevation(
                    defaultElevation = 0.dp,
                    pressedElevation = 0.dp
                )
            )
        }
    }
}
