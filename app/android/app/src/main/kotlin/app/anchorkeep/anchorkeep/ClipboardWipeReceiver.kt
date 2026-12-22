package app.anchorkeep.anchorkeep

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.SystemClock

/**
 * Очищает буфер по системному будильнику: таймер в Dart не сработает, если
 * Android заморозил или выгрузил процесс. Прочитать буфер из фона нельзя,
 * поэтому очистка вслепую.
 */
class ClipboardWipeReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val clipboard = context.getSystemService(ClipboardManager::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            clipboard.clearPrimaryClip()
        } else {
            clipboard.setPrimaryClip(ClipData.newPlainText("", ""))
        }
    }

    companion object {
        /** [delayMs] == null отменяет назначенную очистку. */
        fun schedule(context: Context, delayMs: Long?) {
            val alarms = context.getSystemService(AlarmManager::class.java)
            val wipe = PendingIntent.getBroadcast(
                context,
                0,
                Intent(context, ClipboardWipeReceiver::class.java),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            if (delayMs == null) {
                alarms.cancel(wipe)
            } else {
                // Неточный будильник: не требует разрешений, может опоздать.
                alarms.setAndAllowWhileIdle(
                    AlarmManager.ELAPSED_REALTIME_WAKEUP,
                    SystemClock.elapsedRealtime() + delayMs,
                    wipe,
                )
            }
        }
    }
}
