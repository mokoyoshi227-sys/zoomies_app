package mn.zoomies.zoomies

import android.Manifest
import android.app.Activity
import android.app.AppOpsManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.provider.Settings
import com.google.android.gms.common.ConnectionResult
import com.google.android.gms.common.GoogleApiAvailabilityLight
import com.google.android.gms.tasks.Task
import com.google.firebase.FirebaseApp
import com.google.firebase.messaging.FirebaseMessaging
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

// Notifications while the app is closed, through Firebase Cloud Messaging. The server (supabase/functions/push) sends them,
// Notices.kt draws them; lib/platform/platform_io.dart is the other end of the "zoomies/push" channel.
// Nothing is signed up at Google until the person turns notifications on (auto init is off in AndroidManifest.xml).

private const val OWNER = "owner" // whose notifications this phone gets
private const val FID = "fid" // this phone's address at Firebase
private const val DROP = "drop" // it must still be let go of (there was no internet when it was turned off)
private const val ASKED = "asked" // Android's permission question was shown once
private const val ASK = 4711

private fun noticesOf(c: Context) = c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

/** what is remembered about notifications; begins anew on a new phone, even if Android brought the old phone's copy along */
private fun memory(c: Context): SharedPreferences {
    val p = c.getSharedPreferences("zoomies_push", Context.MODE_PRIVATE)
    val born = c.packageManager.getPackageInfo(c.packageName, 0).firstInstallTime
    if (p.getLong("born", 0) != born) p.edit().clear().putLong("born", born).apply()
    return p
}

