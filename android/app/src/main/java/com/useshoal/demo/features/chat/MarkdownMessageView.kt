package com.useshoal.demo.features.chat

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.ClickableText
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.ContentCopy
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.useshoal.demo.core.theme.ShoalAccent
import com.useshoal.demo.core.theme.ShoalBorder
import com.useshoal.demo.core.theme.ShoalInlineCodeOrange
import com.useshoal.demo.core.theme.ShoalMono
import com.useshoal.demo.core.theme.ShoalSans
import com.useshoal.demo.core.theme.ShoalTableSurface
import com.useshoal.demo.core.theme.ShoalTextPrimary
import com.useshoal.demo.core.theme.ShoalTextSecondary
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

sealed class MarkdownBlock {
    data class Heading(val level: Int, val text: String) : MarkdownBlock()
    data class Paragraph(val text: String) : MarkdownBlock()
    data class BulletList(val items: List<String>) : MarkdownBlock()
    data class OrderedList(val items: List<Pair<String, String>>) : MarkdownBlock()
    data class Quote(val text: String) : MarkdownBlock()
    data class CodeBlock(val language: String?, val code: String) : MarkdownBlock()
    data class Table(val headers: List<String>, val rows: List<List<String>>) : MarkdownBlock()
    data object Divider : MarkdownBlock()
}

object MarkdownParser {
    private val HEADING_REGEX = Regex("""^(#{1,6})\s+(.*)$""")
    private val BULLET_REGEX = Regex("""^\s*[-*•]\s+(.*)$""")
    private val ORDERED_REGEX = Regex("""^\s*(\d+)[.)]\s+(.*)$""")
    private val DIVIDER_REGEX = Regex("""^\s*([-*_])\1{2,}\s*$""")
    private val TABLE_SEP_REGEX = Regex("""^\s*\|?[\s:\-|]+\|[\s:\-|]*$""")

    fun parse(raw: String): List<MarkdownBlock> {
        val lines = raw.replace("\r\n", "\n").split("\n")
        val blocks = mutableListOf<MarkdownBlock>()
        var i = 0

        while (i < lines.size) {
            val line = lines[i]
            val trimmed = line.trim()

            if (trimmed.isEmpty()) {
                i++
                continue
            }

            // Fenced code block
            if (trimmed.startsWith("```")) {
                val lang = trimmed.removePrefix("```").trim().takeIf(String::isNotEmpty)
                val codeLines = mutableListOf<String>()
                i++
                while (i < lines.size && !lines[i].trim().startsWith("```")) {
                    codeLines.add(lines[i])
                    i++
                }
                if (i < lines.size) i++ // consume closing fence
                blocks.add(MarkdownBlock.CodeBlock(lang, codeLines.joinToString("\n")))
                continue
            }

            // Horizontal divider
            if (DIVIDER_REGEX.matches(trimmed)) {
                blocks.add(MarkdownBlock.Divider)
                i++
                continue
            }

            // Markdown table
            if (trimmed.contains("|") && i + 1 < lines.size && TABLE_SEP_REGEX.matches(lines[i + 1]) && lines[i + 1].contains("-")) {
                val headers = splitTableRow(line)
                i += 2
                val rows = mutableListOf<List<String>>()
                while (i < lines.size && lines[i].trim().isNotEmpty() && lines[i].contains("|")) {
                    rows.add(splitTableRow(lines[i]))
                    i++
                }
                blocks.add(MarkdownBlock.Table(headers, rows))
                continue
            }

            // Heading
            val headingMatch = HEADING_REGEX.matchEntire(trimmed)
            if (headingMatch != null) {
                blocks.add(MarkdownBlock.Heading(headingMatch.groupValues[1].length, headingMatch.groupValues[2].trim()))
                i++
                continue
            }

            // Blockquote
            if (trimmed.startsWith(">")) {
                val quoteLines = mutableListOf<String>()
                while (i < lines.size && lines[i].trim().startsWith(">")) {
                    quoteLines.add(lines[i].trim().removePrefix(">").trimStart())
                    i++
                }
                blocks.add(MarkdownBlock.Quote(quoteLines.joinToString("\n")))
                continue
            }

            // Bullet list
            if (BULLET_REGEX.matches(line)) {
                val items = mutableListOf<String>()
                while (i < lines.size) {
                    val m = BULLET_REGEX.matchEntire(lines[i]) ?: break
                    items.add(m.groupValues[1].trim())
                    i++
                }
                blocks.add(MarkdownBlock.BulletList(items))
                continue
            }

            // Ordered list
            if (ORDERED_REGEX.matches(line)) {
                val items = mutableListOf<Pair<String, String>>()
                while (i < lines.size) {
                    val m = ORDERED_REGEX.matchEntire(lines[i]) ?: break
                    items.add(m.groupValues[1] to m.groupValues[2].trim())
                    i++
                }
                blocks.add(MarkdownBlock.OrderedList(items))
                continue
            }

            // Paragraph
            val paraLines = mutableListOf<String>()
            while (i < lines.size) {
                val cur = lines[i]
                val curTrim = cur.trim()
                if (curTrim.isEmpty() ||
                    curTrim.startsWith("```") ||
                    curTrim.startsWith(">") ||
                    HEADING_REGEX.matches(curTrim) ||
                    BULLET_REGEX.matches(cur) ||
                    ORDERED_REGEX.matches(cur) ||
                    DIVIDER_REGEX.matches(curTrim) ||
                    (curTrim.contains("|") && i + 1 < lines.size && TABLE_SEP_REGEX.matches(lines[i + 1]) && lines[i + 1].contains("-"))
                ) {
                    break
                }
                paraLines.add(cur)
                i++
            }
            blocks.add(MarkdownBlock.Paragraph(paraLines.joinToString("\n")))
        }
        return blocks
    }

