package mn.zoomies.zoomies

import android.Manifest
import android.animation.ValueAnimator
import android.app.Activity
import android.app.KeyguardManager
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.RippleDrawable
import android.content.res.ColorStateList
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.Ringtone
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.os.VibrationEffect
import android.os.Vibrator
import android.text.TextUtils
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.WindowManager
import android.view.animation.LinearInterpolator
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextView
import java.lang.ref.WeakReference
import kotlin.concurrent.thread

/**
 * Somebody is calling and the app is not on the screen: the whole screen rings, over the lock screen too. Looks like the app's own
 * call page (lib/screens/call_screen.dart), but is there at once: the app itself takes seconds to start.
 * Notices.call opens it. It takes over from the notification: that one goes, and this rings in its place.
 */
class CallActivity : Activity() {
    private var d = Bundle()
    private val id get() = d.getString("call") ?: ""
    private val video get() = d.getString("body")?.contains("Видео") == true
    private val hand = Handler(Looper.getMainLooper())
    private var done = false
    private var rung = false // it was seen, and rang
    private var born = 0L
    private var tone: Ringtone? = null
    private var shaker: Vibrator? = null
    private lateinit var state: TextView
    private lateinit var buttons: View
    private lateinit var waves: Waves

    override fun onCreate(saved: Bundle?) {
        super.onCreate(saved)
        if (Build.VERSION.SDK_INT >= 27) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON)
        }
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        begin(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.getStringExtra("call") == id && !done) return
        hush()
        waving(false)
        hand.removeCallbacksAndMessages(null)
        begin(intent)
    }

    private fun begin(i: Intent) {
        d = i.extras ?: Bundle()
        now = WeakReference(this)
        done = false
        rung = false
        born = SystemClock.elapsedRealtime()
        val left = d.getLong("until") - System.currentTimeMillis()
        if (id.isEmpty() || left <= 0 || over.contains(id)) return leave()
        draw()
        hand.postDelayed({ close("Аваагүй дуудлага") }, minOf(left, Notices.RINGS))
    }

    override fun onWindowFocusChanged(has: Boolean) {
        super.onWindowFocusChanged(has)
        if (!has || done) return
        Notices.clear(this, "call-$id") // from here on this screen is the call's notice
        if (!rung) ring()
        rung = true
    }

    /** the screen was switched off, or the person went elsewhere: it stops ringing, and a quiet notification leads back */
    override fun onStop() {
        super.onStop()
        if (done) return leave()
        if (!rung || SystemClock.elapsedRealtime() - born < 2000) return // some phones stop and start it again as the screen lights up
        hush()
        Notices.quietCall(this, d)
    }

    override fun onDestroy() {
        hush()
        waving(false)
        hand.removeCallbacksAndMessages(null)
        if (now?.get() === this) now = null
        super.onDestroy()
    }

    @Deprecated("only the two buttons end a call")
    override fun onBackPressed() {
        moveTaskToBack(true) // still ringing: onStop leaves the quiet notification
    }

    /* ---------- the two buttons ---------- */
    private fun decline() {
        if (done) return
        sendBroadcast(Notices.no(this, d))
        close("Дуудлагаас татгалзлаа")
    }

    private fun answer() {
        if (done) return
        hush()
        val lock = getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
        val need = listOf(Manifest.permission.RECORD_AUDIO) + if (video) listOf(Manifest.permission.CAMERA) else emptyList()
        // Android's own question about the microphone cannot be seen over the lock screen: unlock first, this once
        if (Build.VERSION.SDK_INT >= 26 && lock.isKeyguardLocked && need.any { checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }) {
            lock.requestDismissKeyguard(this, object : KeyguardManager.KeyguardDismissCallback() {
                override fun onDismissSucceeded() = go()
            })
        } else go()
    }

    private fun go() {
        if (done) return
        done = true
        over.add(id)
        Notices.clear(this, "call-$id")
        state.text = "Холбогдож байна…"
        buttons.visibility = View.INVISIBLE
        MainActivity.overLock(true)
        startActivity(Notices.app(this, "./#answer=$id"))
        hand.removeCallbacksAndMessages(null)
        hand.postDelayed({ leave() }, 4000) // onStop is sooner: when the app has come in front
    }

    private fun close(text: String) {
        if (done) return
        done = true
        over.add(id)
        hush()
        Notices.clear(this, "call-$id")
        state.text = text
        buttons.visibility = View.INVISIBLE
        waving(false)
        hand.removeCallbacksAndMessages(null)
        hand.postDelayed({ leave() }, 1100)
    }

    private fun leave() {
        done = true
        if (!isFinishing) finishAndRemoveTask()
    }

    /* ---------- sound ---------- */
    private fun ring() {
        val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val how = AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()
        var sound: Uri? = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
        var shake = audio.ringerMode != AudioManager.RINGER_MODE_SILENT
        if (Build.VERSION.SDK_INT >= 26) { // what the person chose for calls in the phone's settings
            val c = (getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).getNotificationChannel("calls")
            if (c != null) {
                sound = if (c.importance >= NotificationManager.IMPORTANCE_DEFAULT) c.sound else null
                shake = shake && c.importance >= NotificationManager.IMPORTANCE_DEFAULT && c.shouldVibrate()
            }
        }
        try {
            if (sound != null) tone = RingtoneManager.getRingtone(applicationContext, sound)?.apply {
                audioAttributes = how
                play()
            }
            if (tone != null) again()
        } catch (_: Exception) {
        }
        if (shake) try {
            @Suppress("DEPRECATION")
            val v = getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
            val beat = longArrayOf(0, 600, 400, 600, 400, 600, 1200)
            @Suppress("DEPRECATION")
            if (Build.VERSION.SDK_INT >= 26) v.vibrate(VibrationEffect.createWaveform(beat, 0), how) else v.vibrate(beat, 0, how)
            shaker = v
        } catch (_: Exception) {
        }
    }

    /** a ringtone that is over begins again */
    private fun again() {
        hand.postDelayed({
            val t = tone ?: return@postDelayed
            try {
                if (!t.isPlaying) t.play()
            } catch (_: Exception) {
            }
            again()
        }, 700)
    }

    private fun hush() {
        try {
            tone?.stop()
            shaker?.cancel()
        } catch (_: Exception) {
        }
        tone = null
        shaker = null
    }

    /* ---------- how it looks ---------- */
    private fun dp(v: Float) = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, resources.displayMetrics).toInt()

    private fun text(t: String, size: Float, bold: Boolean, colour: Int = Color.WHITE) = TextView(this).apply {
        text = t
        setTextColor(colour)
        setTextSize(TypedValue.COMPLEX_UNIT_SP, size)
        typeface = if (bold) Typeface.create("sans-serif-medium", Typeface.BOLD) else Typeface.create("sans-serif-medium", Typeface.NORMAL)
        gravity = Gravity.CENTER
        maxLines = 1
        ellipsize = TextUtils.TruncateAt.END
    }

    private fun button(icon: Int, label: String, colour: Int, tap: () -> Unit) = LinearLayout(this).apply {
        orientation = LinearLayout.VERTICAL
        gravity = Gravity.CENTER_HORIZONTAL
        addView(ImageView(context).apply {
            background = RippleDrawable(ColorStateList.valueOf(0x40FFFFFF), GradientDrawable().apply { shape = GradientDrawable.OVAL; setColor(colour) }, null)
            scaleType = ImageView.ScaleType.CENTER
            setImageResource(icon)
            contentDescription = label
            setOnClickListener { tap() }
        }, LinearLayout.LayoutParams(dp(72f), dp(72f)))
        addView(text(label, 12f, false, 0xE6FFFFFF.toInt()).apply { importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO }, LinearLayout.LayoutParams(dp(110f), WRAP_CONTENT).apply { topMargin = dp(8f) })
    }

    private fun draw() {
        val name = d.getString("title") ?: "Zoomies"
        val root = FrameLayout(this)
        root.background = GradientDrawable(GradientDrawable.Orientation.TOP_BOTTOM, intArrayOf(0xFF6459E2.toInt(), 0xFF3A3298.toInt(), 0xFF1C1850.toInt()))

        val who = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL; gravity = Gravity.CENTER_HORIZONTAL }
        waves = Waves(this)
        val photo = ImageView(this).apply {
            background = GradientDrawable().apply { shape = GradientDrawable.OVAL; setColor(0x40FFFFFF) }
            val p = dp(5f)
            setPadding(p, p, p, p)
        }
        who.addView(FrameLayout(this).apply {
            addView(waves, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
            addView(photo, FrameLayout.LayoutParams(dp(128f), dp(128f), Gravity.CENTER))
        }, LinearLayout.LayoutParams(dp(190f), dp(190f)))
        who.addView(text(name, 26f, true), LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(14f) })
        state = text(if (video) "Видео дуудлага ирж байна" else "Дуудлага ирж байна", 15f, true)
        who.addView(state, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply { topMargin = dp(8f) })
        root.addView(who, FrameLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT, Gravity.TOP))

        buttons = LinearLayout(this).apply {
            gravity = Gravity.CENTER
            addView(button(R.drawable.ic_hangup, "Татгалзах", 0xFFE5402A.toInt()) { decline() })
            addView(View(context), LinearLayout.LayoutParams(dp(30f), 1))
            addView(button(if (video) R.drawable.ic_video else R.drawable.ic_call, "Авах", 0xFF2FB457.toInt()) { answer() })
        }
        root.addView(buttons, FrameLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT, Gravity.BOTTOM))

        fun place(top: Int, bottom: Int) {
            val short = resources.displayMetrics.heightPixels
            who.setPadding(dp(24f), top + maxOf(dp(20f), (short * .11f).toInt()).let { if (short < dp(480f)) dp(4f) else it }, dp(24f), 0)
            buttons.setPadding(0, 0, 0, bottom + dp(if (short < dp(480f)) 12f else 44f))
        }
        place(0, 0)
        @Suppress("DEPRECATION")
        root.setOnApplyWindowInsetsListener { _, i ->
            place(i.systemWindowInsetTop, i.systemWindowInsetBottom)
            i
        }
        setContentView(root)
        if (Build.VERSION.SDK_INT < 35) { // newer ones draw behind the bars by themselves
            @Suppress("DEPRECATION")
            root.systemUiVisibility = View.SYSTEM_UI_FLAG_LAYOUT_STABLE or View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN or View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
            @Suppress("DEPRECATION")
            window.statusBarColor = Color.TRANSPARENT
            @Suppress("DEPRECATION")
            window.navigationBarColor = Color.TRANSPARENT
        }
        waving(true)

        // the photo is mostly on the phone already, from the notification; otherwise the letter, and the photo when it comes
        val pic = d.getString("pic")
        val side = dp(118f)
        photo.setImageBitmap(Notices.face(this, pic, name, side, 0))
        val of = id
        if (pic != null) thread {
            val b = Notices.face(applicationContext, pic, name, side, 6000)
            hand.post { if (id == of && !isFinishing) photo.setImageBitmap(b) }
        }
    }

    private fun waving(yes: Boolean) {
        if (this::waves.isInitialized) waves.run(yes)
    }

    /** rings that spread from the photo, as in the app */
    private class Waves(c: Context) : View(c) {
        private val ink = Paint(Paint.ANTI_ALIAS_FLAG)
        private var t = 0f
        private val turn = ValueAnimator.ofFloat(0f, 1f).apply {
            duration = 1900
            repeatCount = ValueAnimator.INFINITE
            interpolator = LinearInterpolator()
            addUpdateListener {
                t = it.animatedValue as Float
                invalidate()
            }
        }

        fun run(yes: Boolean) {
            if (yes) turn.start() else turn.cancel()
            visibility = if (yes) VISIBLE else INVISIBLE
        }

        override fun onDraw(k: Canvas) {
            val u = width / 190f
            for (at in floatArrayOf(0f, .5f)) {
                val p = (t + at) % 1
                ink.color = Color.argb((51 * (1 - p)).toInt(), 255, 255, 255)
                k.drawCircle(width / 2f, height / 2f, (62 + 33 * p) * u, ink)
            }
        }
    }

    companion object {
        private var now: WeakReference<CallActivity>? = null // main thread only
        private val over = mutableSetOf<String>() // calls answered or declined here: a late notice must not ring again

        /** Таслах was tapped on the notification */
        fun declined(call: String) {
            over.add(call)
            val a = now?.get() ?: return
            if (a.id == call && !a.done) {
                a.hush()
                a.leave()
            }
        }

        /** the call is over, or the app itself shows it now; null: whichever call it is */
        fun end(call: String?) = Handler(Looper.getMainLooper()).post {
            val a = now?.get() ?: return@post
            if (call == null) {
                if (!a.done) {
                    a.hush()
                    a.leave()
                }
            } else if (a.id == call) a.close("Аваагүй дуудлага")
        }
    }
}
