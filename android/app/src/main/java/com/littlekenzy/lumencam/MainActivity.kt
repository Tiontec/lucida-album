package com.littlekenzy.lumencam

import com.littlekenzy.lumencam.designsystem.glass.*
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.littlekenzy.lumencam.designsystem.theme.LumenTheme
import com.littlekenzy.lumencam.domain.model.AppSettings
import com.littlekenzy.lumencam.domain.model.ThemeMode
import com.littlekenzy.lumencam.domain.repository.SettingsRepository
import com.littlekenzy.lumencam.feature.livetovideo.data.LiveToVideoSessionBridge
import com.littlekenzy.lumencam.feature.lutstudio.domain.LutStudioSessionBridge
import com.littlekenzy.lumencam.ui.navigation.LumenNavHost
import dagger.hilt.android.AndroidEntryPoint
import javax.inject.Inject

@AndroidEntryPoint
class MainActivity : ComponentActivity() {

    @Inject lateinit var settingsRepository: SettingsRepository
    @Inject lateinit var liveToVideoBridge: LiveToVideoSessionBridge
    @Inject lateinit var lutStudioBridge: LutStudioSessionBridge

    private val incomingEditUri = mutableStateOf<String?>(null)
    private val incomingLiveToVideoTrigger = mutableStateOf(0)
    private val incomingLutStudioTrigger = mutableStateOf(0)

    override fun onCreate(savedInstanceState: Bundle?) {
        // Edge-to-edge: content draws behind status/navigation bars and display cutouts;
        // every screen applies WindowInsets explicitly.
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.auto(android.graphics.Color.TRANSPARENT, android.graphics.Color.TRANSPARENT),
            navigationBarStyle = SystemBarStyle.auto(android.graphics.Color.TRANSPARENT, android.graphics.Color.TRANSPARENT),
        )
        super.onCreate(savedInstanceState)
        if (savedInstanceState == null) handleIncomingIntent(intent)

        setContent {
            val settings by settingsRepository.settings.collectAsStateWithLifecycle(initialValue = AppSettings())
            val dark = when (settings.themeMode) {
                ThemeMode.SYSTEM -> isSystemInDarkTheme()
                ThemeMode.DARK -> true
                ThemeMode.LIGHT -> false
            }
            LumenTheme(
                darkTheme = dark,
                glassOpacity = settings.glassOpacity,
                glassReflectivity = settings.glassReflectivity,
            ) {
                GlassHost(dark) {
                    LumenNavHost(
                        onExit = { finish() },
                        incomingEditUri = incomingEditUri.value,
                        onIncomingEditConsumed = { incomingEditUri.value = null },
                        incomingLiveToVideoTrigger = incomingLiveToVideoTrigger.value,
                        onIncomingLiveToVideoConsumed = { incomingLiveToVideoTrigger.value = 0 },
                        incomingLutStudioTrigger = incomingLutStudioTrigger.value,
                        onIncomingLutStudioConsumed = { incomingLutStudioTrigger.value = 0 },
                        liveToVideoBridge = liveToVideoBridge,
                    )
                    }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleIncomingIntent(intent)
    }

    private fun handleIncomingIntent(intent: Intent?) {
        if (intent == null) return
        when (intent.action) {
            Intent.ACTION_SEND_MULTIPLE -> {
                val uris: List<Uri> = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java).orEmpty()
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM).orEmpty()
                }
                if (uris.isNotEmpty() && uris.all { it.scheme == "content" }) {
                    liveToVideoBridge.stage(
                        LiveToVideoSessionBridge.LaunchPayload(
                            uris = uris.map { it.toString() },
                            titleHint = "分享的实况视频",
                        ),
                    )
                    incomingLiveToVideoTrigger.value++
                }
            }
            Intent.ACTION_SEND -> {
                val sharedText = intent.getStringExtra(Intent.EXTRA_TEXT)?.trim()
                val uri = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
                } else {
                    @Suppress("DEPRECATION")
                    intent.getParcelableExtra(Intent.EXTRA_STREAM)
                }
                if (uri == null && !sharedText.isNullOrBlank() && (sharedText.startsWith("https://") || sharedText.contains("github.com"))) {
                    lutStudioBridge.stageImport(emptyList(), pastedUrl = sharedText, initialTab = "IMPORTER")
                    incomingLutStudioTrigger.value++
                    return
                }
                if (uri?.scheme != "content") return
                val mime = intent.type.orEmpty().lowercase()
                val uriStr = uri.toString().lowercase()
                val looksLikeLut = mime == "application/zip" || mime == "application/octet-stream" ||
                    mime == "text/plain" || uriStr.endsWith(".cube") || uriStr.endsWith(".3dl") ||
                    uriStr.endsWith(".lmlut") || uriStr.endsWith(".csp") || uriStr.endsWith(".look") || uriStr.endsWith(".zip")
                when {
                    looksLikeLut -> {
                        lutStudioBridge.stageImport(listOf(uri.toString()), initialTab = "IMPORTER")
                        incomingLutStudioTrigger.value++
                    }
                    mime.startsWith("video/") -> {
                        liveToVideoBridge.stage(
                            LiveToVideoSessionBridge.LaunchPayload(
                                uris = listOf(uri.toString()),
                                titleHint = "分享的视频",
                            ),
                        )
                        incomingLiveToVideoTrigger.value++
                    }
                    else -> incomingEditUri.value = uri.toString()
                }
            }
            Intent.ACTION_VIEW -> {
                val dataUri = intent.data?.takeIf { it.scheme == "content" } ?: return
                lutStudioBridge.stageImport(listOf(dataUri.toString()), initialTab = "IMPORTER")
                incomingLutStudioTrigger.value++
            }
            Intent.ACTION_EDIT -> {
                intent.data?.takeIf { it.scheme == "content" }?.let { incomingEditUri.value = it.toString() }
            }
        }
    }
}
