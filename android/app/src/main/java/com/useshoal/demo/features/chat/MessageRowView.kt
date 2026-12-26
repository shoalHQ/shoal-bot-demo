package com.useshoal.demo.features.chat

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Call
import androidx.compose.material.icons.rounded.ContentCopy
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.Description
import androidx.compose.material.icons.rounded.Image
import androidx.compose.material.icons.rounded.PictureAsPdf
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.TouchApp
import androidx.compose.material3.AssistChip
import androidx.compose.material3.AssistChipDefaults
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.useshoal.demo.core.theme.ShoalGreen
import com.useshoal.demo.core.theme.ShoalHangupRed
import com.useshoal.demo.core.theme.ShoalSans
import com.useshoal.demo.core.theme.ShoalUserBubble
import com.useshoal.demo.core.theme.ShoalUserBubbleText

@Suppress("DEPRECATION")
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun MessageRowView(
    message: ChatMessage,
    isHighlighted: Boolean,
    groupedWithPrevious: Boolean,
    groupedWithNext: Boolean,
    showBrowserTakeControl: Boolean,
    botName: String = "Shoal Bot",
    botMascot: BotMascotStyle = BotMascotStyle.BLUE_BEAN,
    onVoiceCallTap: () -> Unit,
    onRegenerate: () -> Unit,
    onDelete: () -> Unit,
    onAnswerQuestion: (String) -> Unit,
    onDecideApproval: (Boolean) -> Unit,
    onOpenFile: (MessageFileRef) -> Unit,
    onTakeControlBrowser: () -> Unit
) {
    val kind = message.kind
    if (kind is MessageKind.VoiceCall) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .padding(vertical = 4.dp),
            contentAlignment = Alignment.Center
        ) {
            AssistChip(
                onClick = onVoiceCallTap,
                label = {
                    Text(
                        "Voice call · ${kind.duration}",
                        fontFamily = ShoalSans,
                        fontSize = 13.sp
                    )
                },
                leadingIcon = {
                    Icon(
                        Icons.Rounded.Call,
                        contentDescription = null,
                        modifier = Modifier.size(16.dp)
                    )
                },
                shape = RoundedCornerShape(999.dp),
                colors = AssistChipDefaults.assistChipColors(
                    containerColor = MaterialTheme.colorScheme.surfaceContainer,
                    labelColor = MaterialTheme.colorScheme.onSurfaceVariant,
                    leadingIconContentColor = MaterialTheme.colorScheme.onSurfaceVariant
                ),
                border = BorderStroke(0.5.dp, MaterialTheme.colorScheme.outlineVariant)
            )
        }
        return
    }

    val isUser = message.role == MessageRole.USER
    val clipboard = LocalClipboardManager.current
    var showMenu by remember { mutableStateOf(false) }

    val shape = RoundedCornerShape(
        topStart = if (!isUser && groupedWithPrevious) 6.dp else 20.dp,
        topEnd = if (isUser && groupedWithPrevious) 6.dp else 20.dp,
        bottomStart = if (!isUser) {
            if (groupedWithNext) 6.dp else 4.dp
        } else 20.dp,
        bottomEnd = if (isUser) {
            if (groupedWithNext) 6.dp else 4.dp
        } else 20.dp
    )

    Column(
        modifier = Modifier.fillMaxWidth(),
        horizontalAlignment = if (isUser) Alignment.End else Alignment.Start
    ) {
        if (!isUser && !groupedWithPrevious) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp),
                modifier = Modifier.padding(start = 4.dp, bottom = 5.dp)
            ) {
                BotMascotView(mascot = botMascot, size = 18.dp)
                Text(
                    text = botName,
                    style = MaterialTheme.typography.labelMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
        }

        Box {
            Surface(
                shape = shape,
                color = if (isUser) ShoalUserBubble else MaterialTheme.colorScheme.surfaceContainerLow,
                border = when {
                    isHighlighted -> BorderStroke(1.5.dp, MaterialTheme.colorScheme.primary)
                    !isUser -> BorderStroke(0.5.dp, MaterialTheme.colorScheme.outlineVariant)
                    else -> null
                },
                modifier = Modifier
                    .widthIn(max = if (isUser) 304.dp else 348.dp)
                    .clip(shape)
                    .combinedClickable(
                        onClick = {},
                        onLongClick = { showMenu = true }
                    )
            ) {
                Column(modifier = Modifier.padding(horizontal = 14.dp, vertical = 10.dp)) {
                    when {
                        message.isStreaming && message.text.isEmpty() -> {
                            TypingDots()
                        }
                        isUser -> {
                            Text(
                                text = message.text,
                                color = ShoalUserBubbleText,
                                fontFamily = ShoalSans,
                                fontSize = 15.5.sp,
                                lineHeight = 22.sp
                            )
                        }
                        else -> {
                            MarkdownMessageView(text = message.text)
                        }
                    }

                    // File attachment preview chips
                    if (message.files.isNotEmpty() && !message.isStreaming) {
                        Spacer(Modifier.height(8.dp))
                        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            message.files.forEach { file ->
                                val icon = when {
                                    file.isImage -> Icons.Rounded.Image
                                    file.isPdf -> Icons.Rounded.PictureAsPdf
                                    else -> Icons.Rounded.Description
                                }
                                Surface(
                                    onClick = { onOpenFile(file) },
                                    shape = RoundedCornerShape(12.dp),
                                    color = MaterialTheme.colorScheme.surfaceContainerHigh,
                                    border = BorderStroke(0.5.dp, MaterialTheme.colorScheme.outlineVariant),
                                    modifier = Modifier.fillMaxWidth()
                                ) {
                                    Row(
                                        modifier = Modifier.padding(horizontal = 12.dp, vertical = 9.dp),
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Icon(
                                            icon,
                                            contentDescription = null,
                                            tint = MaterialTheme.colorScheme.primary,
                                            modifier = Modifier.size(18.dp)
                                        )
                                        Spacer(Modifier.width(10.dp))
                                        Text(
                                            text = file.name,
                                            color = MaterialTheme.colorScheme.onSurface,
                                            style = MaterialTheme.typography.bodySmall.copy(fontSize = 13.5.sp),
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis,
                                            modifier = Modifier.weight(1f)
                                        )
                                        Spacer(Modifier.width(8.dp))
                                        Surface(
                                            shape = RoundedCornerShape(6.dp),
                                            color = MaterialTheme.colorScheme.surfaceContainerHighest
                                        ) {
                                            Text(
                                                file.extension.uppercase(),
                                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                                style = MaterialTheme.typography.labelSmall.copy(fontSize = 10.sp),
                                                modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Interactive Question card
                    val question = message.question
                    if (question != null) {
                        Spacer(Modifier.height(10.dp))
                        if (question.state == "waiting" && question.choices.isNotEmpty()) {
                            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                question.choices.forEach { choice ->
                                    FilledTonalButton(
                                        onClick = { onAnswerQuestion(choice) },
                                        shape = RoundedCornerShape(12.dp),
                                        contentPadding = PaddingValues(horizontal = 14.dp, vertical = 10.dp),
                                        modifier = Modifier.fillMaxWidth()
                                    ) {
                                        Text(
                                            choice,
                                            modifier = Modifier.fillMaxWidth(),
                                            style = MaterialTheme.typography.labelLarge
                                        )
                                    }
                                }
                            }
                        } else if (!question.answer.isNullOrBlank()) {
                            Text(
                                "Answered: ${question.answer}",
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant
                            )
                        }
                    }

                    // Interactive Approval card
                    val approval = message.approval
                    if (approval != null) {
                        Spacer(Modifier.height(10.dp))
                        if (approval.state == "waiting") {
                            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                Button(
                                    onClick = { onDecideApproval(true) },
                                    shape = RoundedCornerShape(12.dp),
                                    colors = ButtonDefaults.buttonColors(
                                        containerColor = ShoalGreen,
                                        contentColor = Color(0xFF062E22)
                                    ),
                                    modifier = Modifier.weight(1f)
                                ) {
                                    Text("Approve")
                                }
                                OutlinedButton(
                                    onClick = { onDecideApproval(false) },
                                    shape = RoundedCornerShape(12.dp),
                                    border = BorderStroke(1.dp, MaterialTheme.colorScheme.outline),
                                    colors = ButtonDefaults.outlinedButtonColors(
                                        contentColor = ShoalHangupRed
                                    ),
                                    modifier = Modifier.weight(1f)
                                ) {
                                    Text("Deny")
                                }
                            }
                        } else {
                            Text(
                                "Approval: ${approval.state}",
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant
                            )
                        }
                    }

                    // Browser Take Control CTA
                    if (showBrowserTakeControl) {
                        Spacer(Modifier.height(10.dp))
                        FilledTonalButton(
                            onClick = onTakeControlBrowser,
                            shape = RoundedCornerShape(999.dp),
                            contentPadding = PaddingValues(horizontal = 16.dp, vertical = 8.dp)
                        ) {
                            Icon(
                                Icons.Rounded.TouchApp,
                                contentDescription = null,
                                modifier = Modifier.size(16.dp)
                            )
                            Spacer(Modifier.width(8.dp))
                            Text("Take Control")
                        }
                    }
                }
            }

            DropdownMenu(
                expanded = showMenu,
                onDismissRequest = { showMenu = false },
                containerColor = MaterialTheme.colorScheme.surfaceContainerHigh
            ) {
                if (message.text.isNotEmpty()) {
                    DropdownMenuItem(
                        leadingIcon = { Icon(Icons.Rounded.ContentCopy, contentDescription = null, modifier = Modifier.size(18.dp)) },
                        text = { Text("Copy") },
                        onClick = {
                            clipboard.setText(AnnotatedString(message.text))
                            showMenu = false
                        }
                    )
                }
                if (!isUser) {
                    DropdownMenuItem(
                        leadingIcon = { Icon(Icons.Rounded.Refresh, contentDescription = null, modifier = Modifier.size(18.dp)) },
                        text = { Text("Regenerate") },
                        onClick = {
                            showMenu = false
                            onRegenerate()
                        }
                    )
                }
                DropdownMenuItem(
                    leadingIcon = {
                        Icon(
                            Icons.Rounded.Delete,
                            contentDescription = null,
                            tint = ShoalHangupRed,
                            modifier = Modifier.size(18.dp)
                        )
                    },
                    text = { Text("Delete", color = ShoalHangupRed) },
                    onClick = {
                        showMenu = false
                        onDelete()
                    }
                )
            }
        }
    }
}

@Composable
private fun TypingDots() {
    val transition = rememberInfiniteTransition(label = "typing")
    Row(
        horizontalArrangement = Arrangement.spacedBy(5.dp),
        modifier = Modifier.padding(vertical = 4.dp, horizontal = 2.dp)
    ) {
        repeat(3) { idx ->
            val alpha by transition.animateFloat(
                initialValue = 0.25f,
                targetValue = 0.9f,
                animationSpec = infiniteRepeatable(
                    animation = tween(550, delayMillis = idx * 160, easing = LinearEasing),
                    repeatMode = RepeatMode.Reverse
                ),
                label = "dot-$idx"
            )
            Box(
                modifier = Modifier
                    .size(7.dp)
                    .alpha(alpha)
                    .clip(CircleShape)
                    .background(MaterialTheme.colorScheme.onSurfaceVariant)
            )
        }
    }
}
