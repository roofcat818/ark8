package app.kode.messenger.media

import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification

class KodeMediaListenerService : NotificationListenerService() {
    override fun onListenerConnected() {
        NowPlayingBridge.refresh(this)
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        NowPlayingBridge.refresh(this)
    }
}
