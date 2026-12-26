package com.useshoal.demo

import android.graphics.Color
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import com.useshoal.demo.core.theme.ShoalBotTheme
import com.useshoal.demo.navigation.ShoalBotNavHost

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.dark(Color.TRANSPARENT),
            navigationBarStyle = SystemBarStyle.dark(Color.TRANSPARENT)
        )
        val config = (application as ShoalBotApplication).appConfig
        setContent {
            ShoalBotTheme {
                ShoalBotNavHost(config = config)
            }
        }
    }
}
