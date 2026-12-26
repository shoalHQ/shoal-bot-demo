package com.useshoal.demo

import android.app.Application
import com.useshoal.demo.core.config.AppConfig

class ShoalBotApplication : Application() {
    val appConfig: AppConfig by lazy { AppConfig.fromBuildConfig() }
}
