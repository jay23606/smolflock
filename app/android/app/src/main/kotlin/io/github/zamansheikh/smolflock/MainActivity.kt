package io.github.zamansheikh.smolflock

import android.Manifest
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.os.BatteryManager
import android.os.Build
import android.os.PowerManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/** Connects the Dart code to the lending service and to battery and heat readings. */
class MainActivity : FlutterActivity(), EventChannel.StreamHandler {
    private var events: EventChannel.EventSink? = null
    private var batteryReceiver: BroadcastReceiver? = null
    private var heatListener: PowerManager.OnThermalStatusChangedListener? = null
    private var battery: Intent? = null

    private val power by lazy { getSystemService(POWER_SERVICE) as PowerManager }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        EventChannel(messenger, "smolflock/status").setStreamHandler(this)
        MethodChannel(messenger, "smolflock/lending").setMethodCallHandler { call, result ->
            when (call.method) {
                "start", "update" -> {
                    LendingService.show(this, call.argument<String>("text") ?: "")
                    result.success(null)
                }
                "stop" -> {
                    LendingService.stop(this)
                    result.success(null)
                }
                "phoneName" -> result.success(Build.MODEL)
                "askToNotify" -> {
                    askToNotify()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        LendingService.onStopRequested = { events?.success(mapOf("stop" to true)) }
    }

    override fun onDestroy() {
        LendingService.onStopRequested = null
        super.onDestroy()
    }

    /** Without this the service still runs, but its notification is hidden. */
    private fun askToNotify() {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) return
        val permission = Manifest.permission.POST_NOTIFICATIONS
        if (checkSelfPermission(permission) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(arrayOf(permission), 1)
        }
    }

    override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
        events = sink
        val receiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                battery = intent
                sendStatus()
            }
        }
        batteryReceiver = receiver
        // The system sends this one, and delivers the latest value at once.
        registerReceiver(receiver, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val listener = PowerManager.OnThermalStatusChangedListener { sendStatus() }
            heatListener = listener
            power.addThermalStatusListener(mainExecutor, listener)
        }
    }

    override fun onCancel(arguments: Any?) {
        batteryReceiver?.let(::unregisterReceiver)
        batteryReceiver = null
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            heatListener?.let(power::removeThermalStatusListener)
        }
        heatListener = null
        events = null
    }

    private fun sendStatus() {
        val intent = battery ?: return
        val level = intent.getIntExtra(BatteryManager.EXTRA_LEVEL, 0)
        val scale = intent.getIntExtra(BatteryManager.EXTRA_SCALE, 100).coerceAtLeast(1)
        events?.success(
            mapOf(
                "battery" to level * 100 / scale,
                "charging" to (intent.getIntExtra(BatteryManager.EXTRA_PLUGGED, 0) != 0),
                "celsius" to intent.getIntExtra(BatteryManager.EXTRA_TEMPERATURE, 0) / 10.0,
                "heat" to if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    power.currentThermalStatus
                } else {
                    0
                },
            ),
        )
    }
}
