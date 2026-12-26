package app.ark8.messenger

import android.Manifest
import android.content.Context
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothGattServer
import android.bluetooth.BluetoothGattServerCallback
import android.bluetooth.BluetoothGattService
import android.bluetooth.BluetoothManager
import android.bluetooth.le.AdvertiseCallback
import android.bluetooth.le.AdvertiseData
import android.bluetooth.le.AdvertiseSettings
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanResult
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.net.wifi.p2p.WifiP2pManager
import android.os.Build
import android.os.Bundle
import android.os.ParcelUuid
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.view.Gravity
import android.view.ViewGroup
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.ImageView
import androidx.core.app.ActivityCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.util.UUID

class MainActivity : FlutterFragmentActivity() {
    private val privacyChannel = "app.ark8.messenger/privacy"
    private val privacyEvents = "app.ark8.messenger/privacy_events"
    private val nearbyChannel = "app.ark8.messenger/nearby"
    private val nearbyEvents = "app.ark8.messenger/nearby_events"
    private val hapticsChannel = "app.ark8.messenger/haptics"
    private val backgroundChannel = "app.ark8.messenger/background"
    private val backgroundEvents = "app.ark8.messenger/background_events"
    private val serviceUuid: UUID = UUID.fromString("8f0e2c1a-51b8-4a11-9c8e-51b800000001")
    private val charUuid: UUID = UUID.fromString("8f0e2c1a-51b8-4a11-9c8e-51b800000002")

    private var privacySink: EventChannel.EventSink? = null
    private var nearbySink: EventChannel.EventSink? = null
    private var gattServer: BluetoothGattServer? = null
    private val peers = mutableMapOf<String, BluetoothDevice>()
    private var advertisedPin: String = ""
    private var privacyCover: FrameLayout? = null

    override fun provideFlutterEngine(context: Context): FlutterEngine? {
        return FlutterEngineCache.getInstance().get(ENGINE_ID)
    }

