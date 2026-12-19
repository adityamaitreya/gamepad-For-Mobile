package com.btgamepad.gamepad

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothClass
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothHidDevice
import android.bluetooth.BluetoothHidDeviceAppSdpSettings
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log

/**
 * Makes this phone a Bluetooth HID game controller.
 *
 * The laptop talks to the phone's own Bluetooth radio, so every phone shows up
 * under its own MAC address and therefore as its own controller.
 *
 * Everything except [send] runs on the main thread.
 */
@SuppressLint("MissingPermission") // Every entry point checks hasPermission() first.
class HidGamepad(private val context: Context) {

    var onStateChanged: ((Map<String, Any?>) -> Unit)? = null

    private val adapter: BluetoothAdapter? =
        context.getSystemService(BluetoothManager::class.java)?.adapter
    private val prefs = context.getSharedPreferences("gamepad", Context.MODE_PRIVATE)
    private val main = Handler(Looper.getMainLooper())

    @Volatile private var hid: BluetoothHidDevice? = null
    @Volatile private var host: BluetoothDevice? = null
    @Volatile private var lastReport = NEUTRAL_REPORT

    private var pendingHost: BluetoothDevice? = null
    private var started = false
    private var proxyRequested = false
    private var registered = false
    private var unsupported = adapter == null
    private var error: String? = null

    // region lifecycle

    /** Android only lets a foreground app act as a HID device, so this follows the activity. */
    fun start() {
        if (started) return
        started = true
        context.registerReceiver(
            bluetoothReceiver,
            IntentFilter().apply {
                addAction(BluetoothAdapter.ACTION_STATE_CHANGED)
                addAction(BluetoothDevice.ACTION_BOND_STATE_CHANGED)
            },
        )
        refresh()
    }

    fun stop() {
        if (!started) return
        started = false
        main.removeCallbacksAndMessages(null)
        context.unregisterReceiver(bluetoothReceiver)
        if (hasPermission()) {
            hid?.let { proxy ->
                host?.let { proxy.sendReport(it, REPORT_ID, NEUTRAL_REPORT) }
                proxy.unregisterApp()
                adapter?.closeProfileProxy(BluetoothProfile.HID_DEVICE, proxy)
            }
        }
        clearConnection()
        hid = null
        proxyRequested = false
        emit()
    }

    /** Moves as far towards "registered" as permissions and the radio allow. */
    fun refresh() {
        if (started && hasPermission() && adapter?.isEnabled == true) {
            val proxy = hid
            if (proxy != null) {
                if (!registered) register(proxy)
            } else if (!proxyRequested) {
                proxyRequested = true
                if (!adapter.getProfileProxy(context, profileListener, BluetoothProfile.HID_DEVICE)) {
                    proxyRequested = false
                    unsupported = true
                }
            }
        }
        emit()
    }

    // endregion

    // region commands

    fun connect(address: String) {
        val proxy = hid ?: return
        if (!registered || !hasPermission()) return
        val device = adapter?.bondedDevices?.firstOrNull { it.address == address } ?: return
        if (device == host) return
        error = null
        pendingHost = device
        if (!proxy.connect(device)) {
            pendingHost = null
            error = CONNECT_FAILED
        }
        emit()
    }

    fun disconnect() {
        if (!hasPermission()) return
        // Forget the host so the app doesn't reconnect on its own straight away.
        prefs.edit().remove(KEY_LAST_HOST).apply()
        (host ?: pendingHost)?.let { hid?.disconnect(it) }
    }

    /** Called from a background thread for every input change. */
    fun send(report: ByteArray): Boolean {
        if (report.size != NEUTRAL_REPORT.size) return false
        lastReport = report
        val device = host ?: return false
        return try {
            hid?.sendReport(device, REPORT_ID, report) ?: false
        } catch (e: SecurityException) {
            Log.w(TAG, "Bluetooth permission was revoked", e)
            false
        }
    }

    // endregion

    private fun register(proxy: BluetoothHidDevice) {
        val sdp = BluetoothHidDeviceAppSdpSettings(
            "Gamepad",
            "Phone game controller",
            "Gamepad",
            BluetoothHidDevice.SUBCLASS2_GAMEPAD,
            REPORT_DESCRIPTOR,
        )
        if (!proxy.registerApp(sdp, null, null, context.mainExecutor, hidCallback)) {
            error = "Android refused to start gamepad mode. Close any other app that " +
                "turns the phone into a keyboard, mouse or gamepad, then reopen this one."
        }
    }

    private fun clearConnection() {
        registered = false
        host = null
        pendingHost = null
        lastReport = NEUTRAL_REPORT
    }

