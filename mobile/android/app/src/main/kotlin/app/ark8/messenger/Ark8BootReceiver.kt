package app.ark8.messenger

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

class Ark8BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action != Intent.ACTION_BOOT_COMPLETED) return
        val enabled = context.getSharedPreferences(Ark8BackgroundService.PREFS, Context.MODE_PRIVATE)
            .getBoolean(Ark8BackgroundService.KEY_ENABLED, false)
        if (enabled) {
            Ark8BackgroundService.start(context)
        }
    }
}
