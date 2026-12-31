package kg.atambek.gmsigma

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONObject
import java.io.File
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

/** Ежедневное напоминание: время хранится в SharedPreferences, будильник неточный (экономит батарею). */
object Reminder {
    private const val PREFS = "reminder"
    private const val CHANNEL = "daily"

    fun get(ctx: Context): Int? {
        val p = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        return if (p.contains("minutes")) p.getInt("minutes", 19 * 60) else null
    }

    /** minutes — минуты от полуночи, null — выключить. */
    fun set(ctx: Context, minutes: Int?) {
        val p = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
        if (minutes == null) p.remove("minutes") else p.putInt("minutes", minutes)
        p.apply()
        schedule(ctx)
    }

    private fun pending(ctx: Context): PendingIntent = PendingIntent.getBroadcast(
        ctx, 0, Intent(ctx, ReminderReceiver::class.java),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    fun schedule(ctx: Context) {
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        am.cancel(pending(ctx))
        val minutes = get(ctx) ?: return
        val c = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, minutes / 60)
            set(Calendar.MINUTE, minutes % 60)
            set(Calendar.SECOND, 0)
            if (timeInMillis <= System.currentTimeMillis()) add(Calendar.DAY_OF_YEAR, 1)
        }
        am.setInexactRepeating(AlarmManager.RTC_WAKEUP, c.timeInMillis, AlarmManager.INTERVAL_DAY, pending(ctx))
    }

    /** Текст по state.json приложения; null — сегодня уже всё сделано. */
    fun message(ctx: Context): String? {
        val today = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
        var due = 0
        var dailySolved = false
        var activeToday = false
        var planDone = false
        try {
            val f = File(ctx.filesDir, "state.json")
            if (f.exists()) {
                val j = JSONObject(f.readText())
                val cards = j.optJSONArray("cards")
                if (cards != null) for (i in 0 until cards.length()) {
                    if (cards.getJSONObject(i).optString("due", "9999") <= today) due++
                }
                dailySolved = j.optString("dailySolvedDay") == today
                planDone = j.optString("planDoneDay") == today
                val days = j.optJSONArray("activeDays")
                if (days != null) for (i in 0 until days.length()) if (days.optString(i) == today) activeToday = true
            }
        } catch (e: Exception) {
            // Повреждённый файл — просто общее напоминание.
        }
        // План дня выполнен — не беспокоим, даже если остались необязательные повторения.
        if (planDone || (dailySolved && due == 0 && activeToday)) return null
        val parts = mutableListOf<String>()
        if (!dailySolved) parts.add("задача дня ждёт")
        if (due > 0) parts.add("к повторению: $due")
        if (parts.isEmpty()) parts.add("сохраните серию дней")
        return parts.joinToString(" · ").replaceFirstChar { it.uppercase() }
    }

    fun notify(ctx: Context) {
        val text = message(ctx) ?: return
        val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26) {
            nm.createNotificationChannel(NotificationChannel(CHANNEL, "Ежедневное напоминание", NotificationManager.IMPORTANCE_DEFAULT))
        }
        val open = PendingIntent.getActivity(
            ctx, 1, Intent(ctx, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        @Suppress("DEPRECATION")
        val b = if (Build.VERSION.SDK_INT >= 26) android.app.Notification.Builder(ctx, CHANNEL) else android.app.Notification.Builder(ctx)
        val n = b.setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle("GMSigma")
            .setContentText(text)
            .setContentIntent(open)
            .setAutoCancel(true)
            .build()
        try {
            nm.notify(1, n)
        } catch (e: SecurityException) {
            // Нет разрешения на уведомления — молча пропускаем.
        }
    }
}

class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        when (intent.action) {
            // После перезагрузки, обновления, смены времени или часового пояса пересчитываем будильник по местному времени.
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIMEZONE_CHANGED, Intent.ACTION_TIME_CHANGED -> Reminder.schedule(ctx)
            else -> Reminder.notify(ctx)
        }
    }
}
