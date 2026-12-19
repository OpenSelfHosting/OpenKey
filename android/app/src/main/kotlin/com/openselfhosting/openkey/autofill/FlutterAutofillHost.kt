package com.openselfhosting.openkey.autofill

import android.content.Context
import android.os.Handler
import android.os.Looper
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugins.GeneratedPluginRegistrant
import io.flutter.plugin.common.MethodChannel

/**
 * Unlocks the vault for Autofill without bringing [com.openselfhosting.openkey.MainActivity]
 * to the foreground.
 *
 * Reuses the running app engine when it exists so the encrypted database is not
 * opened twice. Otherwise starts a headless engine.
 */
object FlutterAutofillHost {
    private const val CHANNEL = AutofillNativeChannel.CHANNEL
    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile
    var engine: FlutterEngine? = null

    @Volatile
    private var headless: FlutterEngine? = null

    fun unlock(context: Context, onDone: (Boolean) -> Unit) {
        val existing = engine
        if (existing != null) {
            invokeUnlock(existing, attempt = 0, onDone = onDone)
            return
        }
        startHeadless(context.applicationContext, onDone)
    }

    fun releaseHeadless() {
        headless?.destroy()
        headless = null
    }

    private fun startHeadless(context: Context, onDone: (Boolean) -> Unit) {
        try {
            val loader = FlutterInjector.instance().flutterLoader()
            loader.startInitialization(context)
            loader.ensureInitializationComplete(context, null)
            val flutterEngine = FlutterEngine(context)
            GeneratedPluginRegistrant.registerWith(flutterEngine)
            AutofillNativeChannel.attach(flutterEngine, context)
            flutterEngine.dartExecutor.executeDartEntrypoint(
                DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "autofillUnlockMain"),
            )
            headless = flutterEngine
            invokeUnlock(flutterEngine, attempt = 0, onDone = onDone)
        } catch (_: Exception) {
            onDone(false)
        }
    }

    private fun invokeUnlock(
        flutterEngine: FlutterEngine,
        attempt: Int,
        onDone: (Boolean) -> Unit,
    ) {
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).invokeMethod(
            "unlockVaultForAutofill",
            null,
            object : MethodChannel.Result {
                override fun success(result: Any?) {
                    onDone(result == true)
                }

                override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
                    onDone(false)
                }

                override fun notImplemented() {
                    if (attempt < 25) {
                        mainHandler.postDelayed(
                            { invokeUnlock(flutterEngine, attempt + 1, onDone) },
                            120,
                        )
                    } else {
                        onDone(false)
                    }
                }
            },
        )
    }
}