class Push(private val app: Activity, messenger: BinaryMessenger) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, "zoomies/push")
    private val mem = memory(app)
    private val notices = noticesOf(app)
    private var first = linkOf(app.intent)
    private var asking: (() -> Unit)? = null // what comes after Android's question
    private var dropping: Task<Void>? = null

    init {
        makeChannels()
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "state" -> {
                if (ready && mem.getBoolean(DROP, false)) drop()
                result.success(mapOf("ready" to ready, "allowed" to allowed, "blocked" to blocked, "owner" to mem.getString(OWNER, ""), "call" to callNeeds()))
            }
            "ask" -> // the first time the app is opened: Android's question, once. Nothing is signed up yet
                if (ready && !allowed && Build.VERSION.SDK_INT >= 33 && asking == null && !mem.getBoolean(ASKED, false)) ask { result.success(null) }
                else result.success(null)
            "callSettings" -> {
                callSettings(call.arguments as? String ?: "")
                result.success(null)
            }
            "inCall" -> { // a call is going on: the screen stays on; over: the lock screen is back
                MainActivity.inCall(call.arguments == true)
                result.success(null)
            }
            "mark" -> {
                mem.edit().putString(OWNER, call.arguments as? String ?: "").apply()
                result.success(null)
            }
            "on" -> if (ready) turnOn(call.arguments == true, result) else result.success(null)
            "off" -> {
                val fid = mem.getString(FID, "")
                mem.edit().remove(OWNER).putBoolean(DROP, !fid.isNullOrEmpty()).apply()
                if (ready && !fid.isNullOrEmpty()) drop()
                Notices.forget(app)
                result.success(fid)
            }
            "clear" -> { // a chat was read in the app
                Notices.clear(app, call.arguments as? String ?: "")
                result.success(null)
            }
            "first" -> {
                result.success(first)
                first = ""
            }
            "settings" -> {
                app.startActivity(
                    if (Build.VERSION.SDK_INT >= 26) Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, app.packageName)
                    else Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${app.packageName}"))
                )
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    /** set up (values/firebase.xml) and on a phone that has Google's services */
    private val ready by lazy {
        FirebaseApp.getApps(app).isNotEmpty() && when (GoogleApiAvailabilityLight.getInstance().isGooglePlayServicesAvailable(app)) {
            ConnectionResult.SERVICE_MISSING, ConnectionResult.SERVICE_INVALID, ConnectionResult.SERVICE_DISABLED -> false
            else -> true
        }
    }
    private val allowed get() = notices.areNotificationsEnabled()

    /** only the phone's settings can allow them now: Android does not show its question any more */
    private val blocked
        get() = !allowed && (Build.VERSION.SDK_INT < 33 || (mem.getBoolean(ASKED, false) && !app.shouldShowRequestPermissionRationale(Manifest.permission.POST_NOTIFICATIONS)))

    private fun turnOn(ask: Boolean, result: MethodChannel.Result) {
        if (allowed) return signUp(result)
        if (!ask || Build.VERSION.SDK_INT < 33 || asking != null) return result.success(null)
        ask { if (allowed) signUp(result) else result.success(null) }
    }

    private fun ask(then: () -> Unit) {
        asking = then
        mem.edit().putBoolean(ASKED, true).apply()
        app.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), ASK)
    }

    /** what the person must still allow before a call can fill the screen: 'full' (locked), 'over' (in use), 'xiaomi' (both, on those phones) */
    private fun callNeeds() = listOfNotNull(
        "full".takeIf { Build.VERSION.SDK_INT >= 34 && !notices.canUseFullScreenIntent() },
        "over".takeIf { !Settings.canDrawOverlays(app) },
        "xiaomi".takeIf { Build.MANUFACTURER.lowercase() in listOf("xiaomi", "redmi", "poco") && (xiaomiShuts(10020) || xiaomiShuts(10021)) },
    )

    /** Xiaomi's own switches: 10020 show on the lock screen, 10021 open from the background. Not known: not asked for */
    private fun xiaomiShuts(what: Int) = try {
        val n = Int::class.javaPrimitiveType
        AppOpsManager::class.java.getMethod("checkOpNoThrow", n, n, String::class.java)
            .invoke(app.getSystemService(Context.APP_OPS_SERVICE), what, Process.myUid(), app.packageName) != AppOpsManager.MODE_ALLOWED
    } catch (_: Exception) {
        false
    }

    private fun callSettings(what: String) {
        val me = Uri.parse("package:${app.packageName}")
        val i = when (what) {
            "full" -> Intent("android.settings.MANAGE_APP_USE_FULL_SCREEN_INTENT", me)
            "xiaomi" -> Intent("miui.intent.action.APP_PERM_EDITOR").putExtra("extra_pkgname", app.packageName)
            else -> Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, me)
        }
        try {
            app.startActivity(i)
        } catch (_: Exception) {
            app.startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, me))
        }
    }

    fun answered(code: Int) {
        if (code != ASK) return
        val then = asking ?: return
        asking = null
        then()
    }

    /** the address comes to PushService.onRegistered, every time it is asked for */
    private fun signUp(result: MethodChannel.Result) {
        val off = dropping
        if (off != null && !off.isComplete) { // turned off a moment ago: letting go must not come after signing up
            off.addOnCompleteListener { main.post { signUp(result) } }
            return
        }
        mem.edit().putBoolean(DROP, false).apply()
        waiting.add(result)
        FirebaseMessaging.getInstance().register().addOnCompleteListener { t ->
            if (!t.isSuccessful) {
                if (waiting.remove(result)) result.error("push", t.exception?.message, null)
            } else main.postDelayed({
                val fid = mem.getString(FID, "")
                if (waiting.remove(result)) if (fid.isNullOrEmpty()) result.error("push", "no address", null) else result.success(fid)
            }, 5000)
        }
    }

    private fun drop() {
        if (dropping?.isComplete == false) return
        dropping = FirebaseMessaging.getInstance().unregister().addOnSuccessListener { mem.edit().remove(FID).putBoolean(DROP, false).apply() }
    }

    /** a tapped notification, while the app was in the background */
    fun opened(intent: Intent) {
        val l = linkOf(intent)
        if (l.isNotEmpty()) channel.invokeMethod("open", l)
    }

    /** the app is on the screen: it shows a call itself, and new messages */
    fun shown(yes: Boolean) {
        onScreen = yes
        if (yes) {
            Notices.clearCalls(app)
            CallActivity.end(null)
        }
    }

    /** where the notification that started the app leads, once; '' when it was started in any other way */
    private fun linkOf(i: Intent?): String {
        if (i == null || i.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return ""
        val l = i.getStringExtra("url") ?: return ""
        i.removeExtra("url")
        return if (l.startsWith("./")) l else ""
    }

    /** the groups a person can silence one by one in the phone's settings; the server names the same four */
    private fun makeChannels() {
        if (Build.VERSION.SDK_INT < 26) return
        val high = NotificationManager.IMPORTANCE_HIGH
        val calls = NotificationChannel("calls", "Дуудлага", high)
        calls.setSound(
            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE),
            AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()
        )
        calls.vibrationPattern = longArrayOf(0, 600, 400, 600, 400, 600, 1200, 600, 400, 600)
        calls.enableVibration(true)
        notices.createNotificationChannels(
            listOf(
                calls,
                NotificationChannel("chats", "Мессеж", high),
                NotificationChannel("care", "Хооллох, салхилуулах сануулга", high),
                NotificationChannel("news", "Бусад мэдэгдэл", NotificationManager.IMPORTANCE_DEFAULT),
            )
        )
    }

    companion object {
        private val main = Handler(Looper.getMainLooper())
        private val waiting = mutableListOf<MethodChannel.Result>() // touched on the main thread only

        @Volatile
        var onScreen = false

        fun registered(c: Context, fid: String) {
            memory(c).edit().putString(FID, fid).apply()
            main.post {
                waiting.toList().also { waiting.clear() }.forEach { it.success(fid) }
            }
        }
    }
}

class PushService : FirebaseMessagingService() {
    override fun onRegistered(installationId: String) = Push.registered(this, installationId)

    override fun onMessageReceived(message: RemoteMessage) {
        val d = message.data
        val owner = memory(this).getString(OWNER, "")
        if (owner.isNullOrEmpty() || (d["user"] ?: owner) != owner) return // signed out without internet: Google does not know yet
        val tag = d["tag"] ?: ""
        if (Push.onScreen && (tag.startsWith("chat-") || tag.startsWith("call-"))) return // the app shows these itself
        Notices.show(this, d, if (message.sentTime > 0) message.sentTime else System.currentTimeMillis())
    }
}
