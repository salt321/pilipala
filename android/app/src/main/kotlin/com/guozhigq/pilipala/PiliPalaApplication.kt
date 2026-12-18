package com.guozhigq.pilipala

import android.app.Application
import android.os.SystemClock
import android.util.Log
import io.flutter.FlutterInjector
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec

class PiliPalaApplication : Application() {
    internal var creationStartMs = 0L
        private set
    internal var creationEndMs = 0L
        private set
    private val preferences by lazy { getSharedPreferences("rendering", MODE_PRIVATE) }
    private val modes = setOf("auto", "impeller", "skia")
    private var startupMode = "auto"

    override fun onCreate() {
        creationStartMs = SystemClock.uptimeMillis()
        super.onCreate()
        try {
            configureRenderer()
        } finally {
            creationEndMs = SystemClock.uptimeMillis()
        }
    }

    private fun configureRenderer() {
        // audio_service may create the first engine before the Activity.
        // Auto must leave the SDK defaults and initialization order untouched.
        val mode = try {
            savedMode()
        } catch (e: RuntimeException) {
            Log.w("PiliRenderer", "Cannot read renderer preference; using auto")
            return
        }
        if (mode == "auto") return
        val loader = FlutterInjector.instance().flutterLoader()
        if (loader.initialized()) {
            Log.w("PiliRenderer", "Engine already initialized; cannot apply preference")
            return
        }
        loader.startInitialization(this)
        loader.ensureInitializationComplete(this, arrayOf("--enable-impeller=${mode == "impeller"}"))
        startupMode = mode
    }

    private fun savedMode(): String =
        (preferences.all["mode"] as? String)?.takeIf { it in modes } ?: "auto"

    fun registerRendererChannel(messenger: BinaryMessenger) {
        // Serialize reads and durable writes off the UI thread. The handler
        // belongs to the engine and retains no Activity across recreation.
        MethodChannel(messenger, "pilipala/renderer", StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue()).setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "get" -> result.success(mapOf("saved" to savedMode(), "startup" to startupMode))
                    "set" -> {
                        val mode = call.arguments as? String
                        when {
                            mode == null || mode !in modes ->
                                result.error("invalid_mode", "Invalid renderer", null)
                            !preferences.edit().putString("mode", mode).commit() ->
                                result.error("write_failed", "Renderer not saved", null)
                            else -> result.success(null)
                        }
                    }
                    else -> result.notImplemented()
                }
            } catch (e: RuntimeException) {
                result.error("storage_error", "Renderer preferences unavailable", null)
            }
        }
    }
}