    private fun splitTableRow(row: String): List<String> =
        row.trim().removePrefix("|").removeSuffix("|").split("|").map { it.trim() }
}

@Composable
fun MarkdownMessageView(
    text: String,
    textColor: Color = ShoalTextPrimary,
    modifier: Modifier = Modifier
) {
    val blocks = remember(text) { MarkdownParser.parse(text) }
    Column(
        modifier = modifier,
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        blocks.forEach { block ->
            when (block) {
                is MarkdownBlock.Heading -> {
                    val fontSize = when (block.level) {
                        1 -> 20.sp
                        2 -> 18.sp
                        else -> 16.sp
                    }
                    InlineMarkdownText(
                        text = block.text,
                        style = TextStyle(
                            color = textColor,
                            fontFamily = ShoalSans,
                            fontWeight = FontWeight.Bold,
                            fontSize = fontSize,
                            lineHeight = fontSize * 1.3f
                        )
                    )
                }
                is MarkdownBlock.Paragraph -> {
                    InlineMarkdownText(
                        text = block.text,
                        style = TextStyle(
                            color = textColor,
                            fontFamily = ShoalSans,
                            fontSize = 15.5.sp,
                            lineHeight = 22.sp
                        )
                    )
                }
                is MarkdownBlock.BulletList -> {
                    Column(verticalArrangement = Arrangement.spacedBy(5.dp)) {
                        block.items.forEach { item ->
                            Row(verticalAlignment = Alignment.Top) {
                                Text(
                                    "•",
                                    color = ShoalTextSecondary,
                                    fontSize = 15.5.sp,
                                    modifier = Modifier.padding(end = 8.dp, top = 0.5.dp)
                                )
                                InlineMarkdownText(
                                    text = item,
                                    style = TextStyle(
                                        color = textColor,
                                        fontFamily = ShoalSans,
                                        fontSize = 15.5.sp,
                                        lineHeight = 22.sp
                                    ),
                                    modifier = Modifier.weight(1f)
                                )
                            }
                        }
                    }
                }
                is MarkdownBlock.OrderedList -> {
                    Column(verticalArrangement = Arrangement.spacedBy(5.dp)) {
                        block.items.forEach { (num, item) ->
                            Row(verticalAlignment = Alignment.Top) {
                                Text(
                                    "$num.",
                                    color = ShoalTextSecondary,
                                    fontSize = 15.sp,
                                    fontWeight = FontWeight.Medium,
                                    modifier = Modifier.padding(end = 8.dp)
                                )
                                InlineMarkdownText(
                                    text = item,
                                    style = TextStyle(
                                        color = textColor,
                                        fontFamily = ShoalSans,
                                        fontSize = 15.5.sp,
                                        lineHeight = 22.sp
                                    ),
                                    modifier = Modifier.weight(1f)
                                )
                            }
                        }
                    }
                }
                is MarkdownBlock.Quote -> {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(8.dp))
                            .background(Color.White.copy(alpha = 0.04f))
                    ) {
                        Box(
                            modifier = Modifier
                                .width(3.dp)
                                .height(22.dp)
                                .background(ShoalTextSecondary.copy(alpha = 0.5f))
                        )
                        InlineMarkdownText(
                            text = block.text,
                            style = TextStyle(
                                color = ShoalTextSecondary,
                                fontFamily = ShoalSans,
                                fontSize = 15.sp,
                                lineHeight = 21.sp,
                                fontStyle = FontStyle.Italic
                            ),
                            modifier = Modifier.padding(horizontal = 10.dp, vertical = 6.dp)
                        )
                    }
                }
                is MarkdownBlock.CodeBlock -> CodeBlockCard(block.language, block.code)
                is MarkdownBlock.Table -> MarkdownTableCard(block.headers, block.rows)
                MarkdownBlock.Divider -> HorizontalDivider(color = ShoalBorder, thickness = 0.75.dp)
            }
        }
    }
}

