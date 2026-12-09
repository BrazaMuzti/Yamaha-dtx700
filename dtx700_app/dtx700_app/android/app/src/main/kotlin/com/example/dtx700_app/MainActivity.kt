package com.example.dtx700_app

import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.hardware.usb.UsbConstants
import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbDeviceConnection
import android.hardware.usb.UsbEndpoint
import android.hardware.usb.UsbInterface
import android.hardware.usb.UsbManager
import android.media.midi.MidiDevice
import android.media.midi.MidiDeviceInfo
import android.media.midi.MidiInputPort
import android.media.midi.MidiManager
import android.media.midi.MidiOutputPort
import android.media.midi.MidiReceiver
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.atomic.AtomicBoolean

class MainActivity : FlutterActivity() {
    companion object {
        private const val TAG = "DTX700Midi"
        private const val METHOD_CHANNEL = "dtx700_studio/midi"
        private const val EVENT_CHANNEL = "dtx700_studio/midi_rx"
        private const val ACTION_USB_PERMISSION = "com.example.dtx700_app.USB_PERMISSION"
        private const val YAMAHA_VENDOR_ID = 0x0499 // 1177
    }

    private val mainHandler = Handler(Looper.getMainLooper())
    private var eventSink: EventChannel.EventSink? = null

    // Standard Android MidiManager state
    private var inDevice: MidiDevice? = null
    private var outDevice: MidiDevice? = null
    private var activeInputPort: MidiInputPort? = null
    private var activeOutputPort: MidiOutputPort? = null
    private var activeReceiver: MidiReceiver? = null

    // USB OTG Raw Bulk Endpoint fallback state (handles Yamaha 0x0499 vendor-class devices)
    private var usbConnection: UsbDeviceConnection? = null
    private var usbInterface: UsbInterface? = null
    private var usbInEndpoint: UsbEndpoint? = null
    private var usbOutEndpoint: UsbEndpoint? = null
    private var usbConnectedDeviceId: Int? = null
    private var usbInActive = false
    private var usbOutActive = false
    private val usbReaderRunning = AtomicBoolean(false)
    private var usbReaderThread: Thread? = null

    private var usbReceiverRegistered = false

    // Pending connect callback waiting for Android USB Permission dialog
    private var pendingUsbDeviceId: Int? = null
    private var pendingUsbIfaceIdx: Int = 0
    private var pendingUsbOpenIn: Boolean = false
    private var pendingUsbOpenOut: Boolean = false
    private var pendingUsbResult: MethodChannel.Result? = null

