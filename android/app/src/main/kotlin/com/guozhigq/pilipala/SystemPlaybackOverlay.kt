package com.guozhigq.pilipala

import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.graphics.PixelFormat
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.view.Gravity
import android.view.MotionEvent
import android.view.ViewConfiguration
import android.view.WindowManager
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterTextureView
import io.flutter.embedding.android.FlutterView
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel
import kotlin.math.abs

/** Native window ownership only. All controls are the shared Flutter PlaybackBar. */
class SystemPlaybackOverlay(private val activity: Activity, private val channel: MethodChannel,
    mainEngine: FlutterEngine) {
    // Foreground lifecycle callbacks can hide the overlay before it ever opens.
    private val videoWindow = lazy(LazyThreadSafetyMode.NONE) {
        SystemVideoWindow(activity, mainEngine, channel)
    }
    private var pendingOpen: MethodChannel.Result? = null
    private val manager by lazy(LazyThreadSafetyMode.NONE) {
        activity.getSystemService(Context.WINDOW_SERVICE) as WindowManager
    }
    private var root: FlutterView? = null
    private var engine: FlutterEngine? = null
    private var viewChannel: MethodChannel? = null
    private var state: Map<*, *> = emptyMap<Any, Any>()
    private var ready = false
    private var foreground = true
    private var audioCollapsed = false
    private var audioDragging = false
    private var dockRight = false
    private val params by lazy(LazyThreadSafetyMode.NONE) {
        WindowManager.LayoutParams(
            0, 0,
            if (Build.VERSION.SDK_INT >= 26) WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            else @Suppress("DEPRECATION") WindowManager.LayoutParams.TYPE_PHONE,
            // Texture-backed Flutter rendering requires an accelerated overlay window.
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS or
                WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED,
            PixelFormat.TRANSLUCENT
        ).apply { gravity = Gravity.TOP or Gravity.LEFT; x = 16; y = 180 }
    }

    init {
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "videoReady" -> {
                        if (videoWindow.isInitialized()) videoWindow.value.reveal()
                        result.success(null)
                    }
                    "openApp" -> {
                        if (foreground) result.success(null)
                        else if (pendingOpen != null) result.error("busy", "正在返回应用", null)
                        else {
                            pendingOpen = result
                            activity.startActivity(Intent(activity, MainActivity::class.java).apply {
                                addFlags(Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                            })
                        }
                    }
                    "permission" -> result.success(hasPermission())
                    "requestPermission" -> {
                        activity.startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                            Uri.parse("package:${activity.packageName}")))
                        result.success(null)
                    }
                    "update" -> {
                        val data = call.arguments as? Map<*, *> ?: error("Invalid state")
                        val locked = (activity.getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager).isKeyguardLocked
                        if (foreground || locked || data["visible"] != true) hide()
                        else {
                            check(hasPermission())
                            require(data["id"] is String)
                            if (data["mode"] == "video") {
                                hideAudio()
                                videoWindow.value.show()
                            } else {
                                if (videoWindow.isInitialized()) videoWindow.value.hide(false)
                                show(data)
                            }
                        }
                        result.success(null)
                    }
                    "hide" -> { hide(); result.success(null) }
                    else -> result.notImplemented()
                }
            } catch (_: Exception) {
                hide()
                result.error("overlay_unavailable", "无法显示系统悬浮播放条，请检查悬浮窗权限", null)
            }
        }
    }

    private fun hasPermission() = Build.VERSION.SDK_INT < 23 || Settings.canDrawOverlays(activity)

    fun findTransferredVideoView(id: Int) =
        if (videoWindow.isInitialized()) videoWindow.value.findTransferredView(id) else null

    fun setForeground(value: Boolean) {
        foreground = value
        if (value) hide()
        if (value) { pendingOpen?.success(null); pendingOpen = null }
    }

    private fun dp(value: Int) = (value * activity.resources.displayMetrics.density).toInt()

    private fun show(data: Map<*, *>) {
        state = data.toMutableMap().apply { put("collapsed", audioCollapsed) }
        resizeAudioWindow()
        if (root == null) {
            // UI only: do not register plugins or initialize media/Hive again.
            val renderer = FlutterEngine(activity.applicationContext, null, false)
            engine = renderer
            viewChannel = MethodChannel(renderer.dartExecutor.binaryMessenger,
                "pilipala/system_playback_view").also { transport ->
                transport.setMethodCallHandler { call, result ->
                    try {
                        if (call.method == "ready") {
                            ready = true
                            result.success(state)
                        } else if (call.method == "expand") {
                            val args = call.arguments as? Map<*, *>
                            require(args?.get("id") == state["id"]) { "Stale session" }
                            setAudioCollapsed(false)
                            result.success(null)
                        } else if (call.method in setOf("previous", "next", "toggle", "close", "restore", "settings", "seek")) {
                            val args = call.arguments as? Map<*, *>
                            if (args?.get("id") != state["id"]) {
                                result.error("stale_session", "播放会话已更换", null)
                            } else {
                                if (call.method == "restore" || call.method == "settings") {
                                    activity.startActivity(Intent(activity, MainActivity::class.java).apply {
                                        addFlags(Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or Intent.FLAG_ACTIVITY_SINGLE_TOP)
                                    })
                                }
                                channel.invokeMethod(call.method, call.arguments, result)
                            }
                        } else result.notImplemented()
                    } catch (_: Exception) {
                        result.error("overlay_action_failed", "无法执行播放操作，请返回应用重试", null)
                    }
                }
            }
            val view = object : FlutterView(activity, FlutterTextureView(activity).apply { isOpaque = false }) {
                var downX = 0f; var downY = 0f
                var startX = 0; var startY = 0
                var dragging = false; var canDrag = false
                val slop = ViewConfiguration.get(activity).scaledTouchSlop

                override fun onTouchEvent(event: MotionEvent): Boolean {
                    when (event.actionMasked) {
                        MotionEvent.ACTION_DOWN -> {
                            downX = event.rawX; downY = event.rawY
                            startX = params.x; startY = params.y
                            dragging = false
                            audioDragging = false
                            // The progress slider retains its horizontal gesture.
                            canDrag = audioCollapsed || event.y < dp(52)
                        }
                        MotionEvent.ACTION_MOVE -> {
                            val dx = event.rawX - downX; val dy = event.rawY - downY
                            if (canDrag && !dragging && (abs(dx) > slop || abs(dy) > slop)) {
                                dragging = true
                                audioDragging = true
                                val cancel = MotionEvent.obtain(event)
                                cancel.action = MotionEvent.ACTION_CANCEL
                                super.onTouchEvent(cancel)
                                cancel.recycle()
                            }
                            if (dragging) {
                                val nextX = startX + dx.toInt()
                                val nextY = startY + dy.toInt()
                                moveWindow(nextX, nextY, keepInside = false)
                                return true
                            }
                        }
                        MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                            if (dragging) {
                                dragging = false
                                audioDragging = false
                                val metrics = activity.resources.displayMetrics
                                val outside = params.x < 0 || params.y < 0 ||
                                    params.x + params.width > metrics.widthPixels ||
                                    params.y + params.height > metrics.heightPixels
                                // Crossing an edge is reversible until the user releases the drag.
                                if (event.actionMasked == MotionEvent.ACTION_UP && outside) {
                                    dockRight = params.x + params.width / 2 > metrics.widthPixels / 2
                                    setAudioCollapsed(true)
                                } else {
                                    moveWindow(params.x, params.y)
                                }
                                return true
                            }
                        }
                    }
                    return super.onTouchEvent(event)
                }
            }
            root = view
            view.attachToFlutterEngine(renderer)
            manager.addView(view, params)
            renderer.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint(
                FlutterInjector.instance().flutterLoader().findAppBundlePath(), "systemPlaybackMain"))
            renderer.lifecycleChannel.appIsResumed()
        } else {
            moveWindow(params.x, params.y, keepInside = !audioDragging)
            if (ready) viewChannel?.invokeMethod("state", state)
        }
    }

    private fun resizeAudioWindow() {
        params.width = if (audioCollapsed) dp(56)
            else minOf(dp(448), activity.resources.displayMetrics.widthPixels - dp(16))
        params.height = dp(if (audioCollapsed || state["live"] == true) 56 else 88)
    }

    private fun setAudioCollapsed(value: Boolean) {
        val centerY = params.y + params.height / 2
        audioCollapsed = value
        state = state.toMutableMap().apply { put("collapsed", value) }
        resizeAudioWindow()
        val x = if (dockRight) activity.resources.displayMetrics.widthPixels - params.width else 0
        moveWindow(x, centerY - params.height / 2)
        if (ready) viewChannel?.invokeMethod("state", state)
    }

    private fun moveWindow(x: Int, y: Int, keepInside: Boolean = true) {
        val view = root ?: return
        val metrics = activity.resources.displayMetrics
        params.x = if (keepInside) x.coerceIn(0, (metrics.widthPixels - params.width).coerceAtLeast(0)) else x
        params.y = if (keepInside) y.coerceIn(0, (metrics.heightPixels - params.height).coerceAtLeast(0)) else y
        if (view.isAttachedToWindow) manager.updateViewLayout(view, params)
    }

    private fun hide() {
        if (videoWindow.isInitialized()) videoWindow.value.hide(foreground)
        hideAudio()
    }

    private fun hideAudio() {
        ready = false
        val view = root
        root = null
        viewChannel?.setMethodCallHandler(null)
        viewChannel = null
        if (view?.isAttachedToWindow == true) manager.removeView(view)
        view?.detachFromFlutterEngine()
        engine?.lifecycleChannel?.appIsDetached()
        engine?.destroy()
        engine = null
        state = emptyMap<Any, Any>()
        audioCollapsed = false
        audioDragging = false
    }

    fun dispose() {
        pendingOpen?.error("activity_closed", "应用窗口已关闭", null)
        pendingOpen = null
        hide()
        channel.setMethodCallHandler(null)
    }
}
