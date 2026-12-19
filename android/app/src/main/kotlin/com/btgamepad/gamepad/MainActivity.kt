package com.btgamepad.gamepad

import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.content.Intent
import android.graphics.Rect
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.MotionEvent
import android.view.MotionEvent.PointerCoords
import android.view.MotionEvent.PointerProperties
import android.view.View
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec

class MainActivity : FlutterActivity() {

    private lateinit var gamepad: HidGamepad
    private var askedForPermission = false
    private val layoutPrefs by lazy { getSharedPreferences("layout", MODE_PRIVATE) }

    /**
     * Fingers on the screen by Android's pointer id. The properties matter as well as the
     * position: Flutter ignores a cancel whose tool type differs from the original touch.
     */
    private val fingers = mutableMapOf<Int, Pair<PointerProperties, PointerCoords>>()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Nobody wants the screen to sleep mid-game.
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        // Stop thumbs near the edge from triggering Android's back gesture.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            window.decorView.addOnLayoutChangeListener { view, _, _, _, _, _, _, _, _ ->
                view.systemGestureExclusionRects = listOf(Rect(0, 0, view.width, view.height))
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        gamepad = HidGamepad(applicationContext)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        EventChannel(messenger, "gamepad/state").setStreamHandler(
            object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                    gamepad.onStateChanged = { events.success(it) }
                    gamepad.emit()
                }

                override fun onCancel(arguments: Any?) {
                    gamepad.onStateChanged = null
                }
            },
        )

        MethodChannel(messenger, "gamepad/control").setMethodCallHandler { call, result ->
            when (call.method) {
                "requestPermission" -> requestBluetoothPermission()
                "enableBluetooth" -> launch(Intent(BluetoothAdapter.ACTION_REQUEST_ENABLE))
                "makeDiscoverable" -> launch(
                    Intent(BluetoothAdapter.ACTION_REQUEST_DISCOVERABLE)
                        .putExtra(BluetoothAdapter.EXTRA_DISCOVERABLE_DURATION, 120),
                )
                "connect" -> gamepad.connect(call.arguments as String)
                "disconnect" -> gamepad.disconnect()
                "saveLayout" ->
                    layoutPrefs.edit().putString(KEY_LAYOUT, call.arguments as String).apply()
                "loadLayout" -> {
                    result.success(layoutPrefs.getString(KEY_LAYOUT, null))
                    return@setMethodCallHandler
                }
                else -> {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
            }
            result.success(null)
        }

        // Reports get their own background queue so UI work never delays an input.
        MethodChannel(
            messenger,
            "gamepad/report",
            StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue(),
        ).setMethodCallHandler { call, result ->
            result.success(gamepad.send(call.arguments as ByteArray))
        }
    }

    override fun onStart() {
        super.onStart()
        gamepad.start()
    }

    override fun onStop() {
        gamepad.stop()
        super.onStop()
    }

    override fun dispatchTouchEvent(event: MotionEvent): Boolean {
        releaseLostFingers(event)
        if (event.actionMasked == MotionEvent.ACTION_DOWN) {
            // Deliver touches as they happen instead of batching them once per frame.
            window.decorView.requestUnbufferedDispatch(event)
        }
        return super.dispatchTouchEvent(event)
    }

    /**
     * Lets go of any control whose finger has left the screen without Android saying so.
     *
     * Every event lists all the fingers on the screen, so a finger that was there before
     * and isn't listed now is gone. Without this its button would stay pressed in the game.
     */
    private fun releaseLostFingers(event: MotionEvent) {
        val listed = (0 until event.pointerCount).map(event::getPointerId)
        // ACTION_DOWN starts from an empty screen, so nothing from before it can remain.
        val lost = if (event.actionMasked == MotionEvent.ACTION_DOWN) {
            fingers.toMap()
        } else {
            fingers - listed.toSet()
        }
        if (lost.isNotEmpty()) {
            val cancel = MotionEvent.obtain(
                event.downTime,
                event.eventTime,
                MotionEvent.ACTION_CANCEL,
                lost.size,
                lost.values.map { it.first }.toTypedArray(),
                lost.values.map { it.second }.toTypedArray(),
                0, 0, 1f, 1f, event.deviceId, 0, event.source, 0,
            )
            // Straight to Flutter: going through the window would end the other touches too.
            findViewById<View>(FLUTTER_VIEW_ID)?.onTouchEvent(cancel)
            cancel.recycle()
            fingers -= lost.keys
        }

        listed.forEachIndexed { index, id ->
            fingers[id] = Pair(
                PointerProperties().also { event.getPointerProperties(index, it) },
                PointerCoords().also { event.getPointerCoords(index, it) },
            )
        }
        when (event.actionMasked) {
            MotionEvent.ACTION_POINTER_UP -> fingers -= listed[event.actionIndex]
            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> fingers.clear()
        }
    }

    private fun requestBluetoothPermission() {
        val missing = HidGamepad.requiredPermissions
        if (missing.isEmpty() || gamepad.hasPermission()) {
            gamepad.refresh()
            return
        }
        // After two refusals Android stops showing the dialog, so open the app's settings.
        if (askedForPermission && missing.none { shouldShowRequestPermissionRationale(it) }) {
            startActivity(
                Intent(
                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                    Uri.fromParts("package", packageName, null),
                ),
            )
            return
        }
        askedForPermission = true
        requestPermissions(missing.toTypedArray(), PERMISSION_REQUEST)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == PERMISSION_REQUEST) gamepad.refresh()
    }

    @SuppressLint("MissingPermission")
    private fun launch(intent: Intent) {
        if (gamepad.hasPermission()) startActivity(intent)
    }

    private companion object {
        const val PERMISSION_REQUEST = 1
        const val KEY_LAYOUT = "layout"
    }
}