@Suppress("DEPRECATION")
@Composable
private fun InlineMarkdownText(
    text: String,
    style: TextStyle,
    modifier: Modifier = Modifier
) {
    val uriHandler = LocalUriHandler.current
    val annotated = remember(text, style.color) { buildInlineAnnotatedString(text, style.color) }
    ClickableText(
        text = annotated,
        style = style,
        modifier = modifier,
        onClick = { offset ->
            annotated.getStringAnnotations(tag = "URL", start = offset, end = offset)
                .firstOrNull()?.let { ann ->
                    runCatching { uriHandler.openUri(ann.item) }
                }
        }
    )
}

private val INLINE_TOKEN_REGEX = Regex(
    """(`[^`]+`|\*\*[^*]+\*\*|__[^_]+__|\[([^\]]+)\]\((https?://[^)\s]+)\)|\*[^*\n]+\*|https?://[^\s<>)]+)"""
)

private fun buildInlineAnnotatedString(input: String, defaultColor: Color): AnnotatedString =
    buildAnnotatedString {
        var cursor = 0
        for (match in INLINE_TOKEN_REGEX.findAll(input)) {
            if (match.range.first > cursor) {
                append(input.substring(cursor, match.range.first))
            }
            val token = match.value
            when {
                token.startsWith("`") && token.endsWith("`") && token.length >= 2 -> {
                    val start = length
                    append(token.substring(1, token.length - 1))
                    addStyle(
                        SpanStyle(
                            fontFamily = ShoalMono,
                            color = ShoalInlineCodeOrange,
                            fontSize = 14.sp,
                            fontWeight = FontWeight.Medium,
                            background = Color.White.copy(alpha = 0.08f)
                        ),
                        start,
                        length
                    )
                }
                (token.startsWith("**") && token.endsWith("**")) || (token.startsWith("__") && token.endsWith("__")) -> {
                    val start = length
                    append(token.substring(2, token.length - 2))
                    addStyle(SpanStyle(fontWeight = FontWeight.Bold, color = defaultColor), start, length)
                }
                token.startsWith("[") -> {
                    val label = match.groupValues[2]
                    val url = match.groupValues[3]
                    val start = length
                    append(label)
                    addStyle(
                        SpanStyle(color = ShoalAccent, textDecoration = TextDecoration.Underline),
                        start,
                        length
                    )
                    addStringAnnotation("URL", url, start, length)
                }
                token.startsWith("http://") || token.startsWith("https://") -> {
                    val start = length
                    append(token)
                    addStyle(
                        SpanStyle(color = ShoalAccent, textDecoration = TextDecoration.Underline),
                        start,
                        length
                    )
                    addStringAnnotation("URL", token, start, length)
                }
                token.startsWith("*") && token.endsWith("*") && token.length >= 2 -> {
                    val start = length
                    append(token.substring(1, token.length - 1))
                    addStyle(SpanStyle(fontStyle = FontStyle.Italic), start, length)
                }
                else -> append(token)
            }
            cursor = match.range.last + 1
        }
        if (cursor < input.length) {
            append(input.substring(cursor))
        }
    }

