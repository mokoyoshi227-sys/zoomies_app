package mn.zoomies.zoomies

import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.Typeface
import android.media.AudioManager
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.text.SpannableString
import android.text.style.ForegroundColorSpan
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationCompat.MessagingStyle
import androidx.core.app.Person
import androidx.core.content.pm.ShortcutInfoCompat
import androidx.core.content.pm.ShortcutManagerCompat
import androidx.core.graphics.drawable.IconCompat
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import kotlin.concurrent.thread

// How a notification looks: a chat with its writer's photo and the last few messages, a call with Таслах and Авах, a reminder with
// the pet's photo, anything else with the puppy of the app's icon (drawn by tool/icon/make_icon_test.dart; Android allows it one
// colour only). A call also opens CallActivity. What it says comes from supabase/functions/push (title, body, url, tag, channel,
// and who, pic, group, chat, call, sig, at where they fit). The corners, the font and the background are the phone's own.

const val ICE = 0xFFBEF0FF.toInt() // the sky blue and navy of lib/theme.dart
const val NAVY = 0xFF070F36.toInt()
const val BLUE = 0xFF3B4FE6.toInt() // the app icon's

object Notices {
    private fun manager(c: Context) = c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    /** works on the network (the photo): never on the main thread */
    fun show(c: Context, d: Map<String, String>, at: Long) {
        val url = d["url"] ?: "./"
        val chat = Regex("#chat=([0-9a-fA-F-]{36})$").find(url)?.groupValues?.get(1)?.lowercase()
        when {
            url.contains("#call=") && !d["call"].isNullOrEmpty() -> call(c, d, at)
            chat != null -> message(c, d, chat, at)
            else -> plain(c, d)
        }
    }

    private fun builder(c: Context, d: Map<String, String>, url: String) = NotificationCompat.Builder(c, d["channel"] ?: "news")
        .setSmallIcon(R.drawable.ic_notify)
        .setColor(BLUE)
        .setAutoCancel(true)
        .setPriority(NotificationCompat.PRIORITY_HIGH) // these two count only before Android 8; after that the channel decides
        .setDefaults(NotificationCompat.DEFAULT_ALL)
        .setContentIntent(open(c, url))

