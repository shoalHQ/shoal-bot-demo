package com.useshoal.demo.core.theme

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.sp

// Material 3 Dark tonal surface system (deep charcoal/obsidian, zero glass strokes)
val ShoalBackground = Color(0xFF0E1014)
val ShoalSurfaceLowest = Color(0xFF0A0C0F)
val ShoalDrawerBackground = Color(0xFF15181E)
val ShoalSheetBackground = Color(0xFF15181E)
val ShoalSurface = Color(0xFF1C2028)
val ShoalCardSurface = Color(0xFF1C2028)
val ShoalAssistantBubble = Color(0xFF15181E)
val ShoalUserBubble = Color(0xFF1E3A5F)
val ShoalUserBubbleText = Color(0xFFEAF1FF)
val ShoalTableSurface = Color(0xFF1C2028)
val ShoalRowSurface = Color(0xFF1C2028)
val ShoalSurfaceElevated = Color(0xFF252A34)
val ShoalSurfaceHighlight = Color(0xFF2F3542)

// Tonal chrome surface aliases
val ShoalGlassFill = Color(0xFF1C2028)
val ShoalGlassFillSolid = Color(0xFF1C2028)
val ShoalGlassPopoverFill = Color(0xFF1C2028)
val ShoalGlassControlFill = Color(0xFF252A34)
val ShoalOutline = Color(0xFF3E4554)
val ShoalGlassBorder = Color(0xFF282D38)
val ShoalBorder = Color(0xFF282D38)
val ShoalBorderStrong = Color(0xFF3E4554)

// Accents & semantic colors
val ShoalAccent = Color(0xFF8AB4F8)
val ShoalOnPrimary = Color(0xFF062E6F)
val ShoalPrimaryContainer = Color(0xFF1B3A66)
val ShoalOnPrimaryContainer = Color(0xFFD6E4FF)
val ShoalSecondaryContainer = Color(0xFF242B38)
val ShoalOnSecondaryContainer = Color(0xFFDCE3F0)
val ShoalAccentSoft = Color(0x298AB4F8)
val ShoalPinkMascot = Color(0xFFF52874)
val ShoalEmeraldMascot = Color(0xFF30D18A)
val ShoalAmberMascot = Color(0xFFFF9F0A)
val ShoalVioletMascot = Color(0xFFAF52DE)
val ShoalGreen = Color(0xFF34D399)
val ShoalHangupRed = Color(0xFFF28B82)
val ShoalOnError = Color(0xFF601410)
val ShoalErrorContainer = Color(0xFF8C1D18)
val ShoalOnErrorContainer = Color(0xFFF9DEDC)
val ShoalInlineCodeOrange = Color(0xFFF58B54)
val ShoalUserAvatarBackground = Color(0xFF1B3A66)
val ShoalUserAvatarText = Color(0xFFD6E4FF)

// Text colors
val ShoalTextPrimary = Color(0xFFEAECEF)
val ShoalTextSecondary = Color(0xFF9AA1AD)
val ShoalTextMuted = Color(0xFF6F7682)
val ShoalSuccess = ShoalGreen
val ShoalError = ShoalHangupRed

// Typography — native Android sans-serif (Roboto) everywhere; monospace strictly for code
val ShoalSans = FontFamily.SansSerif
val ShoalMono = FontFamily.Monospace

private val ShoalDarkColors = darkColorScheme(
    primary = ShoalAccent,
    onPrimary = ShoalOnPrimary,
    primaryContainer = ShoalPrimaryContainer,
    onPrimaryContainer = ShoalOnPrimaryContainer,
    secondary = ShoalAccent,
    onSecondary = ShoalOnPrimary,
    secondaryContainer = ShoalSecondaryContainer,
    onSecondaryContainer = ShoalOnSecondaryContainer,
    background = ShoalBackground,
    onBackground = ShoalTextPrimary,
    surface = ShoalBackground,
    onSurface = ShoalTextPrimary,
    surfaceVariant = ShoalSurfaceElevated,
    onSurfaceVariant = ShoalTextSecondary,
    surfaceContainerLowest = ShoalSurfaceLowest,
    surfaceContainerLow = ShoalDrawerBackground,
    surfaceContainer = ShoalSurface,
    surfaceContainerHigh = ShoalSurfaceElevated,
    surfaceContainerHighest = ShoalSurfaceHighlight,
    outline = ShoalOutline,
    outlineVariant = ShoalBorder,
    error = ShoalHangupRed,
    onError = ShoalOnError,
    errorContainer = ShoalErrorContainer,
    onErrorContainer = ShoalOnErrorContainer
)

private val ShoalTypography = Typography(
    headlineMedium = TextStyle(
        fontFamily = ShoalSans,
        fontWeight = FontWeight.Bold,
        fontSize = 22.sp,
        lineHeight = 28.sp
    ),
    headlineSmall = TextStyle(
        fontFamily = ShoalSans,
        fontWeight = FontWeight.Bold,
        fontSize = 20.sp,
        lineHeight = 26.sp
    ),
    titleMedium = TextStyle(
        fontFamily = ShoalSans,
        fontWeight = FontWeight.SemiBold,
        fontSize = 16.sp,
        lineHeight = 22.sp
    ),
    bodyLarge = TextStyle(
        fontFamily = ShoalSans,
        fontWeight = FontWeight.Normal,
        fontSize = 16.sp,
        lineHeight = 23.sp
    ),
    bodyMedium = TextStyle(
        fontFamily = ShoalSans,
        fontWeight = FontWeight.Normal,
        fontSize = 14.5.sp,
        lineHeight = 20.sp
    ),
    bodySmall = TextStyle(
        fontFamily = ShoalSans,
        fontWeight = FontWeight.Normal,
        fontSize = 12.5.sp,
        lineHeight = 17.sp
    ),
    labelLarge = TextStyle(
        fontFamily = ShoalSans,
        fontWeight = FontWeight.SemiBold,
        fontSize = 14.sp,
        lineHeight = 20.sp
    ),
    labelMedium = TextStyle(
        fontFamily = ShoalSans,
        fontWeight = FontWeight.Medium,
        fontSize = 12.sp,
        lineHeight = 16.sp
    ),
    labelSmall = TextStyle(
        fontFamily = ShoalSans,
        fontWeight = FontWeight.SemiBold,
        fontSize = 11.sp,
        lineHeight = 14.sp,
        letterSpacing = 0.5.sp
    )
)

@Composable
fun ShoalBotTheme(
    content: @Composable () -> Unit
) {
    MaterialTheme(
        colorScheme = ShoalDarkColors,
        typography = ShoalTypography,
        content = content
    )
}