    private val profileListener = object : BluetoothProfile.ServiceListener {
        override fun onServiceConnected(profile: Int, proxy: BluetoothProfile) {
            if (!started) {
                adapter?.closeProfileProxy(profile, proxy)
                return
            }
            hid = proxy as BluetoothHidDevice
            refresh()
        }

        override fun onServiceDisconnected(profile: Int) {
            hid = null
            proxyRequested = false
            clearConnection()
            emit()
        }
    }

    private val hidCallback = object : BluetoothHidDevice.Callback() {
        override fun onAppStatusChanged(pluggedDevice: BluetoothDevice?, isRegistered: Boolean) {
            Log.i(TAG, "registered=$isRegistered")
            if (!started) return
            if (isRegistered) {
                registered = true
                error = null
                prefs.getString(KEY_LAST_HOST, null)?.let { connect(it) }
            } else {
                clearConnection()
            }
            emit()
        }

        override fun onConnectionStateChanged(device: BluetoothDevice, state: Int) {
            Log.i(TAG, "connection state=$state")
            if (!started) return
            when (state) {
                BluetoothProfile.STATE_CONNECTED -> {
                    host = device
                    pendingHost = null
                    error = null
                    prefs.edit().putString(KEY_LAST_HOST, device.address).apply()
                    hid?.sendReport(device, REPORT_ID, lastReport)
                }
                BluetoothProfile.STATE_CONNECTING -> pendingHost = device
                BluetoothProfile.STATE_DISCONNECTED -> {
                    if (device == pendingHost && host == null) error = CONNECT_FAILED
                    if (device == host) host = null
                    if (device == pendingHost) pendingHost = null
                }
            }
            emit()
        }

        override fun onGetReport(device: BluetoothDevice, type: Byte, id: Byte, bufferSize: Int) {
            if (type == BluetoothHidDevice.REPORT_TYPE_INPUT && id.toInt() == REPORT_ID) {
                hid?.replyReport(device, type, id, lastReport)
            } else {
                hid?.reportError(device, BluetoothHidDevice.ERROR_RSP_INVALID_RPT_ID)
            }
        }

        override fun onSetReport(device: BluetoothDevice, type: Byte, id: Byte, data: ByteArray) {
            hid?.reportError(device, BluetoothHidDevice.ERROR_RSP_UNSUPPORTED_REQ)
        }
    }