    private fun open(c: Context, url: String): PendingIntent {
        return PendingIntent.getActivity(c, url.hashCode(), app(c, url), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    /** opens the app at one of its links */
    fun app(c: Context, url: String): Intent =
        Intent(c, MainActivity::class.java).setAction("mn.zoomies.zoomies.OPEN").putExtra("url", url).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)

    /* ---------- a chat ---------- */
    private fun message(c: Context, d: Map<String, String>, id: String, at: Long) {
        val title = d["title"] ?: "Zoomies"
        val group = d["group"] == "1"
        val who = d["who"] ?: title
        val body = (d["body"] ?: "").let { if (group) it.removePrefix("$who: ") else it }
        val tag = "chat-$id"
        val pet = person(c, who, d["pic"], 5000)
        // what is still unread in this chat stays above the new message
        val style = manager(c).activeNotifications.find { it.tag == tag }?.let { MessagingStyle.extractMessagingStyleFromNotification(it.notification) }
            ?: MessagingStyle(Person.Builder().setName("Та").build())
        if (group) style.setConversationTitle(title).setGroupConversation(true)
        style.addMessage(body, at, pet)
        val n = builder(c, d, "./#chat=$id").setStyle(style).setCategory(NotificationCompat.CATEGORY_MESSAGE)
        conversation(c, n, id, title, if (group) person(c, title, null, 0) else pet, if (group) null else d["pic"])
        manager(c).notify(tag, 0, n.build())
        d["tag"]?.let { // the call was missed: it stops ringing
            if (it.startsWith("call-")) {
                manager(c).cancel(it, 0)
                CallActivity.end(it.removePrefix("call-"))
            }
        }
    }

    /** lets Android show it as a conversation: the photo on the left, with the paw in its corner */
    private fun conversation(c: Context, n: NotificationCompat.Builder, id: String, title: String, p: Person, pic: String?) {
        try {
            val s = ShortcutInfoCompat.Builder(c, "chat-$id")
                .setShortLabel(title.ifBlank { "Чат" })
                .setLongLived(true)
                .setPerson(p)
                .setIcon(IconCompat.createWithAdaptiveBitmap(tile(pic?.let { photo(c, it, 0) }, title)))
                .setIntent(Intent(c, MainActivity::class.java).setAction("mn.zoomies.zoomies.OPEN").putExtra("url", "./#chat=$id"))
                .build()
            ShortcutManagerCompat.pushDynamicShortcut(c, s)
            n.setShortcutInfo(s)
        } catch (_: Exception) {
        } // without it the notification is only plainer
    }

    /* ---------- a call ---------- */
    const val RINGS = 45000L // as long as the caller's phone waits

    private fun call(c: Context, d: Map<String, String>, at: Long) {
        val x = Bundle()
        for ((k, v) in d) x.putString(k, v)
        x.putLong("until", System.currentTimeMillis() + RINGS)
        val note = callNote(c, x, at, person(c, d["title"] ?: "Zoomies", d["pic"], 1500), quiet = false) // it must ring soon: a slow photo is left out
        note.flags = note.flags or Notification.FLAG_INSISTENT // rings until it is answered, declined or too late
        manager(c).notify("call-${d["call"]}", 0, note)
        // On a locked phone Android opens the whole screen by itself. On one in use it only shows the notification at the top, unless
        // the person allowed Zoomies to show over other apps. Never over a phone call, or when the phone is not to be disturbed
        val loud = Build.VERSION.SDK_INT < 26 || (manager(c).getNotificationChannel("calls")?.importance ?: 0) >= NotificationManager.IMPORTANCE_HIGH
        val free = (c.getSystemService(Context.AUDIO_SERVICE) as AudioManager).mode == AudioManager.MODE_NORMAL
        if (loud && free && manager(c).areNotificationsEnabled() && manager(c).currentInterruptionFilter == NotificationManager.INTERRUPTION_FILTER_ALL && Settings.canDrawOverlays(c)) try {
            c.startActivity(screen(c, x))
        } catch (_: Exception) {
        }
    }

    /** the same, without a sound: the person left the ringing screen */
    fun quietCall(c: Context, x: Bundle) {
        if (x.getLong("until") - System.currentTimeMillis() < 1000) return
        manager(c).notify("call-${x.getString("call")}", 0, callNote(c, x, System.currentTimeMillis(), person(c, x.getString("title") ?: "Zoomies", x.getString("pic"), 0), quiet = true))
    }

    private fun callNote(c: Context, x: Bundle, at: Long, pet: Person, quiet: Boolean): Notification {
        val id = x.getString("call")!!
        val title = x.getString("title") ?: "Zoomies"
        val full = PendingIntent.getActivity(c, id.hashCode(), screen(c, x), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val n = builder(c, mapOf("channel" to "calls"), "./#call=$id")
            .setContentIntent(full)
            .setStyle(MessagingStyle(Person.Builder().setName("Та").build()).addMessage(x.getString("body") ?: "", at, pet))
            .setCategory(NotificationCompat.CATEGORY_CALL)
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setTimeoutAfter(x.getLong("until") - System.currentTimeMillis())
            .addAction(0, coloured("Таслах", 0xFFC7361B.toInt()), PendingIntent.getBroadcast(c, id.hashCode(), no(c, x), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
            .addAction(0, coloured("Авах", 0xFF1E8E3E.toInt()), open(c, "./#answer=$id"))
        if (quiet) n.setSilent(true) else n.setFullScreenIntent(full, true)
        x.getString("chat")?.let { conversation(c, n, it, title, pet, x.getString("pic")) }
        return n.build()
    }

    private fun screen(c: Context, x: Bundle) = Intent(c, CallActivity::class.java).putExtras(x).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_USER_ACTION)

    /** what turns this call down */
    fun no(c: Context, x: Bundle): Intent =
        Intent(c, CallNo::class.java).putExtra("call", x.getString("call")).putExtra("user", x.getString("user")).putExtra("sig", x.getString("sig")).putExtra("at", x.getString("at"))

    private fun coloured(t: String, colour: Int) = SpannableString(t).apply { setSpan(ForegroundColorSpan(colour), 0, length, 0) }

    /* ---------- a reminder, an order, an appointment… ---------- */
    private fun plain(c: Context, d: Map<String, String>) {
        val url = d["url"] ?: "./"
        val tag = d["tag"] ?: ""
        val n = builder(c, d, url).setContentTitle(d["title"]).setContentText(d["body"]).setStyle(NotificationCompat.BigTextStyle().bigText(d["body"]))
        if (url.contains("#pet=")) {
            n.setCategory(NotificationCompat.CATEGORY_REMINDER).addAction(0, "Бүртгэх", open(c, url))
            d["who"]?.let { n.setLargeIcon(round(d["pic"]?.let { p -> photo(c, p, 5000) }, it)) }
        }
        manager(c).notify(tag.ifEmpty { null }, if (tag.isEmpty()) (d["title"] + d["body"]).hashCode() else 0, n.build())
    }

    /* ---------- taking them away ---------- */
    fun clear(c: Context, tag: String) = manager(c).cancel(tag, 0)

    fun clearCalls(c: Context) {
        for (n in manager(c).activeNotifications) if (n.tag?.startsWith("call-") == true) manager(c).cancel(n.tag, n.id)
    }

    /** signed out, or turned off: nothing of this person's chats stays on the phone's screen or under the app's icon */
    fun forget(c: Context) {
        manager(c).cancelAll()
        try {
            val all = ShortcutManagerCompat.getShortcuts(c, ShortcutManagerCompat.FLAG_MATCH_DYNAMIC or ShortcutManagerCompat.FLAG_MATCH_CACHED).map { it.id }
            ShortcutManagerCompat.removeLongLivedShortcuts(c, all)
            ShortcutManagerCompat.removeAllDynamicShortcuts(c)
        } catch (_: Exception) {
        }
        folder(c).deleteRecursively()
    }

    /* ---------- photos ---------- */
    private fun person(c: Context, name: String, pic: String?, wait: Int): Person {
        val n = name.ifBlank { "Zoomies" }
        return Person.Builder().setName(n).setKey(n + (pic ?: "")).setIcon(IconCompat.createWithBitmap(round(pic?.let { photo(c, it, wait) }, n))).build()
    }

    /** the same round photo, [side] dots wide */
    fun face(c: Context, pic: String?, name: String, side: Int, wait: Int): Bitmap = round(pic?.let { photo(c, it, wait, side) }, name.ifBlank { "Zoomies" }, side)

    private fun folder(c: Context) = File(c.cacheDir, "notices")

    /** a photo from the phone's copy, or within [wait] milliseconds from the server (0: the copy only). A new photo has a new address */
    private fun photo(c: Context, url: String, wait: Int, side: Int = SIDE): Bitmap? {
        try {
            val dir = folder(c).apply { mkdirs() }
            val f = File(dir, url.substringAfter("pet-photos/").replace(Regex("[^A-Za-z0-9.-]"), "_").takeLast(120))
            if (!f.exists()) {
                if (wait == 0 || !url.startsWith("https://")) return null
                val bytes = fetch(url, wait) ?: return null
                val part = File(dir, f.name + ".part")
                part.writeBytes(bytes)
                part.renameTo(f)
                dir.listFiles()?.sortedByDescending { it.lastModified() }?.drop(40)?.forEach { it.delete() }
            }
            val size = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(f.path, size)
            val small = BitmapFactory.Options().apply {
                inSampleSize = 1
                while (minOf(size.outWidth, size.outHeight) / (inSampleSize * 2) >= side) inSampleSize *= 2
            }
            return BitmapFactory.decodeFile(f.path, small) ?: null.also { f.delete() }
        } catch (_: Exception) {
            return null
        }
    }

    private fun fetch(url: String, wait: Int): ByteArray? {
        val end = System.currentTimeMillis() + wait
        val h = URL(url).openConnection() as HttpURLConnection
        try {
            h.connectTimeout = wait
            h.readTimeout = wait
            if (h.responseCode != 200) return null
            val out = ByteArrayOutputStream()
            val buf = ByteArray(16384)
            h.inputStream.use { s ->
                var n = s.read(buf)
                while (n >= 0) {
                    out.write(buf, 0, n)
                    if (out.size() > 3_000_000 || System.currentTimeMillis() > end) return null
                    n = s.read(buf)
                }
            }
            return out.toByteArray()
        } finally {
            h.disconnect()
        }
    }

    private const val SIDE = 192

    private fun middle(b: Bitmap): Rect {
        val s = minOf(b.width, b.height)
        return Rect((b.width - s) / 2, (b.height - s) / 2, (b.width + s) / 2, (b.height + s) / 2)
    }

    private fun letter(k: Canvas, name: String, size: Float) {
        val p = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = NAVY; textSize = size; textAlign = Paint.Align.CENTER; typeface = Typeface.DEFAULT_BOLD }
        val first = name.trim().ifEmpty { "Z" }.let { it.substring(0, it.offsetByCodePoints(0, 1)) }.uppercase()
        k.drawText(first, k.width / 2f, k.height / 2f - (p.ascent() + p.descent()) / 2, p)
    }

    /** the photo in a circle; without one, the first letter of the name on sky blue */
    private fun round(b: Bitmap?, name: String, side: Int = SIDE): Bitmap {
        val out = Bitmap.createBitmap(side, side, Bitmap.Config.ARGB_8888)
        val k = Canvas(out)
        val p = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG).apply { color = ICE }
        k.drawCircle(side / 2f, side / 2f, side / 2f, p)
        if (b == null) letter(k, name, side * .5f) else {
            p.xfermode = PorterDuffXfermode(PorterDuff.Mode.SRC_IN)
            p.color = Color.BLACK
            k.drawBitmap(b, middle(b), RectF(0f, 0f, side.toFloat(), side.toFloat()), p)
        }
        return out
    }

    /** the same for an icon the phone cuts out itself: only the middle two thirds are sure to be seen */
    private fun tile(b: Bitmap?, name: String): Bitmap {
        val all = SIDE * 3 / 2
        val out = Bitmap.createBitmap(all, all, Bitmap.Config.ARGB_8888)
        val k = Canvas(out)
        k.drawColor(ICE)
        if (b == null) letter(k, name, SIDE * .5f) else {
            val m = all / 6f - 4
            k.drawBitmap(b, middle(b), RectF(m, m, all - m, all - m), Paint(Paint.FILTER_BITMAP_FLAG))
        }
        return out
    }
}

/** Таслах on a call's notification: the other side hears it at once, and the app stays closed */
class CallNo : BroadcastReceiver() {
    override fun onReceive(c: Context, i: Intent) {
        val id = i.getStringExtra("call") ?: return
        Notices.clear(c, "call-$id")
        CallActivity.declined(id)
        val at = i.getStringExtra("at") ?: return
        if (!at.startsWith("https://")) return
        val what = JSONObject().put("decline", id).put("user", i.getStringExtra("user")).put("sig", i.getStringExtra("sig")).toString().toByteArray()
        val done = goAsync() // Android gives about ten seconds
        thread {
            try {
                for (round in 1..2) if (tell(at, what)) break
            } finally {
                done.finish()
            }
        }
    }

    private fun tell(at: String, what: ByteArray): Boolean = try {
        val h = URL(at).openConnection() as HttpURLConnection
        try {
            h.connectTimeout = 2000
            h.readTimeout = 2500
            h.requestMethod = "POST"
            h.doOutput = true
            h.setRequestProperty("Content-Type", "application/json")
            h.outputStream.use { it.write(what) }
            h.responseCode < 500
        } finally {
            h.disconnect()
        }
    } catch (_: Exception) {
        false
    }
}
