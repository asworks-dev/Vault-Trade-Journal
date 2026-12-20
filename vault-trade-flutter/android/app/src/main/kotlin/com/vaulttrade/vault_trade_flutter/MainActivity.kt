package com.vaulttrade.vault_trade_flutter

import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.WindowInsets
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.math.roundToInt

class MainActivity : FlutterActivity() {
    private companion object {
        const val LINK_CHANNEL = "vt/deep_link"
        const val INSETS_CHANNEL = "vt/system_ui"
    }

    private var pendingLink: String? = null
    private var linkChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // Read the launch link before super.onCreate(), which builds the engine
        // and calls configureFlutterEngine().
        pendingLink = linkFrom(intent)
        super.onCreate(savedInstanceState)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        linkChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, LINK_CHANNEL).also { channel ->
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "getInitialLink" -> {
                        result.success(pendingLink)
                        pendingLink = null
                    }
                    else -> result.notImplemented()
                }
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, INSETS_CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                // Real window insets, in dp: the bottom menu bar uses these
                // when Flutter's own padding is smaller than the system bar.
                "systemInsets" -> result.success(currentInsets())
                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val link = linkFrom(intent)
        if (link != null) {
            if (linkChannel != null) {
                linkChannel?.invokeMethod("link", link)
            } else {
                pendingLink = link
            }
        }
    }

    /** `vaulttrade://pair?...` sync invites only. */
    private fun linkFrom(intent: Intent?): String? {
        val data = intent?.data ?: return null
        if (data.scheme != "vaulttrade" || data.host != "pair") return null
        return data.toString()
    }

    private fun currentInsets(): Map<String, Int> {
        val density = resources.displayMetrics.density.takeIf { it > 0f } ?: 1f
        fun dp(px: Int): Int = (px / density).roundToInt()
        val insets = window.decorView.rootWindowInsets
        if (insets != null) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                val bars = insets.getInsets(WindowInsets.Type.systemBars())
                val tappable = insets.getInsets(WindowInsets.Type.tappableElement())
                return mapOf(
                    "bottom" to dp(maxOf(bars.bottom, tappable.bottom)),
                    "left" to dp(bars.left),
                    "right" to dp(bars.right),
                )
            }
            @Suppress("DEPRECATION")
            return mapOf(
                "bottom" to dp(insets.systemWindowInsetBottom),
                "left" to dp(insets.systemWindowInsetLeft),
                "right" to dp(insets.systemWindowInsetRight),
            )
        }
        return mapOf("bottom" to 0, "left" to 0, "right" to 0)
    }
}
