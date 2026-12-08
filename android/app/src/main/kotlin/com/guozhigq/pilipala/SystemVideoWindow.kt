package com.guozhigq.pilipala

import android.app.Activity
import android.graphics.PixelFormat
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.widget.Toast
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.view.ViewConfiguration
import android.view.WindowManager
import io.flutter.embedding.android.FlutterView
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.math.abs
import kotlin.math.hypot

/** Moves the existing Flutter surface; the player and its texture never change engine. */
class SystemVideoWindow(private val activity: Activity,
    private val engine: FlutterEngine, private val channel: MethodChannel) {
    private val manager = activity.getSystemService(Activity.WINDOW_SERVICE) as WindowManager
    private var view: FlutterView? = null
    private var parent: ViewGroup? = null
    private var index = 0
    private var originalParams: ViewGroup.LayoutParams? = null
    private var addedToWindow = false
    private val handler = Handler(Looper.getMainLooper())
    private val frameTimeout = Runnable {
        if (view != null && view?.alpha == 0f) {
            hide(false)
            channel.invokeMethod("videoFailed", null)
            Toast.makeText(activity, "系统视频小窗未能显示，请返回播放页重试", Toast.LENGTH_LONG).show()
        }
    }
    private val params = WindowManager.LayoutParams(0, 0,
        if (Build.VERSION.SDK_INT >= 26) WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        else @Suppress("DEPRECATION") WindowManager.LayoutParams.TYPE_PHONE,
        WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED or
            WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
        PixelFormat.TRANSLUCENT).apply { gravity = Gravity.TOP or Gravity.LEFT; x = 16; y = 180 }

    private fun dp(value: Int) = (value * activity.resources.displayMetrics.density).toInt()

    // The media plugin resolves this ID for every decoded frame. Keep the same
    // engine/texture reachable while the view is temporarily outside Activity.
    fun findTransferredView(id: Int): FlutterView? = view?.takeIf { it.id == id }

    private fun findFlutterView(node: View): FlutterView? {
        if (node is FlutterView) return node
        if (node is ViewGroup) for (i in 0 until node.childCount) {
            findFlutterView(node.getChildAt(i))?.let { return it }
        }
        return null
    }

    fun show() {
        if (view != null) return
        val flutter = findFlutterView(activity.window.decorView) ?: error("Flutter view unavailable")
        val owner = flutter.parent as? ViewGroup ?: error("Flutter parent unavailable")
        parent = owner; index = owner.indexOfChild(flutter); originalParams = flutter.layoutParams
        view = flutter
        params.width = dp(300)
        constrain()
        flutter.alpha = 0f
        owner.removeView(flutter)
        // FlutterActivity hides its surface in onStop; the system window must reveal it.
        flutter.visibility = View.VISIBLE
        manager.addView(flutter, params)
        addedToWindow = true
        installGestures(flutter)
        channel.invokeMethod("videoPresentation", mapOf("visible" to true, "foreground" to false))
        engine.lifecycleChannel.appIsResumed()
        handler.postDelayed(frameTimeout, 5000)
    }

    fun reveal() {
        handler.removeCallbacks(frameTimeout)
        view?.alpha = 1f
    }

    private fun constrain(keepInside: Boolean = true) {
        val metrics = activity.resources.displayMetrics
        val maxWidth = minOf(metrics.widthPixels - dp(16),
            ((metrics.heightPixels - dp(32)) * 16 / 9)).coerceAtLeast(1)
        params.width = params.width.coerceIn(minOf(dp(200), maxWidth), maxWidth)
        params.height = params.width * 9 / 16
        if (keepInside) {
            params.x = params.x.coerceIn(0, (metrics.widthPixels - params.width).coerceAtLeast(0))
            params.y = params.y.coerceIn(0, (metrics.heightPixels - params.height - dp(24)).coerceAtLeast(0))
        }
    }

    private fun installGestures(flutter: FlutterView) {
        var x = 0f; var y = 0f; var originX = 0; var originY = 0
        var pinch = 0.0; var width = 0; var dragging = false
        val slop = ViewConfiguration.get(activity).scaledTouchSlop
        flutter.setOnTouchListener { _, event ->
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    x = event.rawX; y = event.rawY
                    originX = params.x; originY = params.y; dragging = false; pinch = 0.0
                }
                MotionEvent.ACTION_POINTER_DOWN -> {
                    if (event.pointerCount == 2) {
                        pinch = hypot((event.getX(1) - event.getX(0)).toDouble(),
                            (event.getY(1) - event.getY(0)).toDouble())
                        width = params.width
                    }
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = event.rawX - x; val dy = event.rawY - y
                    if (!dragging && (event.pointerCount > 1 || abs(dx) > slop || abs(dy) > slop)) {
                        dragging = true
                        val cancel = MotionEvent.obtain(event)
                        cancel.action = MotionEvent.ACTION_CANCEL
                        flutter.onTouchEvent(cancel); cancel.recycle()
                    }
                    if (dragging) {
                        if (event.pointerCount == 2 && pinch > 0) {
                            val distance = hypot((event.getX(1) - event.getX(0)).toDouble(),
                                (event.getY(1) - event.getY(0)).toDouble())
                            params.width = (width * distance / pinch).toInt()
                        } else {
                            params.x = originX + dx.toInt(); params.y = originY + dy.toInt()
                        }
                        // Keep size protection, but let the window follow the finger beyond edges.
                        constrain(keepInside = false)
                        manager.updateViewLayout(flutter, params)
                        return@setOnTouchListener true
                    }
                }
                MotionEvent.ACTION_POINTER_UP -> {
                    val remaining = if (event.actionIndex == 0) 1 else 0
                    x = event.rawX + event.getX(remaining) - event.getX(0)
                    y = event.rawY + event.getY(remaining) - event.getY(0)
                    originX = params.x; originY = params.y; pinch = 0.0
                }
                MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                    if (dragging) {
                        dragging = false
                        constrain()
                        manager.updateViewLayout(flutter, params)
                        return@setOnTouchListener true
                    }
                }
            }
            dragging
        }
    }

    fun hide(foreground: Boolean) {
        handler.removeCallbacks(frameTimeout)
        val flutter = view ?: return
        view = null
        flutter.setOnTouchListener(null)
        if (addedToWindow) manager.removeViewImmediate(flutter)
        addedToWindow = false
        val owner = parent
        if (owner != null) owner.addView(flutter, index.coerceAtMost(owner.childCount), originalParams)
        flutter.alpha = 1f
        flutter.visibility = if (foreground) View.VISIBLE else View.GONE
        parent = null; originalParams = null
        channel.invokeMethod("videoPresentation", mapOf("visible" to false, "foreground" to foreground))
        if (foreground) engine.lifecycleChannel.appIsResumed()
        else engine.lifecycleChannel.appIsPaused()
    }
}
