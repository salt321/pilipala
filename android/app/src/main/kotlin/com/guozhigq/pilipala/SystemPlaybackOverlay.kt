package com.guozhigq.pilipala

import android.app.Activity
import android.animation.ValueAnimator
import android.graphics.Canvas
import android.view.animation.LinearInterpolator
import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.text.TextUtils
import android.view.Gravity
import android.view.MotionEvent
import android.view.ViewConfiguration
import android.view.WindowManager
import android.widget.ImageButton
import android.widget.LinearLayout
import android.widget.TextView
import io.flutter.plugin.common.MethodChannel
import kotlin.math.abs

/** Owns presentation only; the existing Dart session owns all playback. */
class SystemPlaybackOverlay(private val activity: Activity, private val channel: MethodChannel) {
    private val manager = activity.getSystemService(Context.WINDOW_SERVICE) as WindowManager
    private var root: LinearLayout? = null
    private var title: TextView? = null
    private var previous: ImageButton? = null
    private var play: ImageButton? = null
    private var next: ImageButton? = null
    private var foreground = true
    private val params = WindowManager.LayoutParams(
        0, WindowManager.LayoutParams.WRAP_CONTENT,
        if (Build.VERSION.SDK_INT >= 26) WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        else @Suppress("DEPRECATION") WindowManager.LayoutParams.TYPE_PHONE,
        WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
        PixelFormat.TRANSLUCENT
    ).apply { gravity = Gravity.TOP or Gravity.LEFT; x = 16; y = 180 }

    init {
        channel.setMethodCallHandler { call, result ->
            try {
                when (call.method) {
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
                            show(data)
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

    fun setForeground(value: Boolean) {
        foreground = value
        if (value) hide()
    }

    private fun dp(value: Int) = (value * activity.resources.displayMetrics.density).toInt()

    private fun action(name: String) {
        if (name == "restore") {
            hide()
            activity.startActivity(Intent(activity, MainActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            })
        }
        channel.invokeMethod(name, null)
    }

    private fun button(icon: Int, label: String, command: String): ImageButton =
        ImageButton(activity).apply {
            setImageResource(icon)
            contentDescription = label
            setBackgroundColor(Color.TRANSPARENT)
            setColorFilter(Color.rgb(46, 83, 73))
            setOnClickListener { action(command) }
            layoutParams = LinearLayout.LayoutParams(dp(44), dp(48))
        }

    private fun show(data: Map<*, *>) {
        if (root == null) {
            val row = LinearLayout(activity).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
                setPadding(dp(8), dp(4), dp(4), dp(4))
                background = GradientDrawable().apply {
                    setColor(Color.rgb(239, 246, 241)); cornerRadius = dp(24).toFloat()
                }
                elevation = dp(8).toFloat()
            }
            title = LoopingTitleView(activity).apply {
                textSize = 14f; setTextColor(Color.rgb(28, 40, 34))
                setSingleLine(true); ellipsize = TextUtils.TruncateAt.END
                contentDescription = "返回播放页"
                setOnClickListener { action("restore") }
            }
            row.addView(title, LinearLayout.LayoutParams(0, dp(48), 1f))
            previous = button(android.R.drawable.ic_media_previous, "上一首", "previous")
            play = button(android.R.drawable.ic_media_pause, "暂停或继续", "toggle")
            next = button(android.R.drawable.ic_media_next, "下一首", "next")
            row.addView(previous); row.addView(play); row.addView(next)
            row.addView(button(android.R.drawable.ic_menu_close_clear_cancel, "关闭播放", "close"))
            // Only the title region handles dragging; controls cannot open the page.
            var downX = 0f; var downY = 0f; var startX = 0; var startY = 0
            var dragging = false
            val slop = ViewConfiguration.get(activity).scaledTouchSlop
            title!!.setOnTouchListener { view, event ->
                when (event.actionMasked) {
                    MotionEvent.ACTION_DOWN -> {
                        downX = event.rawX; downY = event.rawY
                        startX = params.x; startY = params.y; dragging = false
                    }
                    MotionEvent.ACTION_MOVE -> {
                        val dx = event.rawX - downX; val dy = event.rawY - downY
                        dragging = dragging || abs(dx) > slop || abs(dy) > slop
                        if (dragging) {
                            val metrics = activity.resources.displayMetrics
                            params.x = (startX + dx.toInt()).coerceIn(0, (metrics.widthPixels - params.width).coerceAtLeast(0))
                            params.y = (startY + dy.toInt()).coerceIn(0, (metrics.heightPixels - row.height - dp(32)).coerceAtLeast(0))
                            manager.updateViewLayout(row, params)
                        }
                    }
                    MotionEvent.ACTION_UP -> if (!dragging) view.performClick()
                }
                true
            }
            params.width = minOf(dp(380), activity.resources.displayMetrics.widthPixels - dp(24))
            manager.addView(row, params)
            root = row
        }
        val name = (data["title"] as? String).orEmpty().take(2048)
        if (title?.text?.toString() != name) title?.text = name
        previous?.isEnabled = data["previous"] == true
        next?.isEnabled = data["next"] == true
        previous?.alpha = if (previous?.isEnabled == true) 1f else .35f
        next?.alpha = if (next?.isEnabled == true) 1f else .35f
        play?.setImageResource(if (data["playing"] == true) android.R.drawable.ic_media_pause else android.R.drawable.ic_media_play)
    }

    private fun hide() {
        val view = root
        root = null; title = null; previous = null; play = null; next = null
        if (view?.isAttachedToWindow == true) manager.removeView(view)
    }

    fun dispose() {
        hide()
        channel.setMethodCallHandler(null)
    }
}

/** A left-to-right loop; no gesture handling or playback ownership. */
private class LoopingTitleView(context: Context) : TextView(context) {
    private var ticker: ValueAnimator? = null
    private var cycle = 0f
    private var phase = 0f
    private var currentText = ""

    override fun onDraw(canvas: Canvas) {
        val name = text.toString()
        val textWidth = paint.measureText(name)
        val available = width - paddingLeft - paddingRight
        val animate = available > 0 && textWidth > available &&
            (Build.VERSION.SDK_INT < 26 || ValueAnimator.areAnimatorsEnabled())
        if (!animate) {
            ticker?.cancel(); ticker = null; cycle = 0f; phase = 0f
            super.onDraw(canvas)
            return
        }
        val period = textWidth + 32 * resources.displayMetrics.density
        if (ticker == null || cycle != period || currentText != name) {
            ticker?.cancel()
            cycle = period; currentText = name; phase = 0f
            ticker = ValueAnimator.ofFloat(0f, 1f).apply {
                duration = (period / (30 * resources.displayMetrics.density) * 1000)
                    .toLong().coerceIn(1800L, 600000L)
                interpolator = LinearInterpolator()
                repeatCount = ValueAnimator.INFINITE
                repeatMode = ValueAnimator.RESTART
                addUpdateListener { phase = it.animatedValue as Float; invalidate() }
                start()
            }
        }
        paint.color = currentTextColor
        val save = canvas.save()
        canvas.clipRect(paddingLeft, 0, width - paddingRight, height)
        val x = paddingLeft + phase * period
        canvas.drawText(name, x, baseline.toFloat(), paint)
        canvas.drawText(name, x - period, baseline.toFloat(), paint)
        canvas.restoreToCount(save)
    }

    override fun onDetachedFromWindow() {
        ticker?.cancel(); ticker = null
        super.onDetachedFromWindow()
    }
}