    private val usbBroadcastReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            when (intent.action) {
                ACTION_USB_PERMISSION -> {
                    val device = extractUsbDevice(intent)
                    val granted = intent.getBooleanExtra(UsbManager.EXTRA_PERMISSION_GRANTED, false)
                    Log.i(TAG, "USB permission result: device=${device?.productName} granted=$granted")
                    val pendingRes = pendingUsbResult
                    val targetId = pendingUsbDeviceId
                    val targetIface = pendingUsbIfaceIdx
                    val openIn = pendingUsbOpenIn
                    val openOut = pendingUsbOpenOut
                    pendingUsbResult = null
                    pendingUsbDeviceId = null

                    if (pendingRes != null) {
                        if (granted && device != null && (targetId == null || device.deviceId == targetId)) {
                            openUsbRawEndpoints(device, targetIface, openIn, openOut, pendingRes)
                        } else {
                            pendingRes.error(
                                "USB_PERMISSION_DENIED",
                                "Izin akses USB OTG untuk ${device?.productName ?: "YAMAHA DTX700"} ditolak pengguna.",
                                null
                            )
                        }
                    }
                }
                UsbManager.ACTION_USB_DEVICE_ATTACHED -> {
                    val device = extractUsbDevice(intent)
                    if (device != null && isMidiOrYamahaUsb(device)) {
                        Log.i(TAG, "USB MIDI device attached: ${device.productName} (VID=0x${device.vendorId.toString(16)})")
                        requestUsbPermissionIfNeeded(device)
                    }
                }
                UsbManager.ACTION_USB_DEVICE_DETACHED -> {
                    val device = extractUsbDevice(intent)
                    if (device != null && device.deviceId == usbConnectedDeviceId) {
                        Log.i(TAG, "USB MIDI device detached: ${device.productName}")
                        closeUsbRawConnection()
                    }
                }
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun extractUsbDevice(intent: Intent): UsbDevice? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(UsbManager.EXTRA_DEVICE, UsbDevice::class.java)
        } else {
            intent.getParcelableExtra(UsbManager.EXTRA_DEVICE)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        try {
            registerUsbReceiver()
        } catch (e: Exception) {
            Log.w(TAG, "USB receiver registration skipped on this device: ${e.message}")
        }
        try {
            // Auto-request permission for any already-connected Yamaha DTX700 USB OTG device
            autoPromptYamahaUsbPermission()
        } catch (e: Exception) {
            Log.w(TAG, "Auto USB permission check skipped: ${e.message}")
        }

        EventChannel(flutterEngine.dartExecutor.binaryMessenger, EVENT_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    eventSink = events
                }

                override fun onCancel(arguments: Any?) {
                    eventSink = null
                }
            })

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler { call, result ->
                try {
                    when (call.method) {
                        "listPorts" -> result.success(listMidiPorts())
                        "connectIn" -> {
                            val id = call.argument<String>("id")
                            if (id.isNullOrEmpty()) {
                                result.error("INVALID_ARGS", "Missing MIDI IN port id.", null)
                            } else {
                                connectPort(id, openIn = true, openOut = false, result = result)
                            }
                        }
                        "connectOut" -> {
                            val id = call.argument<String>("id")
                            if (id.isNullOrEmpty()) {
                                result.error("INVALID_ARGS", "Missing MIDI OUT port id.", null)
                            } else {
                                connectPort(id, openIn = false, openOut = true, result = result)
                            }
                        }
                        "connect" -> {
                            val id = call.argument<String>("id")
                            if (id.isNullOrEmpty()) {
                                result.error("INVALID_ARGS", "Missing MIDI port id.", null)
                            } else {
                                connectPort(id, openIn = true, openOut = true, result = result)
                            }
                        }
                        "disconnectIn" -> {
                            disconnectIn()
                            result.success(true)
                        }
                        "disconnectOut" -> {
                            disconnectOut()
                            result.success(true)
                        }
                        "disconnect" -> {
                            disconnectIn()
                            disconnectOut()
                            result.success(true)
                        }
                        "send" -> {
                            val bytes = call.argument<ByteArray>("bytes")
                            if (bytes == null) {
                                result.error("INVALID_ARGS", "Missing MIDI bytes.", null)
                            } else {
                                sendMidiBytes(bytes, result)
                            }
                        }
                        else -> result.notImplemented()
                    }
                } catch (e: Exception) {
                    Log.w(TAG, "MIDI method channel error (${call.method}): ${e.message}")
                    result.error("MIDI_ERROR", e.message ?: "Android MIDI/USB error.", null)
                }
            }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        try {
            if (intent.action == UsbManager.ACTION_USB_DEVICE_ATTACHED) {
                val device = extractUsbDevice(intent)
                if (device != null && isMidiOrYamahaUsb(device)) {
                    requestUsbPermissionIfNeeded(device)
                }
            }
        } catch (e: Exception) {
            Log.w(TAG, "onNewIntent USB attach error: ${e.message}")
        }
    }

    override fun onDestroy() {
        unregisterUsbReceiver()
        disconnectIn()
        disconnectOut()
        closeUsbRawConnection()
        super.onDestroy()
    }

    private fun registerUsbReceiver() {
        if (usbReceiverRegistered) return
        val filter = IntentFilter().apply {
            addAction(ACTION_USB_PERMISSION)
            addAction(UsbManager.ACTION_USB_DEVICE_ATTACHED)
            addAction(UsbManager.ACTION_USB_DEVICE_DETACHED)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            registerReceiver(usbBroadcastReceiver, filter, Context.RECEIVER_NOT_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            registerReceiver(usbBroadcastReceiver, filter)
        }
        usbReceiverRegistered = true
    }

    private fun unregisterUsbReceiver() {
        if (!usbReceiverRegistered) return
        try {
            unregisterReceiver(usbBroadcastReceiver)
        } catch (_: Exception) {}
        usbReceiverRegistered = false
    }

    private fun usbManager(): UsbManager? = try {
        getSystemService(Context.USB_SERVICE) as? UsbManager
    } catch (_: Exception) {
        null
    }

    private fun midiManager(): MidiManager? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.M) return null
        return try {
            getSystemService(Context.MIDI_SERVICE) as? MidiManager
        } catch (_: Exception) {
            null
        }
    }

    private fun isMidiOrYamahaUsb(device: UsbDevice): Boolean {
        if (device.vendorId == YAMAHA_VENDOR_ID) return true
        for (i in 0 until device.interfaceCount) {
            val iface = device.getInterface(i)
            if (iface.interfaceClass == UsbConstants.USB_CLASS_AUDIO && iface.interfaceSubclass == 3) {
                return true
            }
        }
        return false
    }

    private fun findBulkMidiInterface(device: UsbDevice): Pair<Int, Pair<UsbEndpoint?, UsbEndpoint?>>? {
        // Pass 1: Standard USB Audio/MIDI Streaming interface (class 1, subclass 3)
        for (i in 0 until device.interfaceCount) {
            val iface = device.getInterface(i)
            if (iface.interfaceClass == UsbConstants.USB_CLASS_AUDIO && iface.interfaceSubclass == 3) {
                val eps = extractBulkEndpoints(iface)
                if (eps.first != null || eps.second != null) return i to eps
            }
        }
        // Pass 2: Yamaha vendor-specific interface (0xFF) with Bulk IN/OUT endpoints
        if (device.vendorId == YAMAHA_VENDOR_ID) {
            for (i in 0 until device.interfaceCount) {
                val iface = device.getInterface(i)
                val eps = extractBulkEndpoints(iface)
                if (eps.first != null || eps.second != null) return i to eps
            }
        }
        return null
    }

    private fun extractBulkEndpoints(iface: UsbInterface): Pair<UsbEndpoint?, UsbEndpoint?> {
        var inEp: UsbEndpoint? = null
        var outEp: UsbEndpoint? = null
        for (e in 0 until iface.endpointCount) {
            val ep = iface.getEndpoint(e)
            if (ep.type == UsbConstants.USB_ENDPOINT_XFER_BULK) {
                if (ep.direction == UsbConstants.USB_DIR_IN && inEp == null) {
                    inEp = ep
                } else if (ep.direction == UsbConstants.USB_DIR_OUT && outEp == null) {
                    outEp = ep
                }
            }
        }
        return inEp to outEp
    }

    private fun buildPermissionPendingIntent(): PendingIntent {
        val intent = Intent(ACTION_USB_PERMISSION).setPackage(packageName)
        val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        return PendingIntent.getBroadcast(this, 0, intent, flags)
    }

    private fun requestUsbPermissionIfNeeded(device: UsbDevice) {
        try {
            val um = usbManager() ?: return
            if (!um.hasPermission(device)) {
                Log.i(TAG, "Requesting Android USB permission for ${device.productName} (VID=0x${device.vendorId.toString(16)})")
                um.requestPermission(device, buildPermissionPendingIntent())
            }
        } catch (e: Exception) {
            Log.w(TAG, "USB permission request failed safely: ${e.message}")
        }
    }

    private fun autoPromptYamahaUsbPermission() {
        try {
            val um = usbManager() ?: return
            for (dev in um.deviceList.values) {
                if (isMidiOrYamahaUsb(dev) && !um.hasPermission(dev)) {
                    um.requestPermission(dev, buildPermissionPendingIntent())
                    break
                }
            }
        } catch (e: Exception) {
            Log.w(TAG, "USB device scan skipped safely: ${e.message}")
        }
    }

    @Suppress("DEPRECATION")
    private fun queryDevices(manager: MidiManager): List<MidiDeviceInfo> {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                manager.getDevicesForTransport(MidiManager.TRANSPORT_MIDI_BYTE_STREAM).toList()
            } else {
                manager.devices.toList()
            }
        } catch (e: Exception) {
            Log.w(TAG, "MidiManager device query failed safely: ${e.message}")
            emptyList()
        }
    }

    private fun listMidiPorts(): List<Map<String, Any>> {
        val ports = mutableListOf<Map<String, Any>>()

        // 1. Standard Android MidiManager ports (`android.media.midi`)
        try {
            val manager = midiManager()
            if (manager != null) {
                for (info in queryDevices(manager)) {
                    val props = info.properties
                    val baseName = props.getString(MidiDeviceInfo.PROPERTY_NAME)
                        ?: props.getString(MidiDeviceInfo.PROPERTY_PRODUCT)
                        ?: "USB MIDI Device ${info.id}"

                    val inCount = info.inputPortCount
                    val outCount = info.outputPortCount
                    val total = maxOf(inCount, outCount)
                    for (portIdx in 0 until total) {
                        val portLabel = if (total > 1) "$baseName (Port ${portIdx + 1})" else baseName
                        ports.add(
                            mapOf(
                                "id" to "android:${info.id}:$portIdx",
                                "name" to portLabel,
                                "backend" to "Android MIDI",
                                "canInput" to (portIdx < outCount),
                                "canOutput" to (portIdx < inCount),
                            )
                        )
                    }
                }
            }
        } catch (e: Exception) {
            Log.w(TAG, "Android MIDI port listing skipped safely: ${e.message}")
        }

        // 2. USB OTG Raw Bulk Endpoint ports (Yamaha 0x0499 & USB-MIDI class devices)
        try {
            val um = usbManager()
            if (um != null) {
                for (dev in um.deviceList.values) {
                    if (!isMidiOrYamahaUsb(dev)) continue
                    val found = findBulkMidiInterface(dev) ?: continue
                    val ifaceIdx = found.first
                    val (inEp, outEp) = found.second
                    val rawLabel = dev.productName?.takeIf { it.isNotBlank() }
                        ?: if (dev.vendorId == YAMAHA_VENDOR_ID) "YAMAHA DTX700" else "USB MIDI (${dev.deviceName})"
                    val permTag = if (um.hasPermission(dev)) "" else " [Perlu Izin USB]"
                    ports.add(
                        mapOf(
                            "id" to "usbraw:${dev.deviceId}:$ifaceIdx",
                            "name" to "$rawLabel [USB OTG Raw]$permTag",
                            "backend" to "Android USB Raw",
                            "canInput" to (inEp != null),
                            "canOutput" to (outEp != null),
                        )
                    )
                }
            }
        } catch (e: Exception) {
            Log.w(TAG, "Android USB OTG device listing skipped safely: ${e.message}")
        }

        return ports
    }

    private fun connectPort(
        portId: String,
        openIn: Boolean,
        openOut: Boolean,
        result: MethodChannel.Result
    ) {
        if (portId.startsWith("usbraw:")) {
            connectUsbRawPort(portId, openIn, openOut, result)
            return
        }

        val manager = midiManager()
        if (manager == null) {
            result.error("UNSUPPORTED", "Android MIDI API requires Android 6.0+.", null)
            return
        }

        val parts = portId.split(":")
        if (parts.size != 3 || parts[0] != "android") {
            result.error("INVALID_ARGS", "Invalid Android MIDI port id: $portId", null)
            return
        }
        val deviceId = parts[1].toIntOrNull()
        val portIndex = parts[2].toIntOrNull()
        if (deviceId == null || portIndex == null) {
            result.error("INVALID_ARGS", "Invalid Android MIDI port id: $portId", null)
            return
        }

        val targetInfo = queryDevices(manager).firstOrNull { it.id == deviceId }
        if (targetInfo == null) {
            result.error("NOT_FOUND", "Perangkat USB MIDI tidak ditemukan / terputus.", null)
            return
        }

        if (openIn) disconnectIn()
        if (openOut) disconnectOut()

        manager.openDevice(targetInfo, { device ->
            if (device == null) {
                result.error("CONNECT_FAILED", "Gagal membuka perangkat Android MIDI.", null)
                return@openDevice
            }
            try {
                if (openOut && portIndex < targetInfo.inputPortCount) {
                    outDevice = device
                    activeInputPort = device.openInputPort(portIndex)
                }
                if (openIn && portIndex < targetInfo.outputPortCount) {
                    inDevice = device
                    val outPort = device.openOutputPort(portIndex)
                    val receiver = object : MidiReceiver() {
                        override fun onSend(
                            msg: ByteArray,
                            offset: Int,
                            count: Int,
                            timestamp: Long
                        ) {
                            if (count <= 0) return
                            val slice = msg.copyOfRange(offset, offset + count)
                            mainHandler.post {
                                eventSink?.success(slice)
                            }
                        }
                    }
                    outPort?.connect(receiver)
                    activeOutputPort = outPort
                    activeReceiver = receiver
                }
                result.success(true)
            } catch (e: Exception) {
                if (openIn) disconnectIn()
                if (openOut) disconnectOut()
                result.error("CONNECT_FAILED", e.message ?: "Gagal membuka port MIDI.", null)
            }
        }, mainHandler)
    }

    private fun connectUsbRawPort(
        portId: String,
        openIn: Boolean,
        openOut: Boolean,
        result: MethodChannel.Result
    ) {
        val um = usbManager()
        if (um == null) {
            result.error("UNSUPPORTED", "Android USB Host Service tidak tersedia.", null)
            return
        }
        val parts = portId.split(":")
        if (parts.size != 3 || parts[0] != "usbraw") {
            result.error("INVALID_ARGS", "Invalid USB Raw port id: $portId", null)
            return
        }
        val devId = parts[1].toIntOrNull()
        val ifaceIdx = parts[2].toIntOrNull()
        if (devId == null || ifaceIdx == null) {
            result.error("INVALID_ARGS", "Invalid USB Raw port id: $portId", null)
            return
        }
        val device = um.deviceList.values.firstOrNull { it.deviceId == devId }
        if (device == null) {
            result.error("NOT_FOUND", "Perangkat USB OTG tidak ditemukan. Pastikan kabel OTG terpasang.", null)
            return
        }
        if (!um.hasPermission(device)) {
            pendingUsbDeviceId = devId
            pendingUsbIfaceIdx = ifaceIdx
            pendingUsbOpenIn = openIn
            pendingUsbOpenOut = openOut
            pendingUsbResult = result
            um.requestPermission(device, buildPermissionPendingIntent())
            return
        }
        openUsbRawEndpoints(device, ifaceIdx, openIn, openOut, result)
    }

    private fun openUsbRawEndpoints(
        device: UsbDevice,
        ifaceIdx: Int,
        openIn: Boolean,
        openOut: Boolean,
        result: MethodChannel.Result
    ) {
        val um = usbManager()
        if (um == null) {
            result.error("UNSUPPORTED", "Android USB Host Service tidak tersedia.", null)
            return
        }
        try {
            if (openIn) disconnectMidiManagerIn()
            if (openOut) disconnectMidiManagerOut()

            // Reuse existing USB raw connection if connecting second direction on same device
            if (usbConnection == null || usbConnectedDeviceId != device.deviceId) {
                closeUsbRawConnection()
                if (ifaceIdx < 0 || ifaceIdx >= device.interfaceCount) {
                    result.error("NOT_FOUND", "Interface USB MIDI tidak ditemukan.", null)
                    return
                }
                val iface = device.getInterface(ifaceIdx)
                val (inEp, outEp) = extractBulkEndpoints(iface)
                val conn = um.openDevice(device)
                if (conn == null) {
                    result.error("CONNECT_FAILED", "Gagal membuka koneksi USB Host ke ${device.productName}.", null)
                    return
                }
                if (!conn.claimInterface(iface, true)) {
                    conn.close()
                    result.error("CONNECT_FAILED", "Gagal claim interface USB MIDI pada ${device.productName}.", null)
                    return
                }
                usbConnection = conn
                usbInterface = iface
                usbInEndpoint = inEp
                usbOutEndpoint = outEp
                usbConnectedDeviceId = device.deviceId
            }

            if (openIn) {
                usbInActive = true
                startUsbBulkReaderLoop()
            }
            if (openOut) {
                usbOutActive = true
            }
            result.success(true)
        } catch (e: Exception) {
            closeUsbRawConnection()
            result.error("CONNECT_FAILED", e.message ?: "Gagal membuka USB OTG MIDI.", null)
        }
    }

    private fun startUsbBulkReaderLoop() {
        val conn = usbConnection ?: return
        val inEp = usbInEndpoint ?: return
        if (usbReaderRunning.getAndSet(true)) return

        val maxPacket = maxOf(64, inEp.maxPacketSize)
        usbReaderThread = Thread {
            val buf = ByteArray(maxPacket)
            while (usbReaderRunning.get()) {
                val read = try {
                    conn.bulkTransfer(inEp, buf, buf.size, 80)
                } catch (_: Exception) {
                    -1
                }
                if (read >= 4) {
                    val decoded = decodeUsbMidiPackets(buf, read)
                    if (decoded.isNotEmpty()) {
                        mainHandler.post {
                            eventSink?.success(decoded)
                        }
                    }
                }
            }
        }.apply {
            name = "DTX700-UsbMidiRx"
            isDaemon = true
            start()
        }
    }

    private fun stopUsbBulkReaderLoop() {
        usbReaderRunning.set(false)
        try {
            usbReaderThread?.join(150)
        } catch (_: Exception) {}
        usbReaderThread = null
    }

    private fun closeUsbRawConnection() {
        stopUsbBulkReaderLoop()
        usbInActive = false
        usbOutActive = false
        try {
            usbInterface?.let { usbConnection?.releaseInterface(it) }
        } catch (_: Exception) {}
        try {
            usbConnection?.close()
        } catch (_: Exception) {}
        usbConnection = null
        usbInterface = null
        usbInEndpoint = null
        usbOutEndpoint = null
        usbConnectedDeviceId = null
    }

    private fun disconnectMidiManagerIn() {
        try {
            activeReceiver?.let { rx -> activeOutputPort?.disconnect(rx) }
        } catch (_: Exception) {}
        try {
            activeOutputPort?.close()
        } catch (_: Exception) {}
        if (inDevice != null && inDevice != outDevice) {
            try {
                inDevice?.close()
            } catch (_: Exception) {}
        }
        activeReceiver = null
        activeOutputPort = null
        inDevice = null
    }

    private fun disconnectMidiManagerOut() {
        try {
            activeInputPort?.close()
        } catch (_: Exception) {}
        if (outDevice != null && outDevice != inDevice) {
            try {
                outDevice?.close()
            } catch (_: Exception) {}
        }
        activeInputPort = null
        outDevice = null
    }

    private fun disconnectIn() {
        disconnectMidiManagerIn()
        usbInActive = false
        stopUsbBulkReaderLoop()
        if (!usbOutActive) {
            closeUsbRawConnection()
        }
    }

    private fun disconnectOut() {
        disconnectMidiManagerOut()
        usbOutActive = false
        if (!usbInActive) {
            closeUsbRawConnection()
        }
    }

    private fun sendMidiBytes(bytes: ByteArray, result: MethodChannel.Result) {
        val midiPort = activeInputPort
        if (midiPort != null) {
            try {
                midiPort.send(bytes, 0, bytes.size)
                result.success(true)
            } catch (e: Exception) {
                result.error("WRITE_FAILED", e.message ?: "Failed to send MIDI data.", null)
            }
            return
        }

        val conn = usbConnection
        val outEp = usbOutEndpoint
        if (usbOutActive && conn != null && outEp != null) {
            try {
                val packets = encodeUsbMidiPackets(bytes)
                val maxChunk = maxOf(64, (outEp.maxPacketSize / 4) * 4)
                var offset = 0
                while (offset < packets.size) {
                    val len = minOf(maxChunk, packets.size - offset)
                    val slice = packets.copyOfRange(offset, offset + len)
                    val sent = conn.bulkTransfer(outEp, slice, slice.size, 500)
                    if (sent < 0) {
                        result.error("WRITE_FAILED", "USB Bulk transfer gagal (rc=$sent).", null)
                        return
                    }
                    offset += len
                }
                result.success(true)
            } catch (e: Exception) {
                result.error("WRITE_FAILED", e.message ?: "Gagal mengirim paket USB-MIDI.", null)
            }
            return
        }

        result.error("NOT_CONNECTED", "Tidak ada port USB MIDI OUT yang terhubung.", null)
    }

    /** Decode USB-MIDI 1.0 4-byte Event Packets into raw MIDI bytes. */
    private fun decodeUsbMidiPackets(buf: ByteArray, len: Int): ByteArray {
        val out = ByteArrayOutputStream(len)
        var i = 0
        while (i + 3 < len) {
            val cin = buf[i].toInt() and 0x0F
            when (cin) {
                0x05, 0x0F -> out.write(buf[i + 1].toInt() and 0xFF)
                0x02, 0x06, 0x0C, 0x0D -> {
                    out.write(buf[i + 1].toInt() and 0xFF)
                    out.write(buf[i + 2].toInt() and 0xFF)
                }
                0x03, 0x04, 0x07, 0x08, 0x09, 0x0A, 0x0B, 0x0E -> {
                    out.write(buf[i + 1].toInt() and 0xFF)
                    out.write(buf[i + 2].toInt() and 0xFF)
                    out.write(buf[i + 3].toInt() and 0xFF)
                }
            }
            i += 4
        }
        return out.toByteArray()
    }

    /** Encode raw MIDI stream (Channel, Real-Time, Common, & arbitrary-length SysEx) into USB-MIDI 1.0 4-byte packets. */
    private fun encodeUsbMidiPackets(bytes: ByteArray): ByteArray {
        val out = ByteArrayOutputStream((bytes.size * 4) / 3 + 8)
        var i = 0
        val n = bytes.size
        while (i < n) {
            val b = bytes[i].toInt() and 0xFF
            if (b == 0xF0) {
                // SysEx packetization (CIN 0x04 continue, 0x05/0x06/0x07 end)
                val sysex = mutableListOf<Int>()
                sysex.add(0xF0)
                i++
                while (i < n) {
                    val sb = bytes[i].toInt() and 0xFF
                    sysex.add(sb)
                    i++
                    if (sb == 0xF7) break
                }
                if (sysex.last() != 0xF7) sysex.add(0xF7)
                var pos = 0
                while (pos < sysex.size) {
                    val rem = sysex.size - pos
                    when {
                        rem > 3 -> {
                            out.write(0x04)
                            out.write(sysex[pos])
                            out.write(sysex[pos + 1])
                            out.write(sysex[pos + 2])
                            pos += 3
                        }
                        rem == 3 -> {
                            out.write(0x07)
                            out.write(sysex[pos])
                            out.write(sysex[pos + 1])
                            out.write(sysex[pos + 2])
                            pos += 3
                        }
                        rem == 2 -> {
                            out.write(0x06)
                            out.write(sysex[pos])
                            out.write(sysex[pos + 1])
                            out.write(0x00)
                            pos += 2
                        }
                        else -> {
                            out.write(0x05)
                            out.write(sysex[pos])
                            out.write(0x00)
                            out.write(0x00)
                            pos += 1
                        }
                    }
                }
            } else if (b >= 0xF8) {
                // Single-byte Real-Time (Clock, Start, Continue, Stop, Active Sensing)
                out.write(0x0F)
                out.write(b)
                out.write(0x00)
                out.write(0x00)
                i++
            } else if (b == 0xF6) {
                out.write(0x05)
                out.write(b)
                out.write(0x00)
                out.write(0x00)
                i++
            } else if (b == 0xF1 || b == 0xF3) {
                val d1 = if (i + 1 < n) bytes[i + 1].toInt() and 0x7F else 0
                out.write(0x02)
                out.write(b)
                out.write(d1)
                out.write(0x00)
                i += 2
            } else if (b == 0xF2) {
                val d1 = if (i + 1 < n) bytes[i + 1].toInt() and 0x7F else 0
                val d2 = if (i + 2 < n) bytes[i + 2].toInt() and 0x7F else 0
                out.write(0x03)
                out.write(b)
                out.write(d1)
                out.write(d2)
                i += 3
            } else if ((b and 0xF0) == 0xC0 || (b and 0xF0) == 0xD0) {
                val cin = (b ushr 4) and 0x0F
                val d1 = if (i + 1 < n) bytes[i + 1].toInt() and 0x7F else 0
                out.write(cin)
                out.write(b)
                out.write(d1)
                out.write(0x00)
                i += 2
            } else if (b >= 0x80 && b < 0xF0) {
                val cin = (b ushr 4) and 0x0F
                val d1 = if (i + 1 < n) bytes[i + 1].toInt() and 0x7F else 0
                val d2 = if (i + 2 < n) bytes[i + 2].toInt() and 0x7F else 0
                out.write(cin)
                out.write(b)
                out.write(d1)
                out.write(d2)
                i += 3
            } else {
                i++
            }
        }
        return out.toByteArray()
    }
}
