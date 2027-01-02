package mn.zoomies.zoomies

import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import java.lang.ref.WeakReference

class MainActivity : FlutterActivity() {
    private var push: Push? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        now = WeakReference(this)
        if (pass) overLock(true)
        super.onCreate(savedInstanceState)
    }

    override fun onDestroy() {
        if (now?.get() === this) now = null
        super.onDestroy()
    }

    private fun lockScreen(under: Boolean) {
        if (Build.VERSION.SDK_INT >= 27) setShowWhenLocked(under)
        else {
            @Suppress("DEPRECATION")
            val f = WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED
            if (under) window.addFlags(f) else window.clearFlags(f)
        }
    }

    // A call answered on a locked phone is talked on without unlocking it: for that call only, and only after CallActivity says so.
    // Nothing else of the app may be seen over the lock screen, so it ends with the call, or if the call does not come about
    companion object {
        private var now: WeakReference<MainActivity>? = null
        private var pass = false
        private val hand = Handler(Looper.getMainLooper())
        private val shut = Runnable { overLock(false) }

        fun overLock(yes: Boolean) {
            hand.removeCallbacks(shut)
            val a = now?.get()
            if (!yes) {
                pass = false
                a?.lockScreen(false)
                return
            }
            val c = a ?: run {
                pass = true // it is only starting: onCreate comes back here
                hand.postDelayed(shut, 30000)
                return
            }
            pass = false
            if (!(c.getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager).isKeyguardLocked) return
            c.lockScreen(true)
            hand.postDelayed(shut, 30000)
        }

        fun inCall(yes: Boolean) {
            val f = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
            if (yes) {
                hand.removeCallbacks(shut)
                now?.get()?.window?.addFlags(f)
            } else {
                now?.get()?.window?.clearFlags(f)
                overLock(false)
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // how the phone is held, for the picture with depth on the pet card (lib/widgets/depth.dart); only while it is on screen
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "zoomies/tilt").setStreamHandler(Tilt(applicationContext))
        push = Push(this, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        push?.opened(intent)
    }

    override fun onResume() {
        super.onResume()
        push?.shown(true)
    }

    override fun onPause() {
        push?.shown(false)
        super.onPause()
    }

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        push?.answered(requestCode)
    }
}

private class Tilt(context: Context) : EventChannel.StreamHandler, SensorEventListener {
    private val sensors = context.getSystemService(Context.SENSOR_SERVICE) as? SensorManager
    private var out: EventChannel.EventSink? = null

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        out = events
        val s = sensors?.getDefaultSensor(Sensor.TYPE_GRAVITY) ?: sensors?.getDefaultSensor(Sensor.TYPE_ACCELEROMETER) ?: return
        sensors?.registerListener(this, s, SensorManager.SENSOR_DELAY_GAME)
    }

    override fun onCancel(arguments: Any?) {
        sensors?.unregisterListener(this)
        out = null
    }

    override fun onSensorChanged(e: SensorEvent) {
        out?.success(doubleArrayOf(e.values[0].toDouble(), e.values[1].toDouble(), e.values[2].toDouble()))
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}
}
