package com.rs.digital.cockpit

import android.annotation.SuppressLint
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.hardware.usb.UsbConstants
import android.hardware.usb.UsbDevice
import android.hardware.usb.UsbDeviceConnection
import android.hardware.usb.UsbManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import com.hoho.android.usbserial.driver.CdcAcmSerialDriver
import com.hoho.android.usbserial.driver.Ch34xSerialDriver
import com.hoho.android.usbserial.driver.Cp21xxSerialDriver
import com.hoho.android.usbserial.driver.FtdiSerialDriver
import com.hoho.android.usbserial.driver.ProlificSerialDriver
import com.hoho.android.usbserial.driver.UsbSerialDriver
import com.hoho.android.usbserial.driver.UsbSerialPort
import com.hoho.android.usbserial.driver.UsbSerialProber
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.util.Locale
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

/**
 * Puente nativo Android USB Host Serial (FTDI / Vgate vLinker FS, CH340, CP210x, PL2303, CDC)
 * para telemetría OBD-II ELM327 / STN sobre el canal `com.renaultsport.clio172/obd_usb`.
 */
class ObdUsbSerialBridge(
    private val context: Context,
) : MethodChannel.MethodCallHandler {

    companion object {
        const val CHANNEL_NAME = "com.renaultsport.clio172/obd_usb"
        private const val ACTION_USB_PERMISSION = "com.rs.digital.cockpit.USB_OBD_PERMISSION"
        private const val DEFAULT_BAUD_RATE = 115200
        private val AUTO_PROBE_BAUD_RATES = intArrayOf(115200, 500000, 38400, 230400, 9600)
        private const val PERMISSION_TIMEOUT_SEC = 25L
        private val DEDICATED_BRIDGE_VENDOR_IDS = setOf(
            0x0403, // FTDI (Vgate vLinker FS USB, OBDLink SX)
            0x1A86, // WCH CH340 / CH341
            0x10C4, // Silicon Labs CP210x
            0x067B, // Prolific PL2303
        )
        private val NON_OBD_USB_VENDOR_IDS = setOf(
            0x18D1, // Google / Android AOA
            0x04E8, // Samsung
            0x2717, // Xiaomi
            0x05C6, // Qualcomm
            0x0E8D, // MediaTek
            0x12D1, // Huawei
            0x22D9, // Oppo / Realme
            0x2A70, // OnePlus
            0x22B8, // Motorola
            0x05AC, // Apple
            0x0FCE, // Sony
            0x1004, // LG
            0x2D95, // Vivo
            0x19D2, // ZTE
            0x0BB4, // HTC
            0x0B05, // Asus
            0x17EF, // Lenovo
            0x2B0E, // Nothing
        )
    }

    private data class PendingPermissionRequest(
        val deviceId: Int,
        val latch: CountDownLatch,
        val granted: AtomicBoolean,
    )

    private val usbManager: UsbManager? = try {
        context.getSystemService(Context.USB_SERVICE) as? UsbManager
    } catch (_: Throwable) {
        null
    }
    private val mainHandler = Handler(Looper.getMainLooper())
    private val ioExecutor = Executors.newSingleThreadExecutor()
    private val connectExecutor = Executors.newSingleThreadExecutor()
    private val disconnectExecutor = Executors.newSingleThreadExecutor()
    private val connectGeneration = AtomicInteger(0)
    private val ioLock = Any()
    private val portStateLock = Any()
    private val portLifecycleLock = Any()

    private var methodChannel: MethodChannel? = null
    private var receiverRegistered = false

    @Volatile
    private var activePort: UsbSerialPort? = null
    @Volatile
    private var activeConnection: UsbDeviceConnection? = null
    @Volatile
    private var activePortGeneration: Int = 0
    @Volatile
    private var activeDeviceId: Int? = null
    @Volatile
    private var activeBaudRate: Int = DEFAULT_BAUD_RATE
    @Volatile
    private var activeDriver: UsbSerialDriver? = null
    @Volatile
    private var rxBufferDirty: Boolean = true
    @Volatile
    private var pendingPermission: PendingPermissionRequest? = null

    private val usbReceiver = object : BroadcastReceiver() {
        override fun onReceive(ctx: Context?, intent: Intent?) {
            val action = intent?.action ?: return
            val device: UsbDevice? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                intent.getParcelableExtra(UsbManager.EXTRA_DEVICE, UsbDevice::class.java)
            } else {
                @Suppress("DEPRECATION")
                intent.getParcelableExtra(UsbManager.EXTRA_DEVICE)
            }

            when (action) {
                ACTION_USB_PERMISSION -> {
                    val granted = intent.getBooleanExtra(UsbManager.EXTRA_PERMISSION_GRANTED, false)
                    val pending = pendingPermission
                    if (pending != null && (device == null || device.deviceId == pending.deviceId)) {
                        val hasPerm = try {
                            device != null && usbManager?.hasPermission(device) == true
                        } catch (_: Throwable) {
                            false
                        }
                        pending.granted.set(granted || hasPerm)
                        pending.latch.countDown()
                    }
                }
                UsbManager.ACTION_USB_DEVICE_ATTACHED -> {
                    if (device != null && isEligibleObdUsbDevice(device)) {
                        notifyDevicesChanged("attached", device.deviceId)
                    }
                }
                UsbManager.ACTION_USB_DEVICE_DETACHED -> {
                    if (device != null &&
                        (device.deviceId == activeDeviceId || isEligibleObdUsbDevice(device))
                    ) {
                        if (device.deviceId == activeDeviceId) {
                            val cancelGen = connectGeneration.incrementAndGet()
                            disconnectExecutor.execute {
                                closePort(cancelGen)
                            }
                        }
                        notifyDevicesChanged("detached", device.deviceId)
                    }
                }
            }
        }
    }

    @SuppressLint("UnspecifiedRegisterReceiverFlag")
    fun attach(messenger: BinaryMessenger) {
        methodChannel = MethodChannel(messenger, CHANNEL_NAME).apply {
            setMethodCallHandler(this@ObdUsbSerialBridge)
        }
        if (!receiverRegistered) {
            try {
                val filter = IntentFilter().apply {
                    addAction(ACTION_USB_PERMISSION)
                    addAction(UsbManager.ACTION_USB_DEVICE_ATTACHED)
                    addAction(UsbManager.ACTION_USB_DEVICE_DETACHED)
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                    context.registerReceiver(usbReceiver, filter, Context.RECEIVER_EXPORTED)
                } else {
                    context.registerReceiver(usbReceiver, filter)
                }
                receiverRegistered = true
            } catch (_: Exception) {
            }
        }
    }

    fun handleAttachedIntent(intent: Intent) {
        val device: UsbDevice? = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(UsbManager.EXTRA_DEVICE, UsbDevice::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra(UsbManager.EXTRA_DEVICE)
        }
        if (device != null && isEligibleObdUsbDevice(device)) {
            notifyDevicesChanged("attached", device.deviceId)
        }
    }

    fun dispose() {
        connectGeneration.incrementAndGet()
        pendingPermission?.latch?.countDown()
        closePort(Int.MAX_VALUE)
        if (receiverRegistered) {
            try {
                context.unregisterReceiver(usbReceiver)
            } catch (_: Exception) {
            }
            receiverRegistered = false
        }
        methodChannel?.setMethodCallHandler(null)
        methodChannel = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "listDevices" -> {
                result.success(queryUsbSerialDevices())
            }
            "connect" -> {
                val deviceId = call.argument<Number>("deviceId")?.toInt()
                val baudRate = call.argument<Number>("baudRate")?.toInt()
                val gen = connectGeneration.incrementAndGet()
                pendingPermission?.latch?.countDown()
                connectExecutor.execute {
                    try {
                        val info = connectUsbDevice(deviceId, baudRate, gen)
                        mainHandler.post { result.success(info) }
                    } catch (e: SecurityException) {
                        mainHandler.post {
                            result.error("USB_PERM_DENIED", e.message, null)
                        }
                    } catch (e: Exception) {
                        val msg = e.message ?: "Error abriendo puerto USB Serial"
                        val code = if (msg.startsWith("NO_USB_DEVICE")) {
                            "NO_USB_DEVICE"
                        } else {
                            "USB_CONNECT_ERR"
                        }
                        mainHandler.post { result.error(code, msg, null) }
                    }
                }
            }
            "sendCommand" -> {
                val command = call.argument<String>("command") ?: ""
                val timeoutMs = call.argument<Number>("timeoutMs")?.toInt() ?: 1200
                ioExecutor.execute {
                    try {
                        val raw = sendRawElmCommand(command, timeoutMs)
                        mainHandler.post { result.success(raw) }
                    } catch (e: Exception) {
                        mainHandler.post {
                            result.error("USB_IO_ERR", e.message, null)
                        }
                    }
                }
            }
            "upgradeStnBaudRate" -> {
                val targetBaudRate = call.argument<Number>("targetBaudRate")?.toInt() ?: 500000
                ioExecutor.execute {
                    try {
                        val res = upgradeStnBaudRateSync(targetBaudRate)
                        mainHandler.post { result.success(res) }
                    } catch (e: Exception) {
                        mainHandler.post {
                            result.error("USB_IO_ERR", e.message, null)
                        }
                    }
                }
            }
            "disconnect" -> {
                val cancelGen = connectGeneration.incrementAndGet()
                disconnectExecutor.execute {
                    closePort(cancelGen)
                    mainHandler.post { result.success(true) }
                }
            }
            else -> result.notImplemented()
        }
    }

    private fun notifyDevicesChanged(event: String, deviceId: Int?) {
        mainHandler.post {
            try {
                methodChannel?.invokeMethod(
                    "onUsbDevicesChanged",
                    mapOf(
                        "event" to event,
                        "deviceId" to deviceId,
                    ),
                )
            } catch (_: Exception) {
            }
        }
    }

    private fun driverNameFor(driver: UsbSerialDriver): String {
        return when (driver) {
            is FtdiSerialDriver -> "FTDI"
            is Ch34xSerialDriver -> "CH34x"
            is Cp21xxSerialDriver -> "CP210x"
            is ProlificSerialDriver -> "PL2303"
            is CdcAcmSerialDriver -> "CDC/ACM"
            else -> driver.javaClass.simpleName
        }
    }

    private fun driverPriorityRank(driver: UsbSerialDriver): Int {
        return when (driver) {
            is FtdiSerialDriver -> 0
            is Ch34xSerialDriver -> 1
            is Cp21xxSerialDriver -> 2
            is ProlificSerialDriver -> 3
            is CdcAcmSerialDriver -> 4
            else -> 5
        }
    }

    private fun isDedicatedBridgeVendor(device: UsbDevice): Boolean {
        return device.vendorId in DEDICATED_BRIDGE_VENDOR_IDS
    }

    private fun isLikelyNonObdUsbDevice(device: UsbDevice): Boolean {
        if (device.vendorId in NON_OBD_USB_VENDOR_IDS) {
            return true
        }
        if (device.vendorId == 0x18D1 && device.productId in 0x2D00..0x2D05) {
            return true
        }
        for (i in 0 until device.interfaceCount) {
            val ifaceClass = device.getInterface(i).interfaceClass
            if (ifaceClass == UsbConstants.USB_CLASS_MASS_STORAGE ||
                ifaceClass == UsbConstants.USB_CLASS_STILL_IMAGE ||
                ifaceClass == UsbConstants.USB_CLASS_AUDIO ||
                ifaceClass == UsbConstants.USB_CLASS_VIDEO ||
                ifaceClass == UsbConstants.USB_CLASS_WIRELESS_CONTROLLER
            ) {
                return true
            }
        }
        return false
    }

    private fun isEligibleObdUsbDevice(device: UsbDevice): Boolean {
        if (isDedicatedBridgeVendor(device)) {
            return true
        }
        if (isLikelyNonObdUsbDevice(device)) {
            return false
        }
        return try {
            UsbSerialProber.getDefaultProber().probeDevice(device) != null
        } catch (_: Exception) {
            false
        }
    }

    private fun findSortedDrivers(): List<UsbSerialDriver> {
        val manager = usbManager ?: return emptyList()
        val drivers = UsbSerialProber.getDefaultProber().findAllDrivers(manager)
        return drivers
            .filter { driver ->
                when (driver) {
                    is FtdiSerialDriver,
                    is Ch34xSerialDriver,
                    is Cp21xxSerialDriver,
                    is ProlificSerialDriver -> true
                    is CdcAcmSerialDriver -> !isLikelyNonObdUsbDevice(driver.device)
                    else -> isDedicatedBridgeVendor(driver.device) || !isLikelyNonObdUsbDevice(driver.device)
                }
            }
            .sortedBy { driverPriorityRank(it) }
    }

    private fun queryUsbSerialDevices(): List<Map<String, Any?>> {
        val manager = usbManager ?: return emptyList()
        return try {
            findSortedDrivers().map { driver ->
                val dev = driver.device
                val hasPerm = manager.hasPermission(dev)
                val serial = if (hasPerm) {
                    try {
                        dev.serialNumber
                    } catch (_: SecurityException) {
                        null
                    } catch (_: Exception) {
                        null
                    }
                } else {
                    null
                }
                mapOf(
                    "deviceId" to dev.deviceId,
                    "deviceName" to dev.deviceName,
                    "productName" to dev.productName,
                    "manufacturerName" to dev.manufacturerName,
                    "vendorId" to dev.vendorId,
                    "productId" to dev.productId,
                    "driverName" to driverNameFor(driver),
                    "hasPermission" to hasPerm,
                    "serialNumber" to serial,
                )
            }
        } catch (_: Exception) {
            emptyList()
        }
    }

    private fun requestUsbPermissionSync(device: UsbDevice, gen: Int): Boolean {
        val manager = usbManager ?: return false
        if (manager.hasPermission(device)) return true
        if (connectGeneration.get() != gen) return false

        val latch = CountDownLatch(1)
        val granted = AtomicBoolean(false)
        pendingPermission = PendingPermissionRequest(device.deviceId, latch, granted)

        try {
            val intent = Intent(ACTION_USB_PERMISSION).apply {
                setPackage(context.packageName)
            }
            val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                PendingIntent.FLAG_MUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
            val permissionIntent = PendingIntent.getBroadcast(context, device.deviceId, intent, flags)
            manager.requestPermission(device, permissionIntent)
            latch.await(PERMISSION_TIMEOUT_SEC, TimeUnit.SECONDS)
        } catch (_: Exception) {
        } finally {
            pendingPermission = null
        }

        return if (granted.get() || manager.hasPermission(device)) {
            true
        } else {
            try {
                Thread.sleep(100L)
            } catch (_: InterruptedException) {
            }
            manager.hasPermission(device)
        }
    }

    private fun configureSerialPort(
        port: UsbSerialPort,
        driver: UsbSerialDriver,
        baudRate: Int,
        purgeBuffers: Boolean = true,
    ) {
        port.setParameters(
            baudRate,
            8,
            UsbSerialPort.STOPBITS_1,
            UsbSerialPort.PARITY_NONE,
        )
        if (driver is FtdiSerialDriver) {
            try {
                port.javaClass.getMethod("setLatencyTimer", Int::class.javaPrimitiveType)
                    .invoke(port, 1)
            } catch (_: Exception) {
            }
        }
        try {
            port.setDTR(true)
        } catch (_: Exception) {
        }
        try {
            port.setRTS(true)
        } catch (_: Exception) {
        }
        if (purgeBuffers) {
            try {
                port.purgeHwBuffers(true, true)
            } catch (_: Exception) {
            }
        }
    }

    private fun drainInputBuffer(port: UsbSerialPort) {
        val drainBuf = ByteArray(128)
        for (i in 0 until 16) {
            try {
                val read = port.read(drainBuf, 8)
                if (read <= 0) break
            } catch (_: Exception) {
                break
            }
        }
    }

    private fun sendWakeAndProbeAti(port: UsbSerialPort, readTimeoutMs: Long = 650L): Boolean {
        return try {
            port.write("\r".toByteArray(Charsets.US_ASCII), 300)
            try {
                Thread.sleep(150L)
            } catch (_: InterruptedException) {
            }
            drainInputBuffer(port)

            port.write("ATI\r".toByteArray(Charsets.US_ASCII), 500)
            val sb = StringBuilder()
            val buf = ByteArray(128)
            val startMs = System.currentTimeMillis()
            var sawPrompt = false
            while (System.currentTimeMillis() - startMs < readTimeoutMs && !sawPrompt) {
                val n = port.read(buf, 45)
                if (n > 0) {
                    for (i in 0 until n) {
                        val ch = buf[i].toInt().toChar()
                        if (ch == '>') {
                            sawPrompt = true
                            break
                        }
                        sb.append(ch)
                    }
                }
            }
            val upper = sb.toString().uppercase()
            sawPrompt ||
                upper.contains("ELM") ||
                upper.contains("STN") ||
                upper.contains("VLINK") ||
                upper.contains("MIC") ||
                upper.contains("OBD") ||
                upper.contains("OK") ||
                upper.contains("?")
        } catch (_: Exception) {
            false
        }
    }

    private fun connectUsbDevice(
        requestedDeviceId: Int?,
        requestedBaudRate: Int?,
        gen: Int,
    ): Map<String, Any?> {
        if (connectGeneration.get() != gen) {
            throw IllegalStateException("Conexión USB cancelada")
        }
        val manager = usbManager ?: throw IllegalStateException(
            "NO_USB_DEVICE: Servicio USB Host no disponible en este dispositivo",
        )

        val drivers = findSortedDrivers()
        if (drivers.isEmpty()) {
            throw IllegalStateException(
                "NO_USB_DEVICE: No hay adaptador OBD2 USB conectado (FTDI/CH340/CP210x)",
            )
        }

        val driver = if (requestedDeviceId != null) {
            drivers.firstOrNull { it.device.deviceId == requestedDeviceId } ?: drivers.first()
        } else {
            drivers.first()
        }
        val device = driver.device
        val ports = driver.ports
        if (ports.isEmpty()) {
            throw IllegalStateException("El dispositivo USB no expone puertos serie")
        }

        if (!requestUsbPermissionSync(device, gen)) {
            throw SecurityException("Permiso USB Host denegado para ${device.productName ?: device.deviceName}")
        }
        if (connectGeneration.get() != gen) {
            throw IllegalStateException("Conexión USB cancelada")
        }

        var connection: UsbDeviceConnection? = null
        val port = ports[0]
        var opened = false
        synchronized(portLifecycleLock) {
            if (connectGeneration.get() != gen) {
                throw IllegalStateException("Conexión USB cancelada")
            }
            closePort(gen - 1)
            connection = manager.openDevice(device)
            if (connection == null) {
                try {
                    Thread.sleep(250L)
                } catch (_: InterruptedException) {
                }
                if (connectGeneration.get() == gen) {
                    connection = manager.openDevice(device)
                }
            }
            val activeConn = connection
            if (activeConn == null) {
                val vidPid = String.format(
                    Locale.US,
                    "%04X:%04X",
                    device.vendorId,
                    device.productId,
                )
                throw IllegalStateException(
                    "No se pudo abrir UsbDeviceConnection ($vidPid). Si usas Open Headunit por USB, agrega este VID:PID a su USB Blacklist.",
                )
            }
            try {
                port.open(activeConn)
                opened = true
            } catch (e: Exception) {
                try {
                    activeConn.close()
                } catch (_: Exception) {
                }
                throw e
            }
        }

        // Dar margen a que el chip FTDI/CH340/CP210x y el driver usbfs del estéreo se estabilicen
        // antes de enviar transferencias de control USB (baud rate, latency timer, DTR/RTS, purge).
        try {
            Thread.sleep(120L)
        } catch (_: InterruptedException) {
        }
        if (connectGeneration.get() != gen) {
            throw IllegalStateException("Conexión USB cancelada")
        }

        val activeConn = connection!!
        try {

            val resolvedBaud: Int
            if (requestedBaudRate != null && requestedBaudRate > 0) {
                configureSerialPort(port, driver, requestedBaudRate, purgeBuffers = true)
                try {
                    port.write("\r".toByteArray(Charsets.US_ASCII), 300)
                    Thread.sleep(120L)
                    drainInputBuffer(port)
                } catch (_: Exception) {
                }
                resolvedBaud = requestedBaudRate
            } else {
                var detectedBaud: Int? = null
                // Intentar primero 115200 bps con pulso de despertar doble para adaptadores en reposo (BatterySaver).
                try {
                    configureSerialPort(port, driver, DEFAULT_BAUD_RATE)
                    try {
                        port.write("\r".toByteArray(Charsets.US_ASCII), 300)
                        Thread.sleep(150L)
                        drainInputBuffer(port)
                    } catch (_: Exception) {
                    }
                    for (attempt in 0 until 2) {
                        if (connectGeneration.get() != gen) {
                            throw IllegalStateException("Conexión USB cancelada")
                        }
                        if (sendWakeAndProbeAti(port, 650L)) {
                            detectedBaud = DEFAULT_BAUD_RATE
                            break
                        }
                    }
                } catch (_: Exception) {
                }

                if (detectedBaud == null) {
                    for (candidate in AUTO_PROBE_BAUD_RATES) {
                        if (candidate == DEFAULT_BAUD_RATE) continue
                        if (connectGeneration.get() != gen) {
                            throw IllegalStateException("Conexión USB cancelada")
                        }
                        try {
                            configureSerialPort(port, driver, candidate, purgeBuffers = false)
                            if (sendWakeAndProbeAti(port, 650L)) {
                                detectedBaud = candidate
                                break
                            }
                        } catch (_: Exception) {
                        }
                    }
                }

                if (detectedBaud != null) {
                    resolvedBaud = detectedBaud
                    drainInputBuffer(port)
                } else {
                    configureSerialPort(port, driver, DEFAULT_BAUD_RATE)
                    try {
                        port.write("\r".toByteArray(Charsets.US_ASCII), 300)
                        Thread.sleep(150L)
                        port.purgeHwBuffers(true, true)
                    } catch (_: Exception) {
                    }
                    drainInputBuffer(port)
                    resolvedBaud = DEFAULT_BAUD_RATE
                }
            }

            synchronized(portStateLock) {
                if (connectGeneration.get() != gen) {
                    throw IllegalStateException("Conexión USB cancelada")
                }
                activePort = port
                activeConnection = activeConn
                activePortGeneration = gen
                activeDeviceId = device.deviceId
                activeBaudRate = resolvedBaud
                activeDriver = driver
                rxBufferDirty = false
            }

            return mapOf(
                "connected" to true,
                "deviceId" to device.deviceId,
                "deviceName" to device.deviceName,
                "productName" to (device.productName ?: driverNameFor(driver)),
                "manufacturerName" to device.manufacturerName,
                "driverName" to driverNameFor(driver),
                "baudRate" to resolvedBaud,
                "vendorId" to device.vendorId,
                "productId" to device.productId,
            )
        } catch (e: Exception) {
            if (opened) {
                try {
                    port.close()
                } catch (_: Exception) {
                }
            }
            try {
                activeConn.close()
            } catch (_: Exception) {
            }
            throw e
        }
    }

    private fun sendRawElmCommand(cmd: String, timeoutMs: Int): String {
        synchronized(ioLock) {
            val port: UsbSerialPort?
            val portGen: Int
            synchronized(portStateLock) {
                port = activePort
                portGen = activePortGeneration
            }
            if (port == null || !port.isOpen) {
                closePort(portGen)
                throw IllegalStateException("OBD2 USB desconectado")
            }

            try {
                if (rxBufferDirty) {
                    try {
                        port.purgeHwBuffers(true, false)
                    } catch (_: Exception) {
                    }
                    drainInputBuffer(port)
                    rxBufferDirty = false
                }

                val payload = "${cmd.trim()}\r".toByteArray(Charsets.US_ASCII)
                port.write(payload, 600)

                val sb = StringBuilder()
                val buffer = ByteArray(256)
                val startTime = System.currentTimeMillis()
                var promptReceived = false
                while (System.currentTimeMillis() - startTime < timeoutMs && !promptReceived) {
                    if (!port.isOpen) {
                        closePort(portGen)
                        throw IllegalStateException("Puerto USB cerrado")
                    }
                    val elapsed = System.currentTimeMillis() - startTime
                    val remaining = (timeoutMs - elapsed).toInt().coerceIn(1, 25)
                    val bytesRead = port.read(buffer, remaining)
                    if (bytesRead > 0) {
                        for (i in 0 until bytesRead) {
                            val ch = bufOrByteChar(buffer[i])
                            if (ch == '>') {
                                promptReceived = true
                                break
                            }
                            sb.append(ch)
                        }
                    }
                }

                val cleaned = sb.toString()
                    .replace("\r", " ")
                    .replace("\n", " ")
                    .replace(Regex("\\s+"), " ")
                    .trim()

                if (!promptReceived) {
                    rxBufferDirty = true
                    if (cleaned.isEmpty()) {
                        return "TIMEOUT"
                    }
                    return cleaned
                }
                rxBufferDirty = false
                return cleaned
            } catch (e: IOException) {
                rxBufferDirty = true
                closePort(portGen)
                throw e
            } catch (e: Exception) {
                rxBufferDirty = true
                closePort(portGen)
                throw e
            }
        }
    }

    private fun bufOrByteChar(byteVal: Byte): Char = (byteVal.toInt() and 0xFF).toChar()

    private fun upgradeStnBaudRateSync(targetBaudRate: Int): Map<String, Any?> {
        synchronized(ioLock) {
            val port: UsbSerialPort?
            val driver: UsbSerialDriver?
            val previousBaud: Int
            synchronized(portStateLock) {
                port = activePort
                driver = activeDriver
                previousBaud = activeBaudRate
            }
            if (port == null || !port.isOpen || driver == null) {
                throw IllegalStateException("OBD2 USB desconectado")
            }
            if (previousBaud >= targetBaudRate) {
                return mapOf("upgraded" to false, "baudRate" to previousBaud)
            }

            if (rxBufferDirty) {
                try {
                    port.purgeHwBuffers(true, false)
                } catch (_: Exception) {
                }
                drainInputBuffer(port)
            }

            // STSBR cambia el baud rate UART de forma volátil (sin STWBR en NVM).
            port.write("STSBR $targetBaudRate\r".toByteArray(Charsets.US_ASCII), 500)
            val replySb = StringBuilder()
            val buf = ByteArray(128)
            val startMs = System.currentTimeMillis()
            var sawEnd = false
            while (System.currentTimeMillis() - startMs < 450L && !sawEnd) {
                val n = port.read(buf, 25)
                if (n > 0) {
                    for (i in 0 until n) {
                        val ch = bufOrByteChar(buf[i])
                        if (ch == '>') {
                            sawEnd = true
                            break
                        }
                        replySb.append(ch)
                    }
                    val upperSoFar = replySb.toString().uppercase()
                    if (upperSoFar.contains("OK") || upperSoFar.contains("?")) {
                        sawEnd = true
                    }
                }
            }

            val replyUpper = replySb.toString().uppercase()
            if (!replyUpper.contains("OK") || replyUpper.contains("?")) {
                rxBufferDirty = true
                return mapOf("upgraded" to false, "baudRate" to previousBaud)
            }

            try {
                Thread.sleep(90L)
            } catch (_: InterruptedException) {
            }

            configureSerialPort(port, driver, targetBaudRate)
            rxBufferDirty = true

            var verified = false
            for (attempt in 0 until 2) {
                if (sendWakeAndProbeAti(port)) {
                    verified = true
                    break
                }
            }

            if (verified) {
                drainInputBuffer(port)
                synchronized(portStateLock) {
                    if (activePort === port) {
                        activeBaudRate = targetBaudRate
                        rxBufferDirty = false
                    }
                }
                return mapOf("upgraded" to true, "baudRate" to targetBaudRate)
            }

            // Revertir primero el chip STN a la velocidad previa y luego el puerto Android si no hubo eco válido.
            try {
                port.write("STSBR $previousBaud\r".toByteArray(Charsets.US_ASCII), 300)
                Thread.sleep(100L)
            } catch (_: Exception) {
            }
            try {
                configureSerialPort(port, driver, previousBaud)
                Thread.sleep(80L)
                drainInputBuffer(port)
            } catch (_: Exception) {
            }
            rxBufferDirty = true
            return mapOf("upgraded" to false, "baudRate" to previousBaud)
        }
    }

    private fun closePort(maxGeneration: Int = Int.MAX_VALUE) {
        var portToClose: UsbSerialPort? = null
        var connToClose: UsbDeviceConnection? = null

        synchronized(portStateLock) {
            if ((activePort != null || activeConnection != null) &&
                activePortGeneration <= maxGeneration
            ) {
                portToClose = activePort
                activePort = null
                connToClose = activeConnection
                activeConnection = null
                activePortGeneration = 0
                activeDeviceId = null
                activeBaudRate = DEFAULT_BAUD_RATE
                activeDriver = null
                rxBufferDirty = true
            }
        }

        synchronized(portLifecycleLock) {
            try {
                portToClose?.close()
            } catch (_: Exception) {
            }
            try {
                connToClose?.close()
            } catch (_: Exception) {
            }
        }
    }
}
