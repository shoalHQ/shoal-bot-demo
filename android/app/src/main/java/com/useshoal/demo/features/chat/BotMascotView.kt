package com.useshoal.demo.features.chat

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.useshoal.demo.core.theme.ShoalAccent
import com.useshoal.demo.core.theme.ShoalAmberMascot
import com.useshoal.demo.core.theme.ShoalEmeraldMascot
import com.useshoal.demo.core.theme.ShoalPinkMascot
import com.useshoal.demo.core.theme.ShoalVioletMascot

@Composable
fun BotMascotView(
    mascot: BotMascotStyle,
    size: Dp = 44.dp,
    modifier: Modifier = Modifier
) {
    val bgColor = when (mascot) {
        BotMascotStyle.WHITE_ORB -> Color.White
        BotMascotStyle.BLUE_BEAN -> ShoalAccent
        BotMascotStyle.PINK_HEART -> ShoalPinkMascot
        BotMascotStyle.EMERALD_DROP -> ShoalEmeraldMascot
        BotMascotStyle.AMBER_SUN -> ShoalAmberMascot
        BotMascotStyle.VIOLET_STAR -> ShoalVioletMascot
    }
    val waveColor = if (mascot == BotMascotStyle.WHITE_ORB) Color.Black else Color.White

    // Flat, gradient-free Shoal double-wave emblem inside a clean circle
    Canvas(modifier = modifier.size(size)) {
        val w = this.size.width
        val h = this.size.height
        drawCircle(color = bgColor, radius = w / 2f)

        val strokeW = (w * 0.085f).coerceAtLeast(2f)
        val xStart = w * 0.27f
        val xEnd = w * 0.73f
        val mid = (xStart + xEnd) / 2f
        val amp = h * 0.085f

        val topY = h * 0.42f
        val topWave = Path().apply {
            moveTo(xStart, topY)
            cubicTo(xStart + w * 0.08f, topY - amp, mid - w * 0.04f, topY - amp, mid, topY)
            cubicTo(mid + w * 0.04f, topY + amp, xEnd - w * 0.08f, topY + amp, xEnd, topY)
        }
        val botY = h * 0.59f
        val botWave = Path().apply {
            moveTo(xStart, botY)
            cubicTo(xStart + w * 0.08f, botY - amp, mid - w * 0.04f, botY - amp, mid, botY)
            cubicTo(mid + w * 0.04f, botY + amp, xEnd - w * 0.08f, botY + amp, xEnd, botY)
        }
        val stroke = Stroke(width = strokeW, cap = StrokeCap.Round)
        drawPath(topWave, color = waveColor, style = stroke)
        drawPath(botWave, color = waveColor, style = stroke)
    }
}

@Composable
fun TwoLineMenuGlyph(
    color: Color = Color.White.copy(alpha = 0.92f),
    modifier: Modifier = Modifier
) {
    Canvas(modifier = modifier.size(width = 18.dp, height = 10.dp)) {
        val h = size.height
        val w = size.width
        val strokeW = 1.8.dp.toPx()
        drawLine(
            color = color,
            start = Offset(0f, strokeW / 2f),
            end = Offset(w, strokeW / 2f),
            strokeWidth = strokeW,
            cap = StrokeCap.Round
        )
        drawLine(
            color = color,
            start = Offset(0f, h - strokeW / 2f),
            end = Offset(w * 0.68f, h - strokeW / 2f),
            strokeWidth = strokeW,
            cap = StrokeCap.Round
        )
    }
}

@Composable
fun VoiceEqualizerGlyph(
    color: Color = Color.Black,
    barWidthDp: Dp = 2.2.dp,
    spacingDp: Dp = 2.4.dp,
    heights: List<Float> = listOf(5f, 11f, 16f, 10f, 6f),
    modifier: Modifier = Modifier
) {
    Canvas(
        modifier = modifier.size(
            width = barWidthDp * heights.size + spacingDp * (heights.size - 1),
            height = (heights.maxOrNull() ?: 16f).dp
        )
    ) {
        val barW = barWidthDp.toPx()
        val gap = spacingDp.toPx()
        val maxH = size.height
        heights.forEachIndexed { idx, hDp ->
            val bh = hDp.dp.toPx()
            val left = idx * (barW + gap)
            val top = (maxH - bh) / 2f
            drawRoundRect(
                color = color,
                topLeft = Offset(left, top),
                size = Size(barW, bh),
                cornerRadius = CornerRadius(barW / 2f, barW / 2f)
            )
        }
    }
}
