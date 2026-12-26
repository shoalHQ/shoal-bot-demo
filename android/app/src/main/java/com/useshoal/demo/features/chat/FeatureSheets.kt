package com.useshoal.demo.features.chat

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Call
import androidx.compose.material.icons.rounded.Computer
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.Language
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.ListItem
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.useshoal.demo.core.network.BrowserControlMode
import com.useshoal.demo.core.theme.ShoalGreen
import com.useshoal.demo.core.theme.ShoalHangupRed
import com.useshoal.demo.core.theme.ShoalUserAvatarBackground
import com.useshoal.demo.core.theme.ShoalUserAvatarText

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun CreateEditBotSheet(
    editingBot: Bot? = null,
    onDismiss: () -> Unit,
    onSave: (name: String, tagline: String, persona: String, style: BotStyle, mascot: BotMascotStyle) -> Unit
) {
    var name by remember { mutableStateOf(editingBot?.name ?: "") }
    var tagline by remember { mutableStateOf(editingBot?.tagline ?: "") }
    var persona by remember { mutableStateOf(editingBot?.persona ?: "") }
    var style by remember { mutableStateOf(editingBot?.style ?: BotStyle.CONCISE) }
    var mascot by remember { mutableStateOf(editingBot?.mascot ?: BotMascotStyle.BLUE_BEAN) }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = MaterialTheme.colorScheme.surfaceContainerLow
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 20.dp)
                .padding(bottom = 28.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceBetween,
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text(
                    if (editingBot == null) "New Bot" else "Edit Bot",
                    style = MaterialTheme.typography.headlineSmall,
                    color = MaterialTheme.colorScheme.onSurface
                )
                Button(
                    onClick = {
                        onSave(name.trim(), tagline.trim(), persona.trim(), style, mascot)
                        onDismiss()
                    },
                    enabled = name.isNotBlank()
                ) {
                    Text("Save")
                }
            }

            // Mascot picker
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                BotMascotStyle.entries.forEach { option ->
                    Box(
                        modifier = Modifier
                            .clip(CircleShape)
                            .border(
                                width = if (mascot == option) 2.dp else 0.dp,
                                color = if (mascot == option) MaterialTheme.colorScheme.primary else Color.Transparent,
                                shape = CircleShape
                            )
                            .clickable { mascot = option }
                            .padding(3.dp)
                    ) {
                        BotMascotView(mascot = option, size = 36.dp)
                    }
                }
            }

            OutlinedTextField(
                value = name,
                onValueChange = { name = it },
                label = { Text("Name") },
                placeholder = { Text("e.g. Research Bot") },
                singleLine = true,
                shape = RoundedCornerShape(14.dp),
                modifier = Modifier.fillMaxWidth()
            )
            OutlinedTextField(
                value = tagline,
                onValueChange = { tagline = it },
                label = { Text("Tagline") },
                placeholder = { Text("Short description") },
                singleLine = true,
                shape = RoundedCornerShape(14.dp),
                modifier = Modifier.fillMaxWidth()
            )
            OutlinedTextField(
                value = persona,
                onValueChange = { persona = it },
                label = { Text("Instructions") },
                placeholder = { Text("How should this bot behave?") },
                minLines = 2,
                maxLines = 4,
                shape = RoundedCornerShape(14.dp),
                modifier = Modifier.fillMaxWidth()
            )

            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                BotStyle.entries.forEach { option ->
                    FilterChip(
                        selected = style == option,
                        onClick = { style = option },
                        label = { Text(option.displayName) }
                    )
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun BotProfileSheet(
    bot: Bot,
    canDelete: Boolean,
    isBrowserRunning: Boolean,
    onDismiss: () -> Unit,
    onEdit: () -> Unit,
    onOpenComputer: () -> Unit,
    onOpenBrowser: (BrowserControlMode) -> Unit,
    onStartVoice: () -> Unit,
    onDelete: () -> Unit
) {
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = MaterialTheme.colorScheme.surfaceContainerLow
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(bottom = 24.dp),
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            BotMascotView(mascot = bot.mascot, size = 64.dp)
            Spacer(Modifier.height(10.dp))
            Text(
                bot.name,
                style = MaterialTheme.typography.headlineSmall,
                color = MaterialTheme.colorScheme.onSurface
            )
            if (bot.tagline.isNotBlank()) {
                Spacer(Modifier.height(4.dp))
                Text(
                    bot.tagline,
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
            Spacer(Modifier.height(16.dp))
            HorizontalDivider(thickness = 0.5.dp, color = MaterialTheme.colorScheme.outlineVariant)

            SheetActionListItem(Icons.Rounded.Edit, "Edit Bot") { onDismiss(); onEdit() }
            HorizontalDivider(thickness = 0.5.dp, color = MaterialTheme.colorScheme.outlineVariant, modifier = Modifier.padding(start = 56.dp))
            SheetActionListItem(Icons.Rounded.Computer, "Cloud Computer") { onDismiss(); onOpenComputer() }
            if (isBrowserRunning) {
                HorizontalDivider(thickness = 0.5.dp, color = MaterialTheme.colorScheme.outlineVariant, modifier = Modifier.padding(start = 56.dp))
                SheetActionListItem(Icons.Rounded.Language, "Open Live Browser", badge = "Live") {
                    onDismiss()
                    onOpenBrowser(BrowserControlMode.VIEW)
                }
            }
            HorizontalDivider(thickness = 0.5.dp, color = MaterialTheme.colorScheme.outlineVariant, modifier = Modifier.padding(start = 56.dp))
            SheetActionListItem(Icons.Rounded.Call, "Start Voice Call") { onDismiss(); onStartVoice() }
            if (canDelete) {
                HorizontalDivider(thickness = 0.5.dp, color = MaterialTheme.colorScheme.outlineVariant, modifier = Modifier.padding(start = 56.dp))
                SheetActionListItem(Icons.Rounded.Delete, "Delete Bot", tint = ShoalHangupRed) { onDismiss(); onDelete() }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ComputerInfoSheet(
    bot: Bot?,
    isBackendConnected: Boolean,
    isBrowserRunning: Boolean,
    browserTabCount: Int,
    onDismiss: () -> Unit,
    onOpenBrowser: (BrowserControlMode) -> Unit,
    onStartVoice: () -> Unit
) {
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = MaterialTheme.colorScheme.surfaceContainerLow
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(bottom = 24.dp)
        ) {
            Text(
                "Shoal Computer",
                style = MaterialTheme.typography.headlineSmall,
                color = MaterialTheme.colorScheme.onSurface,
                modifier = Modifier.padding(horizontal = 20.dp, vertical = 8.dp)
            )
            SheetInfoListItem("Status", if (isBackendConnected) (bot?.computerStatus ?: "idle") else "offline")
            HorizontalDivider(thickness = 0.5.dp, color = MaterialTheme.colorScheme.outlineVariant, modifier = Modifier.padding(horizontal = 20.dp))
            SheetInfoListItem("Model", bot?.let { "${it.provider ?: "—"} / ${it.model ?: "—"}" } ?: "—")
            bot?.mailAddress?.let {
                HorizontalDivider(thickness = 0.5.dp, color = MaterialTheme.colorScheme.outlineVariant, modifier = Modifier.padding(horizontal = 20.dp))
                SheetInfoListItem("Mail", it)
            }
            HorizontalDivider(thickness = 0.5.dp, color = MaterialTheme.colorScheme.outlineVariant, modifier = Modifier.padding(horizontal = 20.dp))
            SheetInfoListItem("Browser", if (isBrowserRunning) "running ($browserTabCount tabs)" else "closed")

            Spacer(Modifier.height(8.dp))
            HorizontalDivider(thickness = 0.5.dp, color = MaterialTheme.colorScheme.outlineVariant)

            if (isBrowserRunning) {
                SheetActionListItem(Icons.Rounded.Language, "Take Control of Browser", badge = "Live") {
                    onDismiss()
                    onOpenBrowser(BrowserControlMode.CONTROL)
                }
                HorizontalDivider(thickness = 0.5.dp, color = MaterialTheme.colorScheme.outlineVariant, modifier = Modifier.padding(start = 56.dp))
            }
            SheetActionListItem(Icons.Rounded.Call, "Voice Companion Call") {
                onDismiss()
                onStartVoice()
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun FindInChatSheet(
    bot: Bot,
    onDismiss: () -> Unit,
    onSelectMessage: (ChatMessage) -> Unit
) {
    var query by remember { mutableStateOf("") }
    val matches = remember(query, bot.messages) {
        val q = query.trim().lowercase()
        if (q.isEmpty()) emptyList()
        else bot.messages.filter { it.text.lowercase().contains(q) }
    }
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = MaterialTheme.colorScheme.surfaceContainerLow
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 20.dp)
                .padding(bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Text(
                "Find in Chat",
                style = MaterialTheme.typography.headlineSmall,
                color = MaterialTheme.colorScheme.onSurface
            )
            OutlinedTextField(
                value = query,
                onValueChange = { query = it },
                placeholder = { Text("Search messages…") },
                leadingIcon = { Icon(Icons.Rounded.Search, contentDescription = null) },
                singleLine = true,
                shape = RoundedCornerShape(28.dp),
                modifier = Modifier.fillMaxWidth()
            )
            LazyColumn {
                items(matches, key = { it.id }) { msg ->
                    ListItem(
                        headlineContent = {
                            Text(
                                if (msg.role == MessageRole.USER) "You" else bot.name,
                                style = MaterialTheme.typography.labelLarge
                            )
                        },
                        supportingContent = {
                            Text(
                                msg.text,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis
                            )
                        },
                        colors = ListItemDefaults.colors(containerColor = Color.Transparent),
                        modifier = Modifier
                            .clip(RoundedCornerShape(12.dp))
                            .clickable {
                                onSelectMessage(msg)
                                onDismiss()
                            }
                    )
                    HorizontalDivider(thickness = 0.5.dp, color = MaterialTheme.colorScheme.outlineVariant)
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun UserProfileSheet(
    apiBaseUrl: String,
    isBackendConnected: Boolean,
    backendError: String? = null,
    onRetry: () -> Unit = {},
    onDismiss: () -> Unit
) {
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = MaterialTheme.colorScheme.surfaceContainerLow
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(bottom = 28.dp),
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            Box(
                modifier = Modifier
                    .size(58.dp)
                    .clip(CircleShape)
                    .background(ShoalUserAvatarBackground),
                contentAlignment = Alignment.Center
            ) {
                Text(
                    "K",
                    color = ShoalUserAvatarText,
                    fontSize = 24.sp,
                    fontWeight = FontWeight.SemiBold
                )
            }
            Spacer(Modifier.height(10.dp))
            Text(
                "Karthik",
                style = MaterialTheme.typography.headlineSmall,
                color = MaterialTheme.colorScheme.onSurface
            )
            Spacer(Modifier.height(16.dp))
            HorizontalDivider(thickness = 0.5.dp, color = MaterialTheme.colorScheme.outlineVariant)
            SheetInfoListItem("Backend", apiBaseUrl)
            HorizontalDivider(thickness = 0.5.dp, color = MaterialTheme.colorScheme.outlineVariant, modifier = Modifier.padding(horizontal = 20.dp))
            SheetInfoListItem("Connection", if (isBackendConnected) "Connected" else "Demo / Offline")
            if (!isBackendConnected && !backendError.isNullOrBlank()) {
                HorizontalDivider(thickness = 0.5.dp, color = MaterialTheme.colorScheme.outlineVariant, modifier = Modifier.padding(horizontal = 20.dp))
                SheetInfoListItem("Error", backendError)
            }
            if (!isBackendConnected) {
                Spacer(Modifier.height(16.dp))
                Button(onClick = onRetry) {
                    Text("Retry Connection")
                }
            }
        }
    }
}

@Composable
private fun SheetInfoListItem(label: String, value: String) {
    ListItem(
        headlineContent = {
            Text(
                label,
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant
            )
        },
        trailingContent = {
            Text(
                value,
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurface,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        },
        colors = ListItemDefaults.colors(containerColor = Color.Transparent)
    )
}

@Composable
private fun SheetActionListItem(
    icon: ImageVector,
    title: String,
    tint: Color = MaterialTheme.colorScheme.onSurface,
    badge: String? = null,
    onClick: () -> Unit
) {
    ListItem(
        leadingContent = {
            Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(22.dp))
        },
        headlineContent = {
            Text(title, color = tint, style = MaterialTheme.typography.bodyLarge.copy(fontSize = 15.5.sp))
        },
        trailingContent = badge?.let {
            {
                Surface(
                    shape = RoundedCornerShape(999.dp),
                    color = ShoalGreen.copy(alpha = 0.16f)
                ) {
                    Text(
                        it,
                        color = ShoalGreen,
                        style = MaterialTheme.typography.labelSmall,
                        modifier = Modifier.padding(horizontal = 10.dp, vertical = 4.dp)
                    )
                }
            }
        },
        colors = ListItemDefaults.colors(containerColor = Color.Transparent),
        modifier = Modifier.clickable(onClick = onClick)
    )
}