    private val bluetoothReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            when (intent.action) {
                BluetoothAdapter.ACTION_STATE_CHANGED -> {
                    if (adapter?.isEnabled != true) {
                        hid = null
                        proxyRequested = false
                        clearConnection()
                    }
                    refresh()
                }
                BluetoothDevice.ACTION_BOND_STATE_CHANGED -> {
                    emit()
                    val bond = intent.getIntExtra(BluetoothDevice.EXTRA_BOND_STATE, 0)
                    @Suppress("DEPRECATION")
                    val device =
                        intent.getParcelableExtra<BluetoothDevice>(BluetoothDevice.EXTRA_DEVICE)
                    if (bond == BluetoothDevice.BOND_BONDED && device != null && isComputer(device)) {
                        // The laptop normally connects by itself after pairing. If it
                        // hasn't by then, connect from this side.
                        main.postDelayed({
                            if (host == null && pendingHost == null) connect(device.address)
                        }, 3000)
                    }
                }
            }
        }
    }

    private fun isComputer(device: BluetoothDevice) =
        device.bluetoothClass?.majorDeviceClass == BluetoothClass.Device.Major.COMPUTER

    fun hasPermission(): Boolean =
        requiredPermissions.all {
            context.checkSelfPermission(it) == PackageManager.PERMISSION_GRANTED
        }

    fun emit() {
        val allowed = hasPermission()
        val current = host ?: pendingHost
        val bonded = if (allowed && adapter?.isEnabled == true) {
            adapter.bondedDevices.orEmpty()
        } else {
            emptySet()
        }
        onStateChanged?.invoke(
            mapOf(
                "supported" to !unsupported,
                "permission" to allowed,
                "bluetoothOn" to (adapter?.isEnabled == true),
                "registered" to registered,
                "connection" to when {
                    host != null -> "connected"
                    pendingHost != null -> "connecting"
                    else -> "disconnected"
                },
                "hostAddress" to current?.address,
                "hostName" to if (allowed) current?.let { it.name ?: it.address } else null,
                "error" to error,
                // Earbuds and watches can't use a gamepad, so only computers are listed.
                "hosts" to bonded.filter(::isComputer)
                    .sortedBy { it.name ?: it.address }
                    .map { mapOf("name" to (it.name ?: it.address), "address" to it.address) },
            ),
        )
    }

    companion object {
        private const val TAG = "HidGamepad"
        private const val KEY_LAST_HOST = "lastHost"
        private const val CONNECT_FAILED =
            "Couldn't connect. Check that Bluetooth is on at the laptop. If it still fails, " +
                "remove the pairing on both devices and pair again with this app open."

        private const val REPORT_ID = 1

        val requiredPermissions: List<String> =
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                listOf(
                    Manifest.permission.BLUETOOTH_CONNECT,
                    Manifest.permission.BLUETOOTH_ADVERTISE, // Needed to become discoverable.
                )
            } else {
                emptyList()
            }

        /** Sticks centred, triggers released, D-pad neutral (8), no buttons. */
        private val NEUTRAL_REPORT = ByteArray(13).also { it[10] = 8 }

        /**
         * Same axes and buttons, in the same order, as an Xbox pad under Linux, so
         * SDL, Steam and browsers recognise the layout. PadState.toReport() in
         * lib/pad_state.dart packs the matching 13 bytes.
         */
        private val REPORT_DESCRIPTOR = intArrayOf(
            0x05, 0x01,             // Usage Page (Generic Desktop)
            0x09, 0x05,             // Usage (Game Pad)
            0xA1, 0x01,             // Collection (Application)
            0x85, REPORT_ID,        //   Report ID

            // Sticks: X, Y (left) and Rx, Ry (right), signed 16 bit
            0x09, 0x30,             //   Usage (X)
            0x09, 0x31,             //   Usage (Y)
            0x09, 0x33,             //   Usage (Rx)
            0x09, 0x34,             //   Usage (Ry)
            0x16, 0x01, 0x80,       //   Logical Minimum (-32767)
            0x26, 0xFF, 0x7F,       //   Logical Maximum (32767)
            0x75, 0x10,             //   Report Size (16)
            0x95, 0x04,             //   Report Count (4)
            0x81, 0x02,             //   Input (Data, Variable, Absolute)

            // Triggers: Z (left) and Rz (right), 0-255
            0x09, 0x32,             //   Usage (Z)
            0x09, 0x35,             //   Usage (Rz)
            0x15, 0x00,             //   Logical Minimum (0)
            0x26, 0xFF, 0x00,       //   Logical Maximum (255)
            0x75, 0x08,             //   Report Size (8)
            0x95, 0x02,             //   Report Count (2)
            0x81, 0x02,             //   Input (Data, Variable, Absolute)

            // D-pad: 0 = up, clockwise to 7 = up-left, 8 = released
            0x09, 0x39,             //   Usage (Hat switch)
            0x15, 0x00,             //   Logical Minimum (0)
            0x25, 0x07,             //   Logical Maximum (7)
            0x35, 0x00,             //   Physical Minimum (0)
            0x46, 0x3B, 0x01,       //   Physical Maximum (315)
            0x65, 0x14,             //   Unit (Degrees)
            0x75, 0x04,             //   Report Size (4)
            0x95, 0x01,             //   Report Count (1)
            0x81, 0x42,             //   Input (Data, Variable, Absolute, Null state)
            0x45, 0x00,             //   Physical Maximum (0)
            0x65, 0x00,             //   Unit (None)
            0x81, 0x03,             //   Input (Constant), 4 bits of padding

            // Buttons. The skipped numbers are C, Z, TL2 and TR2, which Xbox pads lack.
            0x05, 0x09,             //   Usage Page (Button)
            0x09, 0x01,             //   A
            0x09, 0x02,             //   B
            0x09, 0x04,             //   X
            0x09, 0x05,             //   Y
            0x09, 0x07,             //   LB
            0x09, 0x08,             //   RB
            0x09, 0x0B,             //   Select
            0x09, 0x0C,             //   Start
            0x09, 0x0D,             //   Guide
            0x09, 0x0E,             //   L3
            0x09, 0x0F,             //   R3
            0x15, 0x00,             //   Logical Minimum (0)
            0x25, 0x01,             //   Logical Maximum (1)
            0x75, 0x01,             //   Report Size (1)
            0x95, 0x0B,             //   Report Count (11)
            0x81, 0x02,             //   Input (Data, Variable, Absolute)
            0x95, 0x05,             //   Report Count (5)
            0x81, 0x03,             //   Input (Constant), 5 bits of padding
            0xC0,                   // End Collection
        ).map { it.toByte() }.toByteArray()
    }
}
