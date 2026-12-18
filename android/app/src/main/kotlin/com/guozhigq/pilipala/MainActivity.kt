package com.guozhigq.pilipala

// import io.flutter.embedding.android.FlutterActivity
import com.ryanheise.audioservice.AudioServiceActivity;
import android.os.StatFs
import android.app.Activity
import android.content.Context
import android.os.Build
import android.os.Bundle
import android.os.Process
import android.os.SystemClock
import android.util.Log
import android.view.View
import android.content.Intent
import android.provider.OpenableColumns
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executors
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: AudioServiceActivity() {
    private var systemPlaybackOverlay: SystemPlaybackOverlay? = null
    private var playlistResult: MethodChannel.Result? = null
    private val playlistReader = lazy(LazyThreadSafetyMode.NONE) {
        Executors.newSingleThreadExecutor()
    }
    private val playlistRequest = 5147

    // FlutterActivity checks the same manifest for theme, route and deep links.
    // Keep the result local to this Activity, never cache an Intent or a route.
    private val manifestData by lazy(LazyThreadSafetyMode.NONE) { super.getMetaData() }
    override fun getMetaData(): Bundle? = manifestData

    @Suppress("UNCHECKED_CAST")
    override fun <T : View?> findViewById(id: Int): T? {
        // media_kit_video uses Activity lookup to notify Flutter of new frames.
        // A transferred view keeps its original ID and engine; other IDs retain
        // the normal Activity lookup behavior.
        val transferred = systemPlaybackOverlay?.findTransferredVideoView(id)
        if (transferred != null) return transferred as T
        return super.findViewById(id)
    }

    override fun provideFlutterEngine(context: Context): FlutterEngine? {
        if (!Log.isLoggable("PiliNative", Log.DEBUG)) return super.provideFlutterEngine(context)
        val start = SystemClock.uptimeMillis()
        val engine = super.provideFlutterEngine(context)
        val end = SystemClock.uptimeMillis()
        val app = application as PiliPalaApplication
        // Process start is unavailable before API 24. The engine interval
        // includes audio_service cache lookup, plugins and Dart dispatch.
        val beforeApp = if (Build.VERSION.SDK_INT >= 24)
            app.creationStartMs - Process.getStartUptimeMillis() else -1L
        Log.d("PiliNative", "before_app_ms=$beforeApp app_ms=${app.creationEndMs - app.creationStartMs} " +
            "activity_ms=${start - app.creationEndMs} provide_ms=${end - start} " +
            "app_to_engine_ms=${end - app.creationStartMs}")
        return engine
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        (application as PiliPalaApplication)
            .registerRendererChannel(flutterEngine.dartExecutor.binaryMessenger)
        systemPlaybackOverlay = SystemPlaybackOverlay(this,
            MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pilipala/system_playback"), flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pilipala/playlist")
            .setMethodCallHandler { call, result ->
                if (call.method != "pickPilist") {
                    result.notImplemented()
                } else if (playlistResult != null) {
                    result.error("busy", "文件选择器已打开", null)
                } else {
                    playlistResult = result
                    try {
                        startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                            addCategory(Intent.CATEGORY_OPENABLE)
                            type = "*/*"
                        }, playlistRequest)
                    } catch (_: Exception) {
                        playlistResult = null
                        result.error("picker_unavailable", "无法打开文件选择器", null)
                    }
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pilipala/storage")
            .setMethodCallHandler { call, result ->
                if (call.method != "availableBytes") {
                    result.notImplemented()
                } else {
                    try {
                        result.success(StatFs(filesDir.absolutePath).availableBytes)
                    } catch (_: Exception) {
                        result.error("storage_unavailable", "Storage information unavailable", null)
                    }
                }
            }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != playlistRequest) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val callback = playlistResult ?: return
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            playlistResult = null
            callback.success(null)
            return
        }
        playlistReader.value.execute {
            try {
                val name = contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use {
                    if (it.moveToFirst()) it.getString(0) else null
                }
                require(name?.endsWith(".pilist", ignoreCase = true) == true)
                val bytes = contentResolver.openInputStream(uri)?.use { input ->
                    val output = ByteArrayOutputStream()
                    val buffer = ByteArray(8192)
                    while (true) {
                        val read = input.read(buffer)
                        if (read < 0) break
                        require(output.size() + read <= 2 * 1024 * 1024)
                        output.write(buffer, 0, read)
                    }
                    output.toByteArray()
                } ?: throw IllegalArgumentException()
                runOnUiThread {
                    if (playlistResult === callback) {
                        playlistResult = null
                        callback.success(bytes)
                    }
                }
            } catch (_: Exception) {
                runOnUiThread {
                    if (playlistResult === callback) {
                        playlistResult = null
                        callback.error("invalid_file", "请选择可读取且不超过 2 MiB 的 .pilist 文件", null)
                    }
                }
            }
        }
    }

    override fun onDestroy() {
        systemPlaybackOverlay?.dispose()
        systemPlaybackOverlay = null
        playlistResult?.error("activity_closed", "文件选择已结束", null)
        playlistResult = null
        if (playlistReader.isInitialized()) playlistReader.value.shutdownNow()
        super.onDestroy()
    }

    override fun onResume() {
        super.onResume()
        systemPlaybackOverlay?.setForeground(true)
    }

    override fun onStop() {
        super.onStop()
        systemPlaybackOverlay?.setForeground(false)
    }
}
