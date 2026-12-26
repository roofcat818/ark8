package app.ark8.messenger

import io.flutter.plugin.common.EventChannel

object Ark8BackgroundBridge {
    @Volatile
    var sink: EventChannel.EventSink? = null

    fun emit(event: String) {
        sink?.success(event)
    }
}