    override fun shouldDestroyEngineWithHost(): Boolean = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
    }

    override fun onPause() {
        showPrivacyCover()
        super.onPause()
    }

    override fun onResume() {
        super.onResume()
        hidePrivacyCover()
    }

    private fun showPrivacyCover() {
        if (privacyCover != null) return
        val root = window.decorView as? ViewGroup ?: return
        val cover = FrameLayout(this)
        cover.setBackgroundColor(0xFF0B0D11.toInt())
        cover.isClickable = false
        val emblem = ImageView(this)
        emblem.setImageResource(R.drawable.launch_image)
        emblem.adjustViewBounds = true
        val size = (196 * resources.displayMetrics.density).toInt()
        val params = FrameLayout.LayoutParams(size, size, Gravity.CENTER)
        cover.addView(emblem, params)
        root.addView(cover, ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))
        privacyCover = cover
    }

    private fun hidePrivacyCover() {
        val cover = privacyCover ?: return
        (cover.parent as? ViewGroup)?.removeView(cover)
        privacyCover = null
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        FlutterEngineCache.getInstance().put(ENGINE_ID, flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, backgroundChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "startSync" -> {
                        getSharedPreferences(Ark8BackgroundService.PREFS, MODE_PRIVATE)
                            .edit()
                            .putBoolean(Ark8BackgroundService.KEY_ENABLED, true)
                            .apply()
                        Ark8BackgroundService.start(this)
                        result.success(true)
                    }
                    "stopSync" -> {
                        getSharedPreferences(Ark8BackgroundService.PREFS, MODE_PRIVATE)
                            .edit()
                            .putBoolean(Ark8BackgroundService.KEY_ENABLED, false)
                            .apply()
                        Ark8BackgroundService.stop(this)
                        result.success(true)
                    }
                    "beginBackgroundTask", "endBackgroundTask" -> result.success(true)
                    else -> result.notImplemented()
                }
            }
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, backgroundEvents)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    Ark8BackgroundBridge.sink = events
                }
                override fun onCancel(arguments: Any?) {
                    Ark8BackgroundBridge.sink = null
                }
            })
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, privacyChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "enableSecureFlag" -> {
                        window.setFlags(
                            WindowManager.LayoutParams.FLAG_SECURE,
                            WindowManager.LayoutParams.FLAG_SECURE
                        )
                        result.success(true)
                    }
                    "disableSecureFlag" -> {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        result.success(true)
                    }
                    "setBlurShield" -> result.success(true)
                    else -> result.notImplemented()
                }
            }
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, privacyEvents)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    privacySink = events
                }
                override fun onCancel(arguments: Any?) {
                    privacySink = null
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, nearbyChannel)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "start" -> {
                        startNearby(call.argument<String>("kind") ?: "ble")
                        result.success(true)
                    }
                    "stop" -> {
                        stopNearby()
                        result.success(true)
                    }
                    "advertise" -> {
                        advertisedPin = call.argument<String>("pin") ?: ""
                        advertiseBle()
                        result.success(true)
                    }
                    "discover" -> result.success(peers.map { mapOf("id" to it.key, "pin" to it.key) })
                    "send" -> {
                        val peerId = call.argument<String>("peerId") ?: ""
                        val frame = call.argument<ByteArray>("frame")
                            ?: (call.argument<List<Int>>("frame")?.map { it.toByte() }?.toByteArray())
                        if (frame != null) sendBle(peerId, frame)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, hapticsChannel)
            .setMethodCallHandler { call, result ->
                if (call.method == "play") {
                    val pattern = call.argument<String>("pattern") ?: "nudge"
                    if (pattern == "nudge") {
                        playNudgeHaptic()
                        result.success(true)
                    } else {
                        result.success(false)
                    }
                } else {
                    result.notImplemented()
                }
            }
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, nearbyEvents)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    nearbySink = events
                }
                override fun onCancel(arguments: Any?) {
                    nearbySink = null
                }
            })
    }

    private fun playNudgeHaptic() {
        val vibrator = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val manager = getSystemService(VIBRATOR_MANAGER_SERVICE) as VibratorManager
            manager.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(VIBRATOR_SERVICE) as Vibrator
        }
        // Two max-amplitude bursts so the grab-and-shake stays locked to the native pulses.
        val timings = longArrayOf(80, 90, 40, 130, 40, 170, 50, 230, 80, 110, 40, 150, 40, 190, 50, 250)
        val amplitudes = intArrayOf(0, 255, 0, 255, 0, 255, 0, 255, 0, 255, 0, 255, 0, 255, 0, 255)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val effect = VibrationEffect.createWaveform(timings, amplitudes, -1)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                vibrator.vibrate(effect, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_ALARM))
            } else {
                val attrs = AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                    .build()
                @Suppress("DEPRECATION")
                vibrator.vibrate(effect, attrs)
            }
        } else {
            @Suppress("DEPRECATION")
            vibrator.vibrate(timings, -1)
        }
    }

    private fun startNearby(kind: String) {
        if (kind == "wifi_direct") {
            val manager = getSystemService(WIFI_P2P_SERVICE) as? WifiP2pManager
            val channel = manager?.initialize(this, mainLooper, null)
            if (ActivityCompat.checkSelfPermission(this, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED) {
                manager?.discoverPeers(channel, null)
            }
        } else {
            startGattServer()
            scanBle()
        }
    }

    private fun stopNearby() {
        val adapter = (getSystemService(BLUETOOTH_SERVICE) as BluetoothManager).adapter
        adapter?.bluetoothLeScanner?.stopScan(scanCallback)
        adapter?.bluetoothLeAdvertiser?.stopAdvertising(advertiseCallback)
        gattServer?.close()
        gattServer = null
    }

    private fun startGattServer() {
        val manager = getSystemService(BLUETOOTH_SERVICE) as BluetoothManager
        gattServer = manager.openGattServer(this, object : BluetoothGattServerCallback() {
            override fun onCharacteristicWriteRequest(
                device: BluetoothDevice,
                requestId: Int,
                characteristic: BluetoothGattCharacteristic,
                preparedWrite: Boolean,
                responseNeeded: Boolean,
                offset: Int,
                value: ByteArray
            ) {
                nearbySink?.success(mapOf("peerId" to device.address, "frame" to value.toList()))
                if (responseNeeded) {
                    gattServer?.sendResponse(device, requestId, BluetoothGatt.GATT_SUCCESS, 0, null)
                }
            }
        })
        val service = BluetoothGattService(serviceUuid, BluetoothGattService.SERVICE_TYPE_PRIMARY)
        val characteristic = BluetoothGattCharacteristic(
            charUuid,
            BluetoothGattCharacteristic.PROPERTY_WRITE or BluetoothGattCharacteristic.PROPERTY_WRITE_NO_RESPONSE,
            BluetoothGattCharacteristic.PERMISSION_WRITE
        )
        service.addCharacteristic(characteristic)
        gattServer?.addService(service)
    }

    private fun advertiseBle() {
        val advertiser = (getSystemService(BLUETOOTH_SERVICE) as BluetoothManager).adapter?.bluetoothLeAdvertiser ?: return
        val settings = AdvertiseSettings.Builder()
            .setAdvertiseMode(AdvertiseSettings.ADVERTISE_MODE_LOW_LATENCY)
            .setConnectable(true)
            .build()
        val data = AdvertiseData.Builder()
            .addServiceUuid(ParcelUuid(serviceUuid))
            .setIncludeDeviceName(false)
            .build()
        advertiser.startAdvertising(settings, data, advertiseCallback)
    }

    private fun scanBle() {
        val scanner = (getSystemService(BLUETOOTH_SERVICE) as BluetoothManager).adapter?.bluetoothLeScanner ?: return
        scanner.startScan(scanCallback)
    }

    private fun sendBle(peerId: String, frame: ByteArray) {
        val device = peers[peerId] ?: return
        device.connectGatt(this, false, object : android.bluetooth.BluetoothGattCallback() {
            override fun onConnectionStateChange(gatt: BluetoothGatt, status: Int, newState: Int) {
                if (newState == android.bluetooth.BluetoothProfile.STATE_CONNECTED) {
                    gatt.discoverServices()
                }
            }
            override fun onServicesDiscovered(gatt: BluetoothGatt, status: Int) {
                val ch = gatt.getService(serviceUuid)?.getCharacteristic(charUuid) ?: return
                ch.value = frame
                gatt.writeCharacteristic(ch)
            }
        })
    }

    companion object {
        const val ENGINE_ID = "ark8"
    }

    private val advertiseCallback = object : AdvertiseCallback() {}
    private val scanCallback = object : ScanCallback() {
        override fun onScanResult(callbackType: Int, result: ScanResult) {
            val uuids = result.scanRecord?.serviceUuids ?: return
            if (uuids.any { it.uuid == serviceUuid }) {
                peers[result.device.address] = result.device
            }
        }
    }
}