@Suppress("DEPRECATION")
@Composable
private fun CodeBlockCard(language: String?, code: String) {
    val clipboard = LocalClipboardManager.current
    val scope = rememberCoroutineScope()
    var copied by remember { mutableStateOf(false) }

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(ShoalTableSurface)
            .border(0.5.dp, ShoalBorder, RoundedCornerShape(14.dp))
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .background(Color.White.copy(alpha = 0.04f))
                .padding(horizontal = 12.dp, vertical = 7.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            Text(
                text = language?.lowercase() ?: "code",
                color = ShoalTextSecondary,
                fontFamily = ShoalMono,
                fontSize = 11.5.sp
            )
            Row(
                modifier = Modifier
                    .clickable {
                        clipboard.setText(AnnotatedString(code))
                        copied = true
                        scope.launch {
                            delay(1500)
                            copied = false
                        }
                    },
                verticalAlignment = Alignment.CenterVertically
            ) {
                Icon(
                    imageVector = if (copied) Icons.Rounded.Check else Icons.Rounded.ContentCopy,
                    contentDescription = "Copy code",
                    tint = ShoalTextSecondary,
                    modifier = Modifier.size(13.dp)
                )
                Spacer(Modifier.width(4.dp))
                Text(
                    if (copied) "Copied" else "Copy",
                    color = ShoalTextSecondary,
                    fontSize = 11.5.sp
                )
            }
        }
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .horizontalScroll(rememberScrollState())
                .padding(12.dp)
        ) {
            Text(
                text = code,
                color = ShoalTextPrimary,
                fontFamily = ShoalMono,
                fontSize = 13.sp,
                lineHeight = 19.sp
            )
        }
    }
}

@Composable
private fun MarkdownTableCard(headers: List<String>, rows: List<List<String>>) {
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .background(ShoalTableSurface)
            .border(0.5.dp, ShoalBorder, RoundedCornerShape(12.dp))
            .horizontalScroll(rememberScrollState())
    ) {
        Column {
            Row(modifier = Modifier.background(Color.White.copy(alpha = 0.06f))) {
                headers.forEach { header ->
                    Text(
                        text = header,
                        color = ShoalTextPrimary,
                        fontWeight = FontWeight.SemiBold,
                        fontSize = 13.sp,
                        modifier = Modifier
                            .widthIn(min = 96.dp, max = 220.dp)
                            .padding(horizontal = 12.dp, vertical = 9.dp)
                    )
                }
            }
            rows.forEachIndexed { idx, row ->
                HorizontalDivider(color = ShoalBorder, thickness = 0.5.dp)
                Row(
                    modifier = Modifier.background(
                        if (idx % 2 == 1) Color.White.copy(alpha = 0.02f) else Color.Transparent
                    )
                ) {
                    headers.indices.forEach { col ->
                        val cell = row.getOrNull(col) ?: ""
                        InlineMarkdownText(
                            text = cell,
                            style = TextStyle(
                                color = ShoalTextPrimary.copy(alpha = 0.92f),
                                fontFamily = ShoalSans,
                                fontSize = 13.sp,
                                lineHeight = 18.sp
                            ),
                            modifier = Modifier
                                .widthIn(min = 96.dp, max = 220.dp)
                                .padding(horizontal = 12.dp, vertical = 8.dp)
                        )
                    }
                }
            }
        }
    }
}
