package com.rs.digital.cockpit

import android.Manifest
import android.annotation.SuppressLint
import android.app.Notification
import android.app.PendingIntent
import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothSocket
import android.content.BroadcastReceiver
import android.content.ComponentCallbacks2
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.ServiceConnection
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.hardware.Sensor
import android.hardware.SensorManager
import android.hardware.usb.UsbManager
import android.location.Geocoder
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.media.MediaMetadata
import android.media.SoundPool
import android.media.VolumeProvider
import android.media.audiofx.Visualizer
import android.media.session.MediaController
import android.media.session.MediaSessionManager
import android.media.session.PlaybackState
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.IBinder
import android.os.Parcel
import android.os.SystemClock
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import android.speech.tts.TextToSpeech
import android.view.KeyEvent
import android.view.WindowManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.WindowInsetsControllerCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileOutputStream
import java.io.InputStream
import java.io.OutputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.Locale
import java.util.UUID
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.Executors
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.ScheduledExecutorService
import java.util.concurrent.ThreadPoolExecutor
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.hypot
import kotlin.math.ln
import kotlin.math.log10
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.sqrt

/**
 * Servicio puente del sistema Android para permitir que `MediaSessionManager`
 * lea la carátula (Bitmap / URI), canción, artista, progreso y acciones personalizadas
 * (Random / Repeat) del reproductor activo, además de detectar notificaciones de llamada
 * activa/entrante y sus acciones rápidas (contestar / colgar).
 */
class RsMediaNotificationListenerService : NotificationListenerService() {
    companion object {
        @Volatile
        var instance: RsMediaNotificationListenerService? = null
        @Volatile
        var onCallNotificationChanged: ((Map<String, Any?>) -> Unit)? = null
        @Volatile
        var lastAnswerIntent: PendingIntent? = null
        @Volatile
        var lastDeclineIntent: PendingIntent? = null
    }

    override fun onListenerConnected() {
        super.onListenerConnected()
        instance = this
        scanCallNotifications()
    }

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        super.onNotificationPosted(sbn)
        val notif = sbn?.notification ?: return
        if (notif.category == Notification.CATEGORY_CALL || hasCallActions(notif)) {
            scanCallNotifications()
        }
    }

    override fun onNotificationRemoved(sbn: StatusBarNotification?) {
        super.onNotificationRemoved(sbn)
        val notif = sbn?.notification ?: return
        if (notif.category == Notification.CATEGORY_CALL || lastAnswerIntent != null || lastDeclineIntent != null) {
            scanCallNotifications()
        }
    }

    override fun onDestroy() {
        if (instance === this) {
            instance = null
        }
        lastAnswerIntent = null
        lastDeclineIntent = null
        super.onDestroy()
    }

    private fun hasCallActions(notification: Notification): Boolean {
        val actions = notification.actions ?: return false
        return actions.any { act ->
            val t = act.title?.toString()?.lowercase(Locale.getDefault()) ?: ""
            t.contains("answer") || t.contains("decline") || t.contains("hang up") ||
                t.contains("contestar") || t.contains("rechazar") || t.contains("colgar")
        }
    }

    fun scanCallNotifications() {
        try {
            val activeList = activeNotifications ?: emptyArray()
            var callSbn: StatusBarNotification? = null
            for (sbn in activeList) {
                val notif = sbn.notification ?: continue
                if (notif.category == Notification.CATEGORY_CALL) {
                    callSbn = sbn
                    break
                }
            }
            if (callSbn == null) {
                for (sbn in activeList) {
                    val notif = sbn.notification ?: continue
                    if (sbn.isOngoing && hasCallActions(notif)) {
                        callSbn = sbn
                        break
                    }
                }
            }

            if (callSbn == null) {
                lastAnswerIntent = null
                lastDeclineIntent = null
                onCallNotificationChanged?.invoke(
                    mapOf<String, Any?>(
                        "active" to false,
                        "ringing" to false,
                        "caller" to "",
                        "statusText" to "",
                        "sourcePackage" to "",
                        "receivedAtMs" to System.currentTimeMillis(),
                    ),
                )
                return
            }

            val notif = callSbn.notification
            val extras = notif.extras
            val caller = extras?.getCharSequence(Notification.EXTRA_TITLE)?.toString()?.trim() ?: ""
            val statusText = extras?.getCharSequence(Notification.EXTRA_TEXT)?.toString()?.trim() ?: ""
            val actions = notif.actions ?: emptyArray()
            var answerPending: PendingIntent? = null
            var declinePending: PendingIntent? = null
            for (act in actions) {
                val label = act.title?.toString()?.lowercase(Locale.getDefault()) ?: continue
                if (answerPending == null && (
                        label.contains("answer") ||
                            label.contains("accept") ||
                            label.contains("pick up") ||
                            label.contains("contestar") ||
                            label.contains("aceptar") ||
                            label.contains("responder")
                        )
                ) {
                    answerPending = act.actionIntent
                } else if (declinePending == null && (
                        label.contains("decline") ||
                            label.contains("reject") ||
                            label.contains("hang up") ||
                            label.contains("end") ||
                            label.contains("rechazar") ||
                            label.contains("colgar") ||
                            label.contains("finalizar")
                        )
                ) {
                    declinePending = act.actionIntent
                }
            }
            lastAnswerIntent = answerPending
            lastDeclineIntent = declinePending

            val lowerStatus = statusText.lowercase(Locale.getDefault())
            val isRinging = (notif.flags and Notification.FLAG_INSISTENT) != 0 ||
                (answerPending != null && declinePending != null) ||
                lowerStatus.contains("incoming") ||
                lowerStatus.contains("ringing") ||
                lowerStatus.contains("entrante") ||
                lowerStatus.contains("llamando")

            onCallNotificationChanged?.invoke(
                mapOf<String, Any?>(
                    "active" to true,
                    "ringing" to isRinging,
                    "caller" to caller,
                    "statusText" to statusText,
                    "sourcePackage" to (callSbn.packageName ?: ""),
                    "receivedAtMs" to System.currentTimeMillis(),
                ),
            )
        } catch (_: Exception) {
        }
    }
}

/**
 * MainActivity para RS Digital Cockpit (`com.rs.digital.cockpit`).
 */
class MainActivity : FlutterFragmentActivity() {

    companion object {
        private const val LAUNCHER_CHANNEL = "com.renaultsport.clio172/launcher"
        private const val AUDIO_SPECTRUM_CHANNEL = "com.renaultsport.clio172/audio_spectrum"
        private const val RFCOMM_CHANNEL = "com.renaultsport.clio172/rfcomm"
        private const val APP_UPDATE_CHANNEL = "com.rs.digital.cockpit/app_update"
        private const val OPEN_HEADUNIT_CHANNEL = "com.rs.digital.cockpit/open_headunit"
        private const val AUDIO_VIS_PERMISSION_REQUEST_CODE = 4201
        private const val SPECTRUM_BAND_COUNT = 20
        private const val OHU_PACKAGE = "com.andrerinas.headunitrevived"
        private const val OHU_AUTOMATION_RECEIVER =
            "com.andrerinas.openheadunit.automation.AutomationReceiver"
        private const val OHU_ACTION_PREFIX = "com.andrerinas.openheadunit."
        private const val OHU_ACTION_SESSION_STATE =
            "com.andrerinas.headunitrevived.SESSION_STATE"
        private const val OHU_ACTION_NAVIGATION_UPDATE =
            "com.andrerinas.headunitrevived.NAVIGATION_UPDATE"
        private const val OHU_ACTION_MEDIA_KEYPRESS =
            "com.andrerinas.headunitrevived.ACTION_MEDIA_KEYPRESS"
        private const val OHU_RELEASES_URL =
            "https://github.com/andreknieriem/open-headunit/releases"
        private val ALLOWED_OHU_ACTIONS = setOf(
            "${OHU_ACTION_PREFIX}ACTION_CONNECT",
            "${OHU_ACTION_PREFIX}ACTION_DISCONNECT",
            "${OHU_ACTION_PREFIX}ACTION_STOP_SERVICE",
            "${OHU_ACTION_PREFIX}ACTION_RAISE_PROJECTION",
            "${OHU_ACTION_PREFIX}ACTION_START_WIRELESS",
            "${OHU_ACTION_PREFIX}ACTION_STOP_WIRELESS",
            "${OHU_ACTION_PREFIX}ACTION_START_WIRELESS_SCAN",
            "${OHU_ACTION_PREFIX}ACTION_NATIVE_AA_POKE",
            "${OHU_ACTION_PREFIX}ACTION_CHECK_USB",
            "${OHU_ACTION_PREFIX}ACTION_START_SELF_MODE",
            "${OHU_ACTION_PREFIX}ACTION_RESTART_AUDIO",
            "${OHU_ACTION_PREFIX}ACTION_SET_NIGHT_MODE",
            "${OHU_ACTION_PREFIX}ACTION_QUERY_STATE",
        )
        private const val BT_PERMISSION_REQ_CODE = 1720
        private val SPP_UUID: UUID = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB")
    }

    @Volatile
    private var pendingConnectSocket: BluetoothSocket? = null
    @Volatile
    private var pendingConnectGeneration: Int = 0
    @Volatile
    private var bluetoothSocket: BluetoothSocket? = null
    @Volatile
    private var activeSocketGeneration: Int = 0
    @Volatile
    private var inputStream: InputStream? = null
    @Volatile
    private var outputStream: OutputStream? = null
    private val connectGeneration = AtomicInteger(0)
    private val ioExecutor = Executors.newSingleThreadExecutor()
    private val connectExecutor = Executors.newSingleThreadExecutor()
    private val disconnectExecutor = Executors.newSingleThreadExecutor()
    private val connectWatchdog: ScheduledExecutorService = Executors.newSingleThreadScheduledExecutor()
    private val backgroundTaskExecutor = ThreadPoolExecutor(
        2,
        2,
        30L,
        TimeUnit.SECONDS,
        LinkedBlockingQueue(),
    ).apply {
        allowCoreThreadTimeOut(true)
    }
    private var buttonSoundPool: SoundPool? = null
    private val buttonSoundSampleIds = ConcurrentHashMap<String, Int>()
    private val buttonSoundLoaded = ConcurrentHashMap<Int, Boolean>()
    private val lastButtonStreamId = AtomicInteger(0)
    private val buttonSoundGen = AtomicInteger(0)
    @Volatile
    private var activeFallbackButtonTrack: AudioTrack? = null
    @Volatile
    private var lastButtonSoundAtMs: Long = 0L
    private val audioVisualizerLock = Any()
    private var audioVisualizer: Visualizer? = null
    @Volatile
    private var audioSpectrumSink: EventChannel.EventSink? = null
    @Volatile
    private var audioSpectrumRequested: Boolean = false
    private var pendingAudioPermResult: MethodChannel.Result? = null
    @Volatile
    private var lastNonZeroFftAtMs: Long = 0L
    @Volatile
    private var agcRefDb: Double = 32.0
    private val ioLock = Any()
    private val socketStateLock = Any()
    private var obdUsbBridge: ObdUsbSerialBridge? = null
    private var openHeadunitChannel: MethodChannel? = null
    @Volatile
    private var lastOhuSessionMap: Map<String, Any?> = emptyMap()
    @Volatile
    private var lastOhuNavMap: Map<String, Any?> = emptyMap()
    @Volatile
    private var lastOhuCallMap: Map<String, Any?> = emptyMap()
    @Volatile
    private var ohuMediaKeyBridgeEnabled: Boolean = true

    private var cabinTts: TextToSpeech? = null
    @Volatile
    private var cabinTtsReady: Boolean = false
    @Volatile
    private var pendingTtsMessage: String? = null
    @Volatile
    private var pendingTtsLang: String = "es"

    // Caché inteligente de carátula: se invalida si cambia la canción O si el bitmap era null
    private var cachedArtworkKey: String = ""
    private var cachedArtworkBytes: ByteArray? = null
    private var cachedArtworkUri: String? = null

    // Fallback por Broadcast para reproductores (Spotify / Android Music)
    private var broadcastTitle: String? = null
    private var broadcastArtist: String? = null
    private var broadcastAlbum: String? = null
    private var broadcastDurationMs: Long = 0L
    private var broadcastPositionMs: Long = 0L
    private var broadcastPositionTimestamp: Long = 0L
    private var broadcastIsPlaying: Boolean = false
    private var broadcastPackage: String? = null

    // Puente nativo de volumen maestro MCU (FYT com.syu.ms / CarAudioManager / Master KeyEvents)
    @Volatile
    private var fytToolkitBinder: IBinder? = null
    @Volatile
    private var fytSoundModuleBinder: IBinder? = null
    @Volatile
    private var fytServiceBound: Boolean = false
    @Volatile
    private var fytTrackedVolume: Int = 18
    @Volatile
    private var fytMaxVolume: Int = 36
    @Volatile
    private var lastVolumeBackend: String = "android_stream"

    private val fytServiceConnection = object : ServiceConnection {
        override fun onServiceConnected(name: ComponentName?, service: IBinder?) {
            fytToolkitBinder = service
            fytSoundModuleBinder = queryFytRemoteModule(service, 4) // MODULE_CODE_SOUND = 4
            if (fytSoundModuleBinder != null) {
                lastVolumeBackend = "fyt_mcu"
                tryReadFytSoundVolume()?.let { (cur, max) ->
                    fytTrackedVolume = cur
                    fytMaxVolume = max
                }
            }
        }

        override fun onServiceDisconnected(name: ComponentName?) {
            fytToolkitBinder = null
            fytSoundModuleBinder = null
            fytServiceBound = false
        }
    }

    private val mediaBroadcastReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (intent == null) return
            val action = intent.action ?: ""
            if (action.contains("spotify")) {
                broadcastPackage = "com.spotify.music"
            }
            intent.getStringExtra("track")?.let { broadcastTitle = it }
            intent.getStringExtra("artist")?.let { broadcastArtist = it }
            intent.getStringExtra("album")?.let { broadcastAlbum = it }
            if (intent.hasExtra("length")) {
                broadcastDurationMs = intent.getIntExtra("length", 0).toLong()
            } else if (intent.hasExtra("duration")) {
                broadcastDurationMs = intent.getLongExtra("duration", 0L)
            }
            if (intent.hasExtra("playbackPosition")) {
                broadcastPositionMs = intent.getIntExtra("playbackPosition", 0).toLong()
                broadcastPositionTimestamp = SystemClock.elapsedRealtime()
            } else if (intent.hasExtra("position")) {
                broadcastPositionMs = intent.getLongExtra("position", 0L)
                broadcastPositionTimestamp = SystemClock.elapsedRealtime()
            }
            if (intent.hasExtra("playing")) {
                broadcastIsPlaying = intent.getBooleanExtra("playing", false)
            }
        }
    }

    private val openHeadunitBroadcastReceiver = object : BroadcastReceiver() {
        override fun onReceive(context: Context?, intent: Intent?) {
            if (intent == null) return
            when (intent.action) {
                OHU_ACTION_SESSION_STATE -> {
                    val map = mapOf<String, Any?>(
                        "state" to (intent.getStringExtra("state") ?: "disconnected"),
                        "transport" to (intent.getStringExtra("transport") ?: "unknown"),
                        "reason" to (intent.getStringExtra("reason") ?: ""),
                        "uptime_ms" to intent.getLongExtra("uptime_ms", 0L),
                        "receivedAtMs" to System.currentTimeMillis(),
                    )
                    lastOhuSessionMap = map
                    runOnUiThread {
                        openHeadunitChannel?.invokeMethod("onSessionState", map)
                    }
                }
                OHU_ACTION_NAVIGATION_UPDATE -> {
                    val map = mapOf<String, Any?>(
                        "distance_meters" to intent.getIntExtra("distance_meters", -1),
                        "time_seconds" to intent.getIntExtra("time_seconds", -1),
                        "road" to (intent.getStringExtra("road") ?: ""),
                        "current_road" to (intent.getStringExtra("current_road") ?: ""),
                        "destination" to (intent.getStringExtra("destination") ?: ""),
                        "next_event_type" to intent.getIntExtra("next_event_type", 0),
                        "action_text" to (intent.getStringExtra("action_text") ?: ""),
                        "turn_side" to intent.getIntExtra("turn_side", 3),
                        "turn_number" to intent.getIntExtra("turn_number", -1),
                        "turn_angle" to intent.getIntExtra("turn_angle", -1),
                        "total_distance_meters" to intent.getIntExtra("total_distance_meters", -1),
                        "total_time_seconds" to intent.getLongExtra("total_time_seconds", -1L),
                        "estimated_arrival" to (intent.getStringExtra("estimated_arrival") ?: ""),
                        "receivedAtMs" to System.currentTimeMillis(),
                    )
                    lastOhuNavMap = map
                    runOnUiThread {
                        openHeadunitChannel?.invokeMethod("onNavigationUpdate", map)
                    }
                }
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        applyImmersiveFullscreen()
        syncHeadUnitAudioConfiguration()
        initButtonSoundPool()
        registerMediaBroadcastReceiver()
        registerOpenHeadunitBroadcastReceiver()
        RsMediaNotificationListenerService.onCallNotificationChanged = { map ->
            lastOhuCallMap = map
            runOnUiThread {
                openHeadunitChannel?.invokeMethod("onCallState", map)
            }
        }
        RsMediaNotificationListenerService.instance?.scanCallNotifications()
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (intent.action == UsbManager.ACTION_USB_DEVICE_ATTACHED) {
            obdUsbBridge?.handleAttachedIntent(intent)
        }
    }

    override fun onResume() {
        super.onResume()
        applyImmersiveFullscreen()
        syncHeadUnitAudioConfiguration()
        resumeAudioVisualizerIfNeeded()
    }

    override fun onPause() {
        releaseAudioVisualizer()
        super.onPause()
    }

    override fun onTrimMemory(level: Int) {
        super.onTrimMemory(level)
        if (level >= ComponentCallbacks2.TRIM_MEMORY_RUNNING_LOW ||
            level == ComponentCallbacks2.TRIM_MEMORY_UI_HIDDEN
        ) {
            cachedArtworkBytes = null
            cachedArtworkKey = ""
            cachedArtworkUri = null
            releaseAudioVisualizer()
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == AUDIO_VIS_PERMISSION_REQUEST_CODE) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            val cb = pendingAudioPermResult
            pendingAudioPermResult = null
            cb?.success(granted)
            if (granted && audioSpectrumRequested && audioSpectrumSink != null) {
                startAudioVisualizerInternal()
            }
        }
    }

    private fun syncHeadUnitAudioConfiguration() {
        try {
            val audio = getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
            val (platform, isHeadUnit) = detectHeadUnitPlatform(audio)
            volumeControlStream = if (isHeadUnit) {
                AudioManager.USE_DEFAULT_STREAM_TYPE
            } else {
                AudioManager.STREAM_MUSIC
            }
            if (platform == "fyt" && fytSoundModuleBinder == null) {
                ensureFytToolkitBound()
            }
        } catch (_: Throwable) {
        }
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (hasFocus) {
            applyImmersiveFullscreen()
        }
    }

    private fun applyImmersiveFullscreen() {
        try {
            WindowCompat.setDecorFitsSystemWindows(window, false)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                window.attributes = window.attributes.apply {
                    layoutInDisplayCutoutMode =
                        WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
                }
            }
            val controller = WindowCompat.getInsetsController(window, window.decorView)
            controller.systemBarsBehavior =
                WindowInsetsControllerCompat.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
            controller.hide(WindowInsetsCompat.Type.systemBars())
        } catch (_: Exception) {
        }
    }

    override fun onDestroy() {
        audioSpectrumRequested = false
        audioSpectrumSink = null
        releaseAudioVisualizer()
        val pendingPerm = pendingAudioPermResult
        pendingAudioPermResult = null
        pendingPerm?.success(false)
        connectGeneration.incrementAndGet()
        abortActiveSockets(Int.MAX_VALUE)
        try {
            connectWatchdog.shutdownNow()
        } catch (_: Exception) {
        }
        releaseButtonSoundPlayer()
        try {
            backgroundTaskExecutor.shutdownNow()
        } catch (_: Exception) {
        }
        tryUnbindFytToolkit()
        try {
            cabinTts?.stop()
            cabinTts?.shutdown()
        } catch (_: Exception) {
        }
        cabinTts = null
        cabinTtsReady = false
        try {
            unregisterReceiver(mediaBroadcastReceiver)
        } catch (_: Exception) {
        }
        try {
            unregisterReceiver(openHeadunitBroadcastReceiver)
        } catch (_: Exception) {
        }
        RsMediaNotificationListenerService.onCallNotificationChanged = null
        openHeadunitChannel = null
        obdUsbBridge?.dispose()
        obdUsbBridge = null
        super.onDestroy()
    }

    @SuppressLint("UnspecifiedRegisterReceiverFlag")
    private fun registerMediaBroadcastReceiver() {
        try {
            val filter = IntentFilter().apply {
                addAction("com.spotify.music.metadatachanged")
                addAction("com.spotify.music.playbackstatechanged")
                addAction("com.android.music.metachanged")
                addAction("com.android.music.playstatechanged")
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                registerReceiver(mediaBroadcastReceiver, filter, Context.RECEIVER_EXPORTED)
            } else {
                registerReceiver(mediaBroadcastReceiver, filter)
            }
        } catch (_: Exception) {
        }
    }

    @SuppressLint("UnspecifiedRegisterReceiverFlag")
    private fun registerOpenHeadunitBroadcastReceiver() {
        try {
            val filter = IntentFilter().apply {
                addAction(OHU_ACTION_SESSION_STATE)
                addAction(OHU_ACTION_NAVIGATION_UPDATE)
            }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                registerReceiver(
                    openHeadunitBroadcastReceiver,
                    filter,
                    Context.RECEIVER_EXPORTED,
                )
            } else {
                registerReceiver(openHeadunitBroadcastReceiver, filter)
            }
        } catch (_: Exception) {
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        // 1. Canal del Car Launcher + Reproductor del Sistema Android + Volumen Silencioso + Geocoder
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, LAUNCHER_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "launchExternalApp" -> {
                        val packageName = call.argument<String>("packageName")
                        val activityName = call.argument<String>("activityName")
                        val fallbackUrl = call.argument<String>("fallbackUrl")
                        val splitScreen = call.argument<Boolean>("splitScreen") ?: false
                        if (packageName == null) {
                            result.error("INVALID_ARGS", "packageName requerido", null)
                            return@setMethodCallHandler
                        }
                        result.success(
                            launchAppOrFallback(
                                packageName,
                                activityName,
                                fallbackUrl,
                                splitScreen,
                            )
                        )
                    }
                    "getSystemMediaSession" -> {
                        val lastArtworkKey = call.argument<String>("lastArtworkKey")
                        result.success(readSystemMediaSessionState(lastArtworkKey))
                    }
                    "getAudioVisualizerStatus" -> {
                        result.success(
                            mapOf(
                                "hasPermission" to hasRecordAudioPermission(),
                                "supported" to isAudioVisualizerSupported(),
                                "active" to (audioVisualizer != null),
                            )
                        )
                    }
                    "requestAudioVisualizerPermission" -> {
                        if (hasRecordAudioPermission()) {
                            if (audioSpectrumRequested && audioSpectrumSink != null) {
                                startAudioVisualizerInternal()
                            }
                            result.success(true)
                        } else {
                            pendingAudioPermResult?.success(false)
                            pendingAudioPermResult = result
                            try {
                                ActivityCompat.requestPermissions(
                                    this,
                                    arrayOf(Manifest.permission.RECORD_AUDIO),
                                    AUDIO_VIS_PERMISSION_REQUEST_CODE,
                                )
                            } catch (_: Throwable) {
                                pendingAudioPermResult = null
                                result.success(false)
                            }
                        }
                    }
                    "seekMediaTo" -> {
                        val positionMs = (call.argument<Number>("positionMs")?.toLong()) ?: 0L
                        result.success(seekActiveMediaController(positionMs))
                    }
                    "toggleShuffle" -> {
                        val nextEnabled = call.argument<Boolean>("enabled") ?: true
                        result.success(triggerMediaShuffle(nextEnabled))
                    }
                    "toggleRepeat" -> {
                        val nextMode = call.argument<Int>("mode") ?: 1
                        result.success(triggerMediaRepeat(nextMode))
                    }
                    "openMediaListenerSettings" -> {
                        try {
                            val intent = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS).apply {
                                flags = Intent.FLAG_ACTIVITY_NEW_TASK
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                    "getVolumeState" -> {
                        result.success(readAudioVolumeState())
                    }
                    "getDeviceHardwareProfile" -> {
                        result.success(readDeviceHardwareProfile())
                    }
                    "openSystemVolumePanel" -> {
                        result.success(triggerSystemVolumePanel())
                    }
                    "setVolume" -> {
                        val percent = call.argument<Double>("percent") ?: 0.5
                        val volumeMode = call.argument<String>("volumeMode") ?: "auto"
                        result.success(setMediaVolumePercent(percent, volumeMode))
                    }
                    "adjustVolumeStep" -> {
                        val delta = call.argument<Int>("delta") ?: 0
                        val toggleMute = call.argument<Boolean>("toggleMute") ?: false
                        val volumeMode = call.argument<String>("volumeMode") ?: "auto"
                        result.success(adjustMediaVolumeStep(delta, toggleMute, volumeMode))
                    }
                    "sendMediaKey" -> {
                        val command = call.argument<String>("command") ?: "play_pause"
                        result.success(dispatchSystemMediaKey(command))
                    }
                    "reverseGeocode" -> {
                        val lat = call.argument<Double>("lat") ?: 0.0
                        val lng = call.argument<Double>("lng") ?: 0.0
                        backgroundTaskExecutor.execute {
                            val street = resolveStreetNameNative(lat, lng)
                            runOnUiThread { result.success(street) }
                        }
                    }
                    "openHomeLauncherSettings" -> {
                        try {
                            val intent = Intent(Settings.ACTION_HOME_SETTINGS).apply {
                                flags = Intent.FLAG_ACTIVITY_NEW_TASK
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                    "openBluetoothSettings" -> {
                        try {
                            val intent = Intent(Settings.ACTION_BLUETOOTH_SETTINGS).apply {
                                flags = Intent.FLAG_ACTIVITY_NEW_TASK
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                    "setKeepScreenOn" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        runOnUiThread {
                            if (enabled) {
                                window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            } else {
                                window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                            }
                        }
                        result.success(true)
                    }
                    "getWindowBrightness" -> {
                        val current = try {
                            val winVal = window.attributes.screenBrightness
                            if (winVal >= 0f) {
                                winVal.toDouble().coerceIn(0.06, 1.0)
                            } else {
                                val sysVal = Settings.System.getInt(
                                    contentResolver,
                                    Settings.System.SCREEN_BRIGHTNESS,
                                    180
                                )
                                (sysVal / 255.0).coerceIn(0.06, 1.0)
                            }
                        } catch (_: Exception) {
                            0.7
                        }
                        result.success(current)
                    }
                    "setWindowBrightness" -> {
                        val level = (call.argument<Double>("level") ?: 0.7).coerceIn(0.06, 1.0)
                        runOnUiThread {
                            try {
                                val lp = window.attributes
                                lp.screenBrightness = level.toFloat()
                                window.attributes = lp
                            } catch (_: Exception) {
                            }
                        }
                        result.success(level)
                    }
                    "playCabinTone" -> {
                        val freqHz = call.argument<Int>("frequencyHz") ?: 1480
                        val durationMs = call.argument<Int>("durationMs") ?: 85
                        val volume = call.argument<Double>("volume") ?: 0.75
                        val repeatCount = call.argument<Int>("repeatCount") ?: 1
                        val gapMs = call.argument<Int>("gapMs") ?: 60
                        backgroundTaskExecutor.execute {
                            playSynthesizedTone(freqHz, durationMs, volume, repeatCount, gapMs)
                        }
                        result.success(true)
                    }
                    "playButtonSound" -> {
                        val soundId = call.argument<String>("soundId") ?: "soft"
                        val volume = call.argument<Double>("volume") ?: 0.3
                        val bypassCooldown = call.argument<Boolean>("bypassCooldown") ?: false
                        val nowMs = SystemClock.elapsedRealtime()
                        if (soundId != "off" && volume > 0.0 && (bypassCooldown || nowMs - lastButtonSoundAtMs >= 55L)) {
                            lastButtonSoundAtMs = nowMs
                            playButtonSoundLowLatency(soundId, volume)
                        }
                        result.success(true)
                    }
                    "speakCabinAlert" -> {
                        val message = call.argument<String>("message") ?: ""
                        val urgent = call.argument<Boolean>("urgent") ?: false
                        val lang = call.argument<String>("lang") ?: "es"
                        if (message.isNotBlank()) {
                            speakCabinMessage(message, urgent, lang)
                        }
                        result.success(true)
                    }
                    "getInstalledLaunchableApps" -> {
                        backgroundTaskExecutor.execute {
                            val apps = queryInstalledLaunchableApps()
                            runOnUiThread { result.success(apps) }
                        }
                    }
                    "openExternalUrl" -> {
                        val url = call.argument<String>("url") ?: ""
                        result.success(openValidatedExternalHttpsUrl(url))
                    }
                    else -> result.notImplemented()
                }
            }

        // 1b. EventChannel de espectro musical FFT en tiempo real (android.media.audiofx.Visualizer(0))
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, AUDIO_SPECTRUM_CHANNEL)
            .setStreamHandler(object : EventChannel.StreamHandler {
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    audioSpectrumSink = events
                    audioSpectrumRequested = true
                    if (hasRecordAudioPermission()) {
                        startAudioVisualizerInternal()
                    }
                }

                override fun onCancel(arguments: Any?) {
                    audioSpectrumRequested = false
                    audioSpectrumSink = null
                    releaseAudioVisualizer()
                }
            })

        // 3. Canal de Actualizaciones In-App desde GitHub Releases
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, APP_UPDATE_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getInstalledVersion" -> {
                        result.success(readInstalledVersionName())
                    }
                    "canRequestPackageInstalls" -> {
                        val allowed = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            packageManager.canRequestPackageInstalls()
                        } else {
                            true
                        }
                        result.success(allowed)
                    }
                    "openInstallUnknownAppsSettings" -> {
                        val opened = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                            try {
                                val intent = Intent(
                                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                    Uri.parse("package:$packageName")
                                ).apply {
                                    flags = Intent.FLAG_ACTIVITY_NEW_TASK
                                }
                                startActivity(intent)
                                true
                            } catch (_: Exception) {
                                false
                            }
                        } else {
                            true
                        }
                        result.success(opened)
                    }
                    else -> result.notImplemented()
                }
            }

        // 4. Canal de Integración Externa con Open Headunit (Android Auto)
        val ohuChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            OPEN_HEADUNIT_CHANNEL,
        )
        openHeadunitChannel = ohuChannel
        ohuChannel.setMethodCallHandler { call, result ->
            when (call.method) {
                "getStatus" -> {
                    val installed = isPackageInstalled(OHU_PACKAGE)
                    val versionName = if (installed) readPackageVersionName(OHU_PACKAGE) else null
                    val zlinkDetected = isPackageInstalled("com.zjinnova.zlink") ||
                        isPackageInstalled("com.zjinnova.zlink5")
                    result.success(
                        mapOf<String, Any?>(
                            "installed" to installed,
                            "versionName" to versionName,
                            "zlinkDetected" to zlinkDetected,
                            "session" to lastOhuSessionMap,
                            "navigation" to lastOhuNavMap,
                            "call" to lastOhuCallMap,
                        ),
                    )
                }
                "sendCommand" -> {
                    val action = call.argument<String>("action") ?: ""
                    val extras = call.argument<Map<String, Any?>>("extras")
                    sendOpenHeadunitCommand(action, extras, result)
                }
                "launchApp" -> {
                    val splitScreen = call.argument<Boolean>("splitScreen") ?: false
                    result.success(launchOpenHeadunitClean(splitScreen))
                }
                "sendMediaKey" -> {
                    val command = call.argument<String>("command") ?: "play_pause"
                    result.success(dispatchOpenHeadunitMediaKey(command))
                }
                "sendAaKey" -> {
                    val key = call.argument<String>("key") ?: ""
                    result.success(dispatchOpenHeadunitAaKey(key))
                }
                "navigateToDestination" -> {
                    val lat = call.argument<Double>("lat") ?: Double.NaN
                    val lng = call.argument<Double>("lng") ?: Double.NaN
                    val label = call.argument<String>("label")
                    result.success(openExternalNavigationDestination(lat, lng, label))
                }
                "setMediaKeyBridgeEnabled" -> {
                    ohuMediaKeyBridgeEnabled = call.argument<Boolean>("enabled") ?: true
                    result.success(true)
                }
                "openReleasesPage" -> {
                    result.success(openValidatedExternalHttpsUrl(OHU_RELEASES_URL))
                }
                else -> result.notImplemented()
            }
        }

        // 2. Canal Bluetooth Classic RFCOMM para Adaptador OBD2 ELM327
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, RFCOMM_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getPairedDevices" -> {
                        if (!ensureBluetoothPermissions()) {
                            result.success(emptyList<Map<String, String>>())
                            return@setMethodCallHandler
                        }
                        result.success(getBondedElmDevices())
                    }
                    "connect" -> {
                        val address = call.argument<String>("address")
                        if (address == null) {
                            result.error("NO_MAC", "Dirección MAC requerida", null)
                            return@setMethodCallHandler
                        }
                        if (!ensureBluetoothPermissions()) {
                            result.error("BT_PERM", "Permiso Bluetooth pendiente", null)
                            return@setMethodCallHandler
                        }
                        val gen = connectGeneration.incrementAndGet()
                        disconnectExecutor.execute {
                            abortActiveSockets(gen - 1)
                        }
                        connectExecutor.execute {
                            try {
                                connectRfcommSocket(address, gen)
                                runOnUiThread { result.success(true) }
                            } catch (e: Exception) {
                                runOnUiThread {
                                    result.error("RFCOMM_CONNECT_ERR", e.message, null)
                                }
                            }
                        }
                    }
                    "sendCommand" -> {
                        val command = call.argument<String>("command") ?: ""
                        val timeoutMs = call.argument<Int>("timeoutMs") ?: 1200
                        ioExecutor.execute {
                            try {
                                val rawResponse = sendRawElmCommand(command, timeoutMs)
                                runOnUiThread { result.success(rawResponse) }
                            } catch (e: Exception) {
                                runOnUiThread {
                                    result.error("RFCOMM_IO_ERR", e.message, null)
                                }
                            }
                        }
                    }
                    "disconnect" -> {
                        val cancelGen = connectGeneration.incrementAndGet()
                        disconnectExecutor.execute {
                            abortActiveSockets(cancelGen)
                            runOnUiThread { result.success(true) }
                        }
                    }
                    else -> result.notImplemented()
                }
            }

        // 4. Canal USB Host Serial para Adaptador OBD2 (FTDI / Vgate vLinker FS / CH340 / CP210x / PL2303)
        try {
            obdUsbBridge?.dispose()
            obdUsbBridge = ObdUsbSerialBridge(this).also {
                it.attach(flutterEngine.dartExecutor.binaryMessenger)
            }
        } catch (_: Throwable) {
        }
    }

    @Suppress("DEPRECATION")
    private fun resolveStreetNameNative(lat: Double, lng: Double): String {
        return try {
            val geocoder = Geocoder(this, Locale.getDefault())
            val addresses = geocoder.getFromLocation(lat, lng, 1)
            if (!addresses.isNullOrEmpty()) {
                val addr = addresses[0]
                val street = addr.thoroughfare?.trim()
                val subLoc = addr.subLocality?.trim()
                val locality = addr.locality?.trim()
                when {
                    !street.isNullOrEmpty() && !locality.isNullOrEmpty() -> "$street, $locality"
                    !street.isNullOrEmpty() -> street
                    !subLoc.isNullOrEmpty() && !locality.isNullOrEmpty() -> "$subLoc, $locality"
                    !locality.isNullOrEmpty() -> locality
                    !addr.getAddressLine(0).isNullOrEmpty() -> addr.getAddressLine(0)
                    else -> "Circuito GPS"
                }
            } else {
                "Circuito GPS"
            }
        } catch (_: Exception) {
            "Circuito GPS"
        }
    }

    private fun isNotificationListenerEnabled(): Boolean {
        return try {
            val enabledListeners = Settings.Secure.getString(
                contentResolver,
                "enabled_notification_listeners"
            ) ?: return false
            enabledListeners.contains(packageName)
        } catch (_: Exception) {
            false
        }
    }

    private fun getPrimaryMediaController(): MediaController? {
        if (!isNotificationListenerEnabled()) return null
        return try {
            val manager = getSystemService(Context.MEDIA_SESSION_SERVICE) as? MediaSessionManager
                ?: return null
            val component = ComponentName(this, RsMediaNotificationListenerService::class.java)
            val controllers = manager.getActiveSessions(component)
            if (controllers.isEmpty()) return null
            controllers.firstOrNull {
                it.playbackState?.state == PlaybackState.STATE_PLAYING
            } ?: controllers.firstOrNull {
                it.metadata != null
            } ?: controllers.firstOrNull()
        } catch (_: Exception) {
            null
        }
    }

    private fun resolveAppName(pkg: String?): String {
        if (pkg.isNullOrEmpty()) return "Reproductor del Sistema"
        return try {
            val appInfo = packageManager.getApplicationInfo(pkg, 0)
            packageManager.getApplicationLabel(appInfo).toString()
        } catch (_: Exception) {
            if (pkg.contains("spotify")) "Spotify" else "Reproductor Multimedia"
        }
    }

    private fun readSystemMediaSessionState(lastArtworkKey: String? = null): Map<String, Any?> {
        val volumeInfo = readAudioVolumeState()
        val hasPermission = isNotificationListenerEnabled()
        val controller = getPrimaryMediaController()

        if (controller != null) {
            val meta = controller.metadata
            val pb = controller.playbackState

            val title = meta?.getString(MediaMetadata.METADATA_KEY_TITLE)
                ?: meta?.getString(MediaMetadata.METADATA_KEY_DISPLAY_TITLE)
                ?: broadcastTitle
                ?: "Sin reproducción activa"
            val artist = meta?.getString(MediaMetadata.METADATA_KEY_ARTIST)
                ?: meta?.getString(MediaMetadata.METADATA_KEY_ALBUM_ARTIST)
                ?: meta?.getString(MediaMetadata.METADATA_KEY_WRITER)
                ?: broadcastArtist
                ?: "Reproduce música en tu dispositivo"
            val album = meta?.getString(MediaMetadata.METADATA_KEY_ALBUM)
                ?: broadcastAlbum
                ?: ""
            val durationMs = (meta?.getLong(MediaMetadata.METADATA_KEY_DURATION) ?: 0L)
                .coerceAtLeast(0L)

            val isPlaying = pb?.state == PlaybackState.STATE_PLAYING
            var positionMs = pb?.position ?: 0L
            if (isPlaying && pb != null && pb.lastPositionUpdateTime > 0L) {
                val elapsed = SystemClock.elapsedRealtime() - pb.lastPositionUpdateTime
                val speed = if (pb.playbackSpeed > 0f) pb.playbackSpeed else 1.0f
                positionMs += (elapsed * speed).toLong()
            }
            if (durationMs > 0L) {
                positionMs = positionMs.coerceIn(0L, durationMs)
            } else {
                positionMs = positionMs.coerceAtLeast(0L)
            }

            // Extraer Bitmap / URI de la carátula.
            // IMPORTANTE: Si cachedArtworkBytes es null (porque Spotify primero envía el título y
            // 300ms después carga el Bitmap), reintentamos leer el Bitmap en cada ciclo hasta obtenerlo.
            val artUri = meta?.getString(MediaMetadata.METADATA_KEY_ALBUM_ART_URI)
                ?: meta?.getString(MediaMetadata.METADATA_KEY_ART_URI)
                ?: meta?.getString(MediaMetadata.METADATA_KEY_DISPLAY_ICON_URI)

            val artKey = "${controller.packageName}|$title|$artist|$album|${artUri ?: ""}"
            if (artKey != cachedArtworkKey || (cachedArtworkBytes == null && cachedArtworkUri == null)) {
                val metaBmp: Bitmap? = meta?.getBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART)
                    ?: meta?.getBitmap(MediaMetadata.METADATA_KEY_ART)
                    ?: meta?.getBitmap(MediaMetadata.METADATA_KEY_DISPLAY_ICON)
                val contentBmp: Bitmap? = if (metaBmp == null) loadBitmapFromContentUri(artUri) else null
                val directBmp: Bitmap? = metaBmp ?: contentBmp

                if (directBmp != null) {
                    try {
                        cachedArtworkBytes = compressArtworkBitmap(directBmp)
                    } finally {
                        if (contentBmp != null && !contentBmp.isRecycled) {
                            contentBmp.recycle()
                        }
                    }
                    cachedArtworkUri = artUri
                    cachedArtworkKey = artKey
                } else if (!artUri.isNullOrEmpty() && (artUri.startsWith("http://") || artUri.startsWith("https://"))) {
                    cachedArtworkBytes = null
                    cachedArtworkUri = artUri
                    cachedArtworkKey = artKey
                } else if (artKey != cachedArtworkKey) {
                    // Cambió la canción pero el bitmap aún no llega: limpiar anterior y dejar listo para reintento
                    cachedArtworkBytes = null
                    cachedArtworkUri = null
                    cachedArtworkKey = artKey
                }
            }

            val artUnchanged = !lastArtworkKey.isNullOrEmpty() &&
                lastArtworkKey == cachedArtworkKey &&
                (cachedArtworkBytes != null || cachedArtworkUri != null)

            val customActionNames = pb?.customActions?.map {
                "${it.action}:${it.name}".lowercase(Locale.ROOT)
            } ?: emptyList()

            val srcPkg = controller.packageName
            return mapOf(
                "hasPermission" to hasPermission,
                "hasActiveSession" to true,
                "title" to title,
                "artist" to artist,
                "album" to album,
                "durationMs" to durationMs,
                "positionMs" to positionMs,
                "isPlaying" to isPlaying,
                "sourcePackage" to srcPkg,
                "sourceAppName" to resolveAppName(srcPkg),
                "artworkKey" to cachedArtworkKey,
                "artworkUnchanged" to artUnchanged,
                "albumArtBytes" to (if (artUnchanged) null else cachedArtworkBytes),
                "albumArtUri" to cachedArtworkUri,
                "supportsShuffle" to customActionNames.any { it.contains("shuffle") },
                "supportsRepeat" to customActionNames.any { it.contains("repeat") },
                "volume" to volumeInfo
            )
        }

        // Si se cerró la sesión de música, limpiar caché de carátula para que al volver a abrirla se recargue
        cachedArtworkKey = ""
        cachedArtworkBytes = null
        cachedArtworkUri = null

        val audioActive = (volumeInfo["isMusicActive"] as? Boolean) ?: broadcastIsPlaying
        var estPos = broadcastPositionMs
        if (broadcastIsPlaying && broadcastPositionTimestamp > 0L) {
            estPos += (SystemClock.elapsedRealtime() - broadcastPositionTimestamp)
        }
        if (broadcastDurationMs > 0L) {
            estPos = estPos.coerceIn(0L, broadcastDurationMs)
        }

        return mapOf(
            "hasPermission" to hasPermission,
            "hasActiveSession" to (broadcastTitle != null || audioActive),
            "title" to (broadcastTitle ?: if (audioActive) "Audio en reproducción" else "Reproductor en espera"),
            "artist" to (broadcastArtist ?: if (hasPermission) "Inicia una canción en tu reproductor favorito" else "Habilita el lector para mostrar carátula y progreso"),
            "album" to (broadcastAlbum ?: ""),
            "durationMs" to broadcastDurationMs,
            "positionMs" to estPos,
            "isPlaying" to audioActive,
            "sourcePackage" to (broadcastPackage ?: "com.spotify.music"),
            "sourceAppName" to resolveAppName(broadcastPackage),
            "artworkKey" to "",
            "artworkUnchanged" to false,
            "albumArtBytes" to null,
            "albumArtUri" to null,
            "supportsShuffle" to false,
            "supportsRepeat" to false,
            "volume" to volumeInfo
        )
    }

    private fun loadBitmapFromContentUri(uriStr: String?): Bitmap? {
        if (uriStr.isNullOrEmpty() || !uriStr.startsWith("content://")) return null
        return try {
            contentResolver.openInputStream(Uri.parse(uriStr))?.use { stream ->
                BitmapFactory.decodeStream(stream)
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun compressArtworkBitmap(source: Bitmap): ByteArray? {
        var scaled: Bitmap = source
        return try {
            val maxDim = 384
            val width = source.width
            val height = source.height
            scaled = if (width > maxDim || height > maxDim) {
                val ratio = width.toFloat() / height.toFloat()
                val targetW = if (ratio >= 1f) maxDim else (maxDim * ratio).roundToInt().coerceAtLeast(1)
                val targetH = if (ratio >= 1f) (maxDim / ratio).roundToInt().coerceAtLeast(1) else maxDim
                Bitmap.createScaledBitmap(source, targetW, targetH, true)
            } else {
                source
            }
            val out = ByteArrayOutputStream()
            scaled.compress(Bitmap.CompressFormat.JPEG, 82, out)
            out.toByteArray()
        } catch (_: Exception) {
            null
        } finally {
            if (scaled !== source && !scaled.isRecycled) {
                scaled.recycle()
            }
        }
    }

    private fun seekActiveMediaController(positionMs: Long): Boolean {
        return try {
            val controller = getPrimaryMediaController() ?: return false
            controller.transportControls.seekTo(positionMs.coerceAtLeast(0L))
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun triggerMediaShuffle(enabled: Boolean): Boolean {
        return try {
            val controller = getPrimaryMediaController() ?: return false
            val actions = controller.playbackState?.customActions ?: emptyList()
            val shuffleAction = actions.firstOrNull { action ->
                action.action.contains("shuffle", ignoreCase = true) ||
                    action.name.toString().contains("shuffle", ignoreCase = true) ||
                    action.name.toString().contains("aleatori", ignoreCase = true)
            }
            if (shuffleAction != null) {
                controller.transportControls.sendCustomAction(shuffleAction, null)
                return true
            }
            // Fallback estándar de MediaSessionCompat (AndroidX Media)
            val bundle = Bundle().apply {
                putInt(
                    "android.support.v4.media.session.action.ARGUMENT_SHUFFLE_MODE",
                    if (enabled) 1 else 0
                )
            }
            controller.transportControls.sendCustomAction(
                "android.support.v4.media.session.action.SET_SHUFFLE_MODE",
                bundle
            )
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun triggerMediaRepeat(mode: Int): Boolean {
        return try {
            val controller = getPrimaryMediaController() ?: return false
            val actions = controller.playbackState?.customActions ?: emptyList()
            val repeatAction = actions.firstOrNull { action ->
                action.action.contains("repeat", ignoreCase = true) ||
                    action.name.toString().contains("repeat", ignoreCase = true) ||
                    action.name.toString().contains("repetir", ignoreCase = true)
            }
            if (repeatAction != null) {
                controller.transportControls.sendCustomAction(repeatAction, null)
                return true
            }
            // Fallback estándar de MediaSessionCompat (0 = OFF, 1 = ONE, 2 = ALL)
            val bundle = Bundle().apply {
                putInt(
                    "android.support.v4.media.session.action.ARGUMENT_REPEAT_MODE",
                    mode.coerceIn(0, 2)
                )
            }
            controller.transportControls.sendCustomAction(
                "android.support.v4.media.session.action.SET_REPEAT_MODE",
                bundle
            )
            true
        } catch (_: Exception) {
            false
        }
    }

    @Suppress("DEPRECATION")
    private fun isPackageInstalled(pkg: String): Boolean {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                packageManager.getPackageInfo(pkg, PackageManager.PackageInfoFlags.of(0))
            } else {
                packageManager.getPackageInfo(pkg, 0)
            }
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun detectHeadUnitPlatform(audio: AudioManager): Pair<String, Boolean> {
        val fytPackages = listOf("com.syu.ms", "com.syu.bt")
        if (fytPackages.any { isPackageInstalled(it) }) {
            return "fyt" to true
        }
        val topwayPackages = listOf("com.ts.MainUI", "com.ts.MainUI8", "com.tw.service", "com.tw.car")
        if (topwayPackages.any { isPackageInstalled(it) }) {
            return "topway" to true
        }
        val xyAutoPackages = listOf("com.xyauto.Settings", "com.xyauto.car", "com.forfan.carassist", "com.autochips.car")
        if (xyAutoPackages.any { isPackageInstalled(it) }) {
            return "xyauto" to true
        }
        val microntekPackages = listOf("com.microntek.service", "android.microntek.service")
        if (microntekPackages.any { isPackageInstalled(it) }) {
            return "microntek" to true
        }

        val isAutomotiveFeature = try {
            packageManager.hasSystemFeature(PackageManager.FEATURE_AUTOMOTIVE)
        } catch (_: Throwable) {
            false
        }
        val fingerprintText = listOf(
            Build.MANUFACTURER,
            Build.BRAND,
            Build.MODEL,
            Build.BOARD,
            Build.HARDWARE,
            Build.DEVICE,
            Build.PRODUCT,
            Build.DISPLAY
        ).joinToString(" ").lowercase(Locale.ROOT)

        val fytHints = listOf("uis7862", "uis8581", "ums512", "sp9853", "sc9853", "sc9863", "fyt", "qf001")
        if (fytHints.any { fingerprintText.contains(it) }) {
            return "fyt" to true
        }
        val topwayHints = listOf("ts10", "ts18", "ts7", "topway", "t3l", "allwinner")
        if (topwayHints.any { fingerprintText.contains(it) }) {
            return "topway" to true
        }
        val xyHints = listOf("8227l", "ac8227", "ac8257", "ac8259", "yt9216", "yt9213", "yt5760", "xyauto", "autochips", "jcac", "evb3561", "jancar", "mt8227")
        if (xyHints.any { fingerprintText.contains(it) }) {
            return "xyauto" to true
        }
        val mtcHints = listOf("mtcd", "mtce", "mtcb", "mtcp", "microntek", "hct", "rk3368", "px5", "px6")
        if (mtcHints.any { fingerprintText.contains(it) }) {
            return "microntek" to true
        }

        val volumeFixed = try {
            audio.isVolumeFixed
        } catch (_: Throwable) {
            false
        }
        if (isAutomotiveFeature || volumeFixed) {
            return "generic_headunit" to true
        }
        return "standard_android" to false
    }

    private fun readDeviceHardwareProfile(): Map<String, Any> {
        return try {
            val sensorManager = getSystemService(Context.SENSOR_SERVICE) as? SensorManager
            val hasAccelerometer = sensorManager?.getDefaultSensor(Sensor.TYPE_ACCELEROMETER) != null
            val hasGyroscope = sensorManager?.getDefaultSensor(Sensor.TYPE_GYROSCOPE) != null
            val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
            val (platform, isHeadUnit) = detectHeadUnitPlatform(audio)
            if (platform == "fyt") {
                ensureFytToolkitBound()
            }
            val current = audio.getStreamVolume(AudioManager.STREAM_MUSIC)
            val max = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC).coerceAtLeast(1)
            val effectiveBackend = resolvePredictedVolumeBackend(audio, platform, isHeadUnit)

            mapOf(
                "hasAccelerometer" to hasAccelerometer,
                "hasGyroscope" to hasGyroscope,
                "isVolumeFixed" to audio.isVolumeFixed,
                "detectedPlatform" to platform,
                "isHeadUnit" to isHeadUnit,
                "volumeBackend" to effectiveBackend,
                "manufacturer" to (Build.MANUFACTURER ?: ""),
                "brand" to (Build.BRAND ?: ""),
                "model" to (Build.MODEL ?: ""),
                "board" to (Build.BOARD ?: ""),
                "hardware" to (Build.HARDWARE ?: ""),
                "androidRelease" to (Build.VERSION.RELEASE ?: ""),
                "sdkInt" to Build.VERSION.SDK_INT,
                "musicCurrent" to current,
                "musicMax" to max
            )
        } catch (_: Exception) {
            mapOf(
                "hasAccelerometer" to false,
                "hasGyroscope" to false,
                "isVolumeFixed" to false,
                "detectedPlatform" to "standard_android",
                "isHeadUnit" to false,
                "volumeBackend" to "android_stream",
                "manufacturer" to "",
                "brand" to "",
                "model" to "",
                "board" to "",
                "hardware" to "",
                "androidRelease" to "",
                "sdkInt" to Build.VERSION.SDK_INT,
                "musicCurrent" to 10,
                "musicMax" to 15
            )
        }
    }

    private fun readAudioVolumeState(): Map<String, Any> {
        return try {
            val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
            val (platform, isHeadUnit) = detectHeadUnitPlatform(audio)
            if (platform == "fyt" && fytSoundModuleBinder == null) {
                ensureFytToolkitBound()
            }

            var current = audio.getStreamVolume(AudioManager.STREAM_MUSIC)
            var max = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC).coerceAtLeast(1)

            if (isHeadUnit) {
                if (platform == "fyt" && fytSoundModuleBinder != null) {
                    val fytVol = tryReadFytSoundVolume()
                    if (fytVol != null) {
                        fytTrackedVolume = fytVol.first
                        fytMaxVolume = fytVol.second
                    }
                    current = fytTrackedVolume.coerceIn(0, fytMaxVolume)
                    max = fytMaxVolume.coerceAtLeast(1)
                } else {
                    tryReadCarAudioVolume()?.let { (carCur, carMax) ->
                        current = carCur
                        max = carMax.coerceAtLeast(1)
                    }
                }
            }

            val isMuted = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && current == 0) {
                true
            } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                audio.isStreamMute(AudioManager.STREAM_MUSIC) && current == 0
            } else {
                current == 0
            }
            val percent = (current.toDouble() / max.toDouble()).coerceIn(0.0, 1.0)
            mapOf(
                "current" to current,
                "max" to max,
                "percent" to percent,
                "isMuted" to isMuted,
                "isMusicActive" to audio.isMusicActive,
                "isVolumeFixed" to audio.isVolumeFixed,
                "detectedPlatform" to platform,
                "isHeadUnit" to isHeadUnit,
                "volumeBackend" to resolvePredictedVolumeBackend(audio, platform, isHeadUnit)
            )
        } catch (_: Exception) {
            mapOf(
                "current" to 10,
                "max" to 15,
                "percent" to 0.66,
                "isMuted" to false,
                "isMusicActive" to false,
                "isVolumeFixed" to false,
                "detectedPlatform" to "standard_android",
                "isHeadUnit" to false,
                "volumeBackend" to "android_stream"
            )
        }
    }

    private fun resolvePredictedVolumeBackend(
        audio: AudioManager,
        platform: String,
        isHeadUnit: Boolean
    ): String {
        if (!isHeadUnit && !audio.isVolumeFixed) return "android_stream"
        if (platform == "fyt" && fytSoundModuleBinder != null) return "fyt_mcu"
        if (lastVolumeBackend != "android_stream") return lastVolumeBackend
        if (platform == "microntek") return "microntek_mcu"
        return "master_key_event"
    }

    private fun ensureFytToolkitBound() {
        if (fytSoundModuleBinder != null || fytServiceBound) return
        try {
            val primaryIntent = Intent("com.syu.ms.toolkit").apply {
                setPackage("com.syu.ms")
            }
            var bound = bindService(primaryIntent, fytServiceConnection, Context.BIND_AUTO_CREATE)
            if (!bound) {
                val explicitIntent = Intent("com.syu.ms.toolkit").apply {
                    component = ComponentName("com.syu.ms", "app.ToolkitService")
                }
                bound = bindService(explicitIntent, fytServiceConnection, Context.BIND_AUTO_CREATE)
            }
            fytServiceBound = bound
        } catch (_: Exception) {
            fytServiceBound = false
        }
    }

    private fun tryUnbindFytToolkit() {
        try {
            if (fytServiceBound) {
                unbindService(fytServiceConnection)
            }
        } catch (_: Exception) {
        } finally {
            fytServiceBound = false
            fytToolkitBinder = null
            fytSoundModuleBinder = null
        }
    }

    private fun queryFytRemoteModule(toolkitBinder: IBinder?, moduleCode: Int): IBinder? {
        if (toolkitBinder == null) return null
        val data = Parcel.obtain()
        val reply = Parcel.obtain()
        return try {
            data.writeInterfaceToken("com.syu.ipc.IRemoteToolkit")
            data.writeInt(moduleCode)
            toolkitBinder.transact(IBinder.FIRST_CALL_TRANSACTION, data, reply, 0)
            reply.readException()
            reply.readStrongBinder()
        } catch (_: Throwable) {
            null
        } finally {
            data.recycle()
            reply.recycle()
        }
    }

    private fun trySendFytSoundVolume(cmdArg: Int): Boolean {
        val soundBinder = fytSoundModuleBinder ?: return false
        val data = Parcel.obtain()
        val reply = Parcel.obtain()
        return try {
            data.writeInterfaceToken("com.syu.ipc.IRemoteModule")
            data.writeInt(0) // C_VOLUME = 0
            data.writeIntArray(intArrayOf(cmdArg))
            data.writeFloatArray(null)
            data.writeStringArray(null)
            soundBinder.transact(IBinder.FIRST_CALL_TRANSACTION, data, reply, 0)
            reply.readException()
            true
        } catch (_: Throwable) {
            false
        } finally {
            data.recycle()
            reply.recycle()
        }
    }

    private fun tryReadFytSoundVolume(): Pair<Int, Int>? {
        val soundBinder = fytSoundModuleBinder ?: return null
        val data = Parcel.obtain()
        val reply = Parcel.obtain()
        return try {
            data.writeInterfaceToken("com.syu.ipc.IRemoteModule")
            data.writeInt(2) // U_VOLUME = 2
            data.writeIntArray(null)
            data.writeFloatArray(null)
            data.writeStringArray(null)
            val ok = soundBinder.transact(IBinder.FIRST_CALL_TRANSACTION + 1, data, reply, 0)
            if (!ok) return null
            reply.readException()
            if (reply.readInt() == 0) return null
            val ints = reply.createIntArray()
            if (ints != null && ints.isNotEmpty()) {
                val cur = ints[0].coerceAtLeast(0)
                val max = fytMaxVolume.coerceAtLeast(if (cur > 36) cur else 36)
                cur to max
            } else {
                null
            }
        } catch (_: Throwable) {
            null
        } finally {
            data.recycle()
            reply.recycle()
        }
    }

    private fun resolveEffectiveVolumeMode(requestedMode: String, audio: AudioManager): String {
        return when (requestedMode) {
            "standard", "headunit_hybrid", "system_overlay" -> requestedMode
            else -> {
                val (_, isHeadUnit) = detectHeadUnitPlatform(audio)
                if (isHeadUnit || audio.isVolumeFixed) "headunit_hybrid" else "standard"
            }
        }
    }

    private fun triggerSystemVolumePanel(): Map<String, Any> {
        return try {
            val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
            audio.adjustVolume(AudioManager.ADJUST_SAME, AudioManager.FLAG_SHOW_UI)
            readAudioVolumeState()
        } catch (_: Exception) {
            readAudioVolumeState()
        }
    }

    private fun dispatchVolumeKeyFallback(keyCode: Int) {
        try {
            runOnUiThread {
                try {
                    val now = SystemClock.uptimeMillis()
                    dispatchKeyEvent(KeyEvent(now, now, KeyEvent.ACTION_DOWN, keyCode, 0))
                    dispatchKeyEvent(KeyEvent(now, now, KeyEvent.ACTION_UP, keyCode, 0))
                } catch (_: Exception) {
                }
            }
        } catch (_: Exception) {
        }
    }

    private fun tryReadCarAudioVolume(): Pair<Int, Int>? {
        return try {
            val carClass = Class.forName("android.car.Car")
            val createCar = carClass.getMethod("createCar", Context::class.java)
            val carObj = createCar.invoke(null, applicationContext) ?: return null
            try {
                val getCarManager = carClass.getMethod("getCarManager", String::class.java)
                val audioMgr = getCarManager.invoke(carObj, "audio") ?: return null
                val camClass = audioMgr.javaClass
                val getGroupVolume = camClass.getMethod(
                    "getGroupVolume",
                    Int::class.javaPrimitiveType,
                    Int::class.javaPrimitiveType
                )
                val getGroupMax = camClass.getMethod(
                    "getGroupMaxVolume",
                    Int::class.javaPrimitiveType,
                    Int::class.javaPrimitiveType
                )
                val cur = getGroupVolume.invoke(audioMgr, 0, 0) as Int
                val max = (getGroupMax.invoke(audioMgr, 0, 0) as Int).coerceAtLeast(1)
                cur to max
            } finally {
                try {
                    carClass.getMethod("disconnect").invoke(carObj)
                } catch (_: Throwable) {
                }
            }
        } catch (_: Throwable) {
            null
        }
    }

    private fun trySetCarAudioVolume(targetPercent: Double): Boolean {
        return try {
            val carClass = Class.forName("android.car.Car")
            val createCar = carClass.getMethod("createCar", Context::class.java)
            val carObj = createCar.invoke(null, applicationContext) ?: return false
            try {
                val getCarManager = carClass.getMethod("getCarManager", String::class.java)
                val audioMgr = getCarManager.invoke(carObj, "audio") ?: return false
                val camClass = audioMgr.javaClass
                val getGroupMax = camClass.getMethod(
                    "getGroupMaxVolume",
                    Int::class.javaPrimitiveType,
                    Int::class.javaPrimitiveType
                )
                val getGroupMin = camClass.getMethod(
                    "getGroupMinVolume",
                    Int::class.javaPrimitiveType,
                    Int::class.javaPrimitiveType
                )
                val setGroupVolume = camClass.getMethod(
                    "setGroupVolume",
                    Int::class.javaPrimitiveType,
                    Int::class.javaPrimitiveType,
                    Int::class.javaPrimitiveType,
                    Int::class.javaPrimitiveType
                )
                val max = getGroupMax.invoke(audioMgr, 0, 0) as Int
                val min = getGroupMin.invoke(audioMgr, 0, 0) as Int
                val target = min + (targetPercent.coerceIn(0.0, 1.0) * (max - min)).roundToInt()
                setGroupVolume.invoke(audioMgr, 0, 0, target.coerceIn(min, max), AudioManager.FLAG_SHOW_UI)
                lastVolumeBackend = "car_audio"
                true
            } finally {
                try {
                    carClass.getMethod("disconnect").invoke(carObj)
                } catch (_: Throwable) {
                }
            }
        } catch (_: Throwable) {
            false
        }
    }

    private fun tryAdjustCarAudioVolume(delta: Int, toggleMute: Boolean): Boolean {
        return try {
            val carClass = Class.forName("android.car.Car")
            val createCar = carClass.getMethod("createCar", Context::class.java)
            val carObj = createCar.invoke(null, applicationContext) ?: return false
            try {
                val getCarManager = carClass.getMethod("getCarManager", String::class.java)
                val audioMgr = getCarManager.invoke(carObj, "audio") ?: return false
                val camClass = audioMgr.javaClass
                if (toggleMute) {
                    val setMute = camClass.methods.firstOrNull {
                        it.name == "setMasterMute" && it.parameterTypes.size == 2
                    }
                    if (setMute != null) {
                        val isMutedMethod = camClass.methods.firstOrNull {
                            it.name == "isMasterMuted" && it.parameterTypes.size == 1
                        }
                        val curMute = (isMutedMethod?.invoke(audioMgr, 0) as? Boolean) ?: false
                        setMute.invoke(audioMgr, !curMute, 0)
                        lastVolumeBackend = "car_audio"
                        return true
                    }
                } else if (delta != 0) {
                    val getGroupVolume = camClass.getMethod(
                        "getGroupVolume",
                        Int::class.javaPrimitiveType,
                        Int::class.javaPrimitiveType
                    )
                    val getGroupMax = camClass.getMethod(
                        "getGroupMaxVolume",
                        Int::class.javaPrimitiveType,
                        Int::class.javaPrimitiveType
                    )
                    val getGroupMin = camClass.getMethod(
                        "getGroupMinVolume",
                        Int::class.javaPrimitiveType,
                        Int::class.javaPrimitiveType
                    )
                    val setGroupVolume = camClass.getMethod(
                        "setGroupVolume",
                        Int::class.javaPrimitiveType,
                        Int::class.javaPrimitiveType,
                        Int::class.javaPrimitiveType,
                        Int::class.javaPrimitiveType
                    )
                    val cur = getGroupVolume.invoke(audioMgr, 0, 0) as Int
                    val max = getGroupMax.invoke(audioMgr, 0, 0) as Int
                    val min = getGroupMin.invoke(audioMgr, 0, 0) as Int
                    val next = (cur + delta).coerceIn(min, max)
                    setGroupVolume.invoke(audioMgr, 0, 0, next, AudioManager.FLAG_SHOW_UI)
                    lastVolumeBackend = "car_audio"
                    return true
                }
                false
            } finally {
                try {
                    carClass.getMethod("disconnect").invoke(carObj)
                } catch (_: Throwable) {
                }
            }
        } catch (_: Throwable) {
            false
        }
    }

    private fun applyHeadUnitVolumeStep(
        audio: AudioManager,
        platform: String,
        delta: Int,
        toggleMute: Boolean
    ) {
        val dir = when {
            toggleMute -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) AudioManager.ADJUST_TOGGLE_MUTE else AudioManager.ADJUST_MUTE
            delta > 0 -> AudioManager.ADJUST_RAISE
            delta < 0 -> AudioManager.ADJUST_LOWER
            else -> AudioManager.ADJUST_SAME
        }

        // 1. FYT / SYU (UIS7862 / UIS8581): comando directo al módulo SOUND de com.syu.ms
        if (platform == "fyt") {
            ensureFytToolkitBound()
            val fytCmd = when {
                toggleMute -> -3 // C_VOLUME VOL_MUTE
                delta > 0 -> -1  // C_VOLUME VOL_PLUS
                delta < 0 -> -2  // C_VOLUME VOL_MINUS
                else -> null
            }
            if (fytCmd != null && trySendFytSoundVolume(fytCmd)) {
                lastVolumeBackend = "fyt_mcu"
                if (delta != 0) {
                    fytTrackedVolume = (fytTrackedVolume + delta).coerceIn(0, fytMaxVolume)
                }
                return
            }
        }

        // 2. Android Automotive CarAudioManager (pantalla con HAL automotive)
        if (tryAdjustCarAudioVolume(delta, toggleMute)) {
            return
        }

        // 3. Microntek (MTCD/MTCE): broadcast nativo al MCU
        if (platform == "microntek") {
            try {
                val mtcKey = when {
                    toggleMute -> 258
                    delta > 0 -> 273
                    else -> 281
                }
                sendBroadcast(
                    Intent("com.microntek.irkeyDown").putExtra("keyCode", mtcKey)
                )
                lastVolumeBackend = "microntek_mcu"
            } catch (_: Exception) {
            }
        }

        // 4. Master Volume del sistema sin forzar STREAM_MUSIC (interceptado por Topway MainUI / XYAuto / MCU)
        try {
            audio.adjustVolume(dir, AudioManager.FLAG_SHOW_UI)
            if (lastVolumeBackend == "android_stream") {
                lastVolumeBackend = "master_key_event"
            }
        } catch (_: Exception) {
        }
        try {
            audio.adjustSuggestedStreamVolume(
                dir,
                AudioManager.USE_DEFAULT_STREAM_TYPE,
                AudioManager.FLAG_SHOW_UI
            )
        } catch (_: Exception) {
        }

        // 5. Despachar evento físico Hardware KEYCODE_VOLUME_* para disparar el OSD y amplificador MCU
        val keyCode = when {
            toggleMute -> KeyEvent.KEYCODE_VOLUME_MUTE
            delta > 0 -> KeyEvent.KEYCODE_VOLUME_UP
            delta < 0 -> KeyEvent.KEYCODE_VOLUME_DOWN
            else -> KeyEvent.KEYCODE_UNKNOWN
        }
        if (keyCode != KeyEvent.KEYCODE_UNKNOWN) {
            dispatchVolumeKeyFallback(keyCode)
        }
    }

    /**
     * Ajusta el volumen multimedia de forma adaptativa:
     * - En teléfonos/tablets (`standard`): ajuste silencioso directo sobre STREAM_MUSIC (flags = 0).
     * - En pantallas automotrices chinas (`headunit_hybrid` / `system_overlay`): usa estrategia
     *   FYT Binder MCU + CarAudioManager + adjustVolume maestro / KeyEvent MCU sin quedarse
     *   en el mezclador secundario de Android cuando existe volumen MCU del coche.
     */
    private fun setMediaVolumePercent(percent: Double, volumeMode: String = "auto"): Map<String, Any> {
        return try {
            val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
            val effective = resolveEffectiveVolumeMode(volumeMode, audio)
            val (platform, _) = detectHeadUnitPlatform(audio)
            val max = audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC).coerceAtLeast(1)
            val targetStep = (percent.coerceIn(0.0, 1.0) * max).roundToInt().coerceIn(0, max)

            when (effective) {
                "standard" -> {
                    lastVolumeBackend = "android_stream"
                    audio.setStreamVolume(AudioManager.STREAM_MUSIC, targetStep, 0)
                }
                "system_overlay" -> {
                    lastVolumeBackend = "master_key_event"
                    audio.adjustVolume(AudioManager.ADJUST_SAME, AudioManager.FLAG_SHOW_UI)
                }
                else -> {
                    if (platform == "fyt") {
                        ensureFytToolkitBound()
                        val targetFyt = (percent.coerceIn(0.0, 1.0) * fytMaxVolume).roundToInt().coerceIn(0, fytMaxVolume)
                        if (trySendFytSoundVolume(targetFyt)) {
                            lastVolumeBackend = "fyt_mcu"
                            fytTrackedVolume = targetFyt
                            return readAudioVolumeState()
                        }
                    }

                    if (trySetCarAudioVolume(percent)) {
                        return readAudioVolumeState()
                    }

                    val currentStep = audio.getStreamVolume(AudioManager.STREAM_MUSIC)
                    val delta = targetStep - currentStep
                    if (delta != 0) {
                        val stepCount = kotlin.math.abs(delta).coerceIn(1, 3)
                        val stepDir = if (delta > 0) 1 else -1
                        repeat(stepCount) {
                            applyHeadUnitVolumeStep(audio, platform, stepDir, toggleMute = false)
                        }
                    } else {
                        audio.adjustVolume(AudioManager.ADJUST_SAME, AudioManager.FLAG_SHOW_UI)
                    }
                }
            }
            readAudioVolumeState()
        } catch (_: Exception) {
            readAudioVolumeState()
        }
    }

    private fun adjustMediaVolumeStep(
        delta: Int,
        toggleMute: Boolean,
        volumeMode: String = "auto"
    ): Map<String, Any> {
        return try {
            val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
            val effective = resolveEffectiveVolumeMode(volumeMode, audio)
            val (platform, _) = detectHeadUnitPlatform(audio)

            when (effective) {
                "standard" -> {
                    if (toggleMute && Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                        audio.adjustStreamVolume(
                            AudioManager.STREAM_MUSIC,
                            AudioManager.ADJUST_TOGGLE_MUTE,
                            0
                        )
                    } else if (delta > 0) {
                        audio.adjustStreamVolume(
                            AudioManager.STREAM_MUSIC,
                            AudioManager.ADJUST_RAISE,
                            0
                        )
                    } else if (delta < 0) {
                        audio.adjustStreamVolume(
                            AudioManager.STREAM_MUSIC,
                            AudioManager.ADJUST_LOWER,
                            0
                        )
                    }
                }
                "system_overlay" -> {
                    val dir = when {
                        toggleMute -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) AudioManager.ADJUST_TOGGLE_MUTE else AudioManager.ADJUST_MUTE
                        delta > 0 -> AudioManager.ADJUST_RAISE
                        delta < 0 -> AudioManager.ADJUST_LOWER
                        else -> AudioManager.ADJUST_SAME
                    }
                    audio.adjustStreamVolume(AudioManager.STREAM_MUSIC, dir, AudioManager.FLAG_SHOW_UI)
                    audio.adjustVolume(dir, AudioManager.FLAG_SHOW_UI)
                }
                else -> {
                    applyHeadUnitVolumeStep(audio, platform, delta, toggleMute)
                }
            }
            readAudioVolumeState()
        } catch (_: Exception) {
            readAudioVolumeState()
        }
    }

    private fun dispatchSystemMediaKey(command: String): Map<String, Any?> {
        try {
            val controller = getPrimaryMediaController()
            if (controller != null) {
                val controls = controller.transportControls
                val isPlaying = controller.playbackState?.state == PlaybackState.STATE_PLAYING
                when (command) {
                    "next" -> controls.skipToNext()
                    "previous" -> controls.skipToPrevious()
                    "play" -> controls.play()
                    "pause" -> controls.pause()
                    "stop" -> controls.stop()
                    else -> if (isPlaying) controls.pause() else controls.play()
                }
                return readSystemMediaSessionState()
            }

            if (ohuMediaKeyBridgeEnabled && isOpenHeadunitSessionActive()) {
                if (dispatchOpenHeadunitMediaKey(command)) {
                    return readSystemMediaSessionState()
                }
            }

            val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
            val keyCode = when (command) {
                "next" -> KeyEvent.KEYCODE_MEDIA_NEXT
                "previous" -> KeyEvent.KEYCODE_MEDIA_PREVIOUS
                "play" -> KeyEvent.KEYCODE_MEDIA_PLAY
                "pause" -> KeyEvent.KEYCODE_MEDIA_PAUSE
                "stop" -> KeyEvent.KEYCODE_MEDIA_STOP
                else -> KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE
            }
            val now = SystemClock.uptimeMillis()
            val downEvent = KeyEvent(now, now, KeyEvent.ACTION_DOWN, keyCode, 0)
            val upEvent = KeyEvent(now, now, KeyEvent.ACTION_UP, keyCode, 0)
            audio.dispatchMediaKeyEvent(downEvent)
            audio.dispatchMediaKeyEvent(upEvent)
        } catch (_: Exception) {
        }
        return readSystemMediaSessionState()
    }

    private fun ensureBluetoothPermissions(): Boolean {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val hasConnect = ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.BLUETOOTH_CONNECT
            ) == PackageManager.PERMISSION_GRANTED
            val hasScan = ContextCompat.checkSelfPermission(
                this,
                Manifest.permission.BLUETOOTH_SCAN
            ) == PackageManager.PERMISSION_GRANTED

            if (!hasConnect || !hasScan) {
                ActivityCompat.requestPermissions(
                    this,
                    arrayOf(
                        Manifest.permission.BLUETOOTH_CONNECT,
                        Manifest.permission.BLUETOOTH_SCAN
                    ),
                    BT_PERMISSION_REQ_CODE
                )
                return false
            }
        }
        return true
    }

    private fun playSynthesizedTone(
        frequencyHz: Int,
        durationMs: Int,
        volume: Double,
        repeatCount: Int,
        gapMs: Int
    ) {
        val sampleRate = 22050
        val safeFreq = frequencyHz.coerceIn(220, 4000)
        val safeDurationMs = durationMs.coerceIn(25, 500)
        val safeRepeats = repeatCount.coerceIn(1, 3)
        val safeGapMs = gapMs.coerceIn(20, 300)
        val safeVol = volume.coerceIn(0.05, 1.0)

        val pulseSamples = (sampleRate * safeDurationMs) / 1000
        val gapSamples = (sampleRate * safeGapMs) / 1000
        val fadeSamples = ((sampleRate * 5) / 1000).coerceAtLeast(1)
        val totalSamples = (pulseSamples * safeRepeats) + (gapSamples * (safeRepeats - 1))
        if (totalSamples <= 0) return

        val pcm = ShortArray(totalSamples)
        var offset = 0
        for (rep in 0 until safeRepeats) {
            for (i in 0 until pulseSamples) {
                var env = 1.0
                if (i < fadeSamples) {
                    env = i.toDouble() / fadeSamples.toDouble()
                } else if (i > pulseSamples - fadeSamples) {
                    env = (pulseSamples - i).toDouble() / fadeSamples.toDouble()
                }
                val sample = sin(2.0 * PI * safeFreq * i / sampleRate) * env * safeVol
                pcm[offset + i] = (sample * Short.MAX_VALUE).roundToInt()
                    .coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt()).toShort()
            }
            offset += pulseSamples
            if (rep < safeRepeats - 1) {
                offset += gapSamples
            }
        }

        val totalMs = (safeDurationMs * safeRepeats) + (safeGapMs * (safeRepeats - 1)) + 30L
        playPcmSonification(pcm, sampleRate, totalMs)
    }

    private fun initButtonSoundPool() {
        try {
            val pool = SoundPool.Builder()
                .setMaxStreams(2)
                .setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                        .build()
                )
                .build()
            pool.setOnLoadCompleteListener { _, sampleId, status ->
                if (status == 0) {
                    buttonSoundLoaded[sampleId] = true
                }
            }
            buttonSoundPool = pool
            backgroundTaskExecutor.execute {
                val sampleRate = 22050
                for (soundId in listOf("soft", "lcd", "chime")) {
                    try {
                        val pcm = synthesizeButtonSoundPcm(soundId, 1.0, sampleRate) ?: continue
                        val wavFile = File(cacheDir, "rs_tactile_${soundId}_v1.wav")
                        writePcm16MonoWavFile(wavFile, pcm, sampleRate)
                        if (buttonSoundPool === pool) {
                            val sid = pool.load(wavFile.absolutePath, 1)
                            if (sid > 0) {
                                buttonSoundSampleIds[soundId] = sid
                            }
                        }
                    } catch (_: Exception) {
                    }
                }
            }
        } catch (_: Exception) {
            buttonSoundPool = null
        }
    }

    private fun releaseButtonSoundPlayer() {
        buttonSoundGen.incrementAndGet()
        val prevStream = lastButtonStreamId.getAndSet(0)
        if (prevStream != 0) {
            try {
                buttonSoundPool?.stop(prevStream)
            } catch (_: Exception) {
            }
        }
        try {
            buttonSoundPool?.release()
        } catch (_: Exception) {
        }
        buttonSoundPool = null
        buttonSoundSampleIds.clear()
        buttonSoundLoaded.clear()
        stopActiveFallbackButtonTrack()
    }

    private fun stopActiveFallbackButtonTrack() {
        val prevTrack = activeFallbackButtonTrack
        activeFallbackButtonTrack = null
        if (prevTrack != null) {
            try {
                prevTrack.pause()
            } catch (_: Exception) {
            }
            try {
                prevTrack.flush()
            } catch (_: Exception) {
            }
            try {
                prevTrack.stop()
            } catch (_: Exception) {
            }
            try {
                prevTrack.release()
            } catch (_: Exception) {
            }
        }
    }

    private fun writePcm16MonoWavFile(file: File, pcm: ShortArray, sampleRate: Int) {
        val dataSize = pcm.size * 2
        val buffer = ByteBuffer.allocate(44 + dataSize).order(ByteOrder.LITTLE_ENDIAN)
        buffer.put('R'.code.toByte())
        buffer.put('I'.code.toByte())
        buffer.put('F'.code.toByte())
        buffer.put('F'.code.toByte())
        buffer.putInt(36 + dataSize)
        buffer.put('W'.code.toByte())
        buffer.put('A'.code.toByte())
        buffer.put('V'.code.toByte())
        buffer.put('E'.code.toByte())
        buffer.put('f'.code.toByte())
        buffer.put('m'.code.toByte())
        buffer.put('t'.code.toByte())
        buffer.put(' '.code.toByte())
        buffer.putInt(16) // PCM chunk size
        buffer.putShort(1.toShort()) // AudioFormat = PCM
        buffer.putShort(1.toShort()) // NumChannels = Mono
        buffer.putInt(sampleRate)
        buffer.putInt(sampleRate * 2) // ByteRate
        buffer.putShort(2.toShort()) // BlockAlign
        buffer.putShort(16.toShort()) // BitsPerSample
        buffer.put('d'.code.toByte())
        buffer.put('a'.code.toByte())
        buffer.put('t'.code.toByte())
        buffer.put('a'.code.toByte())
        buffer.putInt(dataSize)
        for (sample in pcm) {
            buffer.putShort(sample)
        }
        FileOutputStream(file).use { out ->
            out.write(buffer.array())
            out.flush()
        }
    }

    private fun synthesizeButtonSoundPcm(
        soundId: String,
        volume: Double,
        sampleRate: Int = 22050,
    ): ShortArray? {
        val safeVol = volume.coerceIn(0.0, 1.0)
        if (safeVol <= 0.0 || soundId == "off") return null

        val durationSec = when (soundId) {
            "soft" -> 0.065
            "lcd" -> 0.100
            "chime" -> 0.190
            else -> return null
        }
        val totalSamples = (sampleRate * durationSec).roundToInt().coerceAtLeast(1)
        val raw = DoubleArray(totalSamples)
        var seed = 731L
        var peak = 0.0

        for (i in 0 until totalSamples) {
            val t = i.toDouble() / sampleRate.toDouble()
            var value = 0.0
            when (soundId) {
                "soft" -> {
                    seed = (seed * 1664525L + 1013904223L) and 0xFFFFFFFFL
                    val noise = (seed.toDouble() / 4294967296.0) * 2.0 - 1.0
                    value = (0.9 * sin(2.0 * PI * 1350.0 * t) + 0.1 * noise) * exp(-t * 24.0)
                }
                "lcd" -> {
                    value = sin(2.0 * PI * 1600.0 * t) + 0.12 * sin(2.0 * PI * 4800.0 * t)
                }
                "chime" -> {
                    val local = if (t < 0.080) t else t - 0.110
                    if (local >= 0.0 && local < 0.080) {
                        val freq = if (t < 0.080) 1050.0 else 1400.0
                        val noteEnv = min(1.0, min(local / 0.004, (0.080 - local) / 0.008))
                        value = sin(2.0 * PI * freq * local) * noteEnv
                    }
                }
            }
            val env = min(1.0, min(t / 0.002, (durationSec - t) / 0.004)).coerceAtLeast(0.0)
            val sample = value * env
            raw[i] = sample
            peak = max(peak, abs(sample))
        }

        val scale = if (peak > 0.0) (0.92 * safeVol) / peak else 0.0
        return ShortArray(totalSamples) { idx ->
            (raw[idx] * scale * Short.MAX_VALUE)
                .roundToInt()
                .coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt())
                .toShort()
        }
    }

    private fun playButtonSoundLowLatency(soundId: String, volume: Double) {
        val vol = volume.coerceIn(0.0, 1.0).toFloat()
        if (vol <= 0f || soundId == "off") return

        val gen = buttonSoundGen.incrementAndGet()
        val pool = buttonSoundPool
        val sampleId = buttonSoundSampleIds[soundId]
        if (pool != null && sampleId != null && buttonSoundLoaded[sampleId] == true) {
            try {
                val prev = lastButtonStreamId.getAndSet(0)
                if (prev != 0) {
                    pool.stop(prev)
                }
                val streamId = pool.play(sampleId, vol, vol, 1, 0, 1.0f)
                if (streamId != 0) {
                    lastButtonStreamId.set(streamId)
                    return
                }
            } catch (_: Exception) {
            }
        }

        // Respaldo inmediato si SoundPool aún carga muestras: cancela el audio previo y descarta cola vieja.
        stopActiveFallbackButtonTrack()
        try {
            backgroundTaskExecutor.execute {
                if (buttonSoundGen.get() != gen) return@execute
                val sampleRate = 22050
                val pcm = synthesizeButtonSoundPcm(soundId, volume, sampleRate) ?: return@execute
                if (buttonSoundGen.get() != gen) return@execute
                val totalMs = ((pcm.size * 1000L) / sampleRate) + 25L
                playFallbackButtonPcm(pcm, sampleRate, totalMs, gen)
            }
        } catch (_: Exception) {
        }
    }

    private fun playFallbackButtonPcm(pcm: ShortArray, sampleRate: Int, totalMs: Long, gen: Int) {
        var track: AudioTrack? = null
        try {
            track = AudioTrack.Builder()
                .setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                        .build()
                )
                .setAudioFormat(
                    AudioFormat.Builder()
                        .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                        .setSampleRate(sampleRate)
                        .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                        .build()
                )
                .setTransferMode(AudioTrack.MODE_STATIC)
                .setBufferSizeInBytes(pcm.size * 2)
                .build()

            if (buttonSoundGen.get() != gen) return
            activeFallbackButtonTrack = track
            track.write(pcm, 0, pcm.size)
            track.play()
            val deadline = SystemClock.elapsedRealtime() + totalMs
            while (buttonSoundGen.get() == gen) {
                val remaining = deadline - SystemClock.elapsedRealtime()
                if (remaining <= 0L) break
                Thread.sleep(min(10L, remaining))
            }
        } catch (_: Exception) {
        } finally {
            if (activeFallbackButtonTrack === track) {
                activeFallbackButtonTrack = null
            }
            try {
                track?.stop()
            } catch (_: Exception) {
            }
            try {
                track?.release()
            } catch (_: Exception) {
            }
        }
    }

    private fun playPcmSonification(pcm: ShortArray, sampleRate: Int, totalMs: Long) {
        var track: AudioTrack? = null
        try {
            // Usar USAGE_MEDIA + CONTENT_TYPE_MUSIC mezcla el clic táctil directamente
            // sobre el bus multimedia de AudioFlinger sin solicitar AudioFocus ni disparar
            // el ducking/silenciamiento del MCU o de Android Auto (Open Headunit).
            track = AudioTrack.Builder()
                .setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_MEDIA)
                        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                        .build()
                )
                .setAudioFormat(
                    AudioFormat.Builder()
                        .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                        .setSampleRate(sampleRate)
                        .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                        .build()
                )
                .setTransferMode(AudioTrack.MODE_STATIC)
                .setBufferSizeInBytes(pcm.size * 2)
                .build()

            track.write(pcm, 0, pcm.size)
            track.play()
            Thread.sleep(totalMs)
        } catch (_: Exception) {
        } finally {
            try {
                track?.stop()
            } catch (_: Exception) {
            }
            try {
                track?.release()
            } catch (_: Exception) {
            }
        }
    }

    private fun applyTtsLocale(tts: TextToSpeech, lang: String) {
        val targetLocale = if (lang.equals("en", ignoreCase = true)) {
            Locale.US
        } else {
            Locale.Builder().setLanguage("es").setRegion("MX").build()
        }
        val res = tts.setLanguage(targetLocale)
        if (res == TextToSpeech.LANG_MISSING_DATA || res == TextToSpeech.LANG_NOT_SUPPORTED) {
            tts.language = if (lang.equals("en", ignoreCase = true)) {
                Locale.ENGLISH
            } else {
                Locale.getDefault()
            }
        }
    }

    private fun speakCabinMessage(message: String, urgent: Boolean, lang: String) {
        runOnUiThread {
            if (cabinTts == null) {
                pendingTtsMessage = message
                pendingTtsLang = lang
                cabinTts = TextToSpeech(this) { status ->
                    if (status == TextToSpeech.SUCCESS) {
                        val tts = cabinTts ?: return@TextToSpeech
                        applyTtsLocale(tts, pendingTtsLang)
                        tts.setAudioAttributes(
                            AudioAttributes.Builder()
                                .setUsage(AudioAttributes.USAGE_ASSISTANCE_NAVIGATION_GUIDANCE)
                                .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                                .build()
                        )
                        cabinTtsReady = true
                        val queued = pendingTtsMessage
                        pendingTtsMessage = null
                        if (!queued.isNullOrBlank()) {
                            tts.speak(
                                queued,
                                TextToSpeech.QUEUE_FLUSH,
                                null,
                                "rs_alert_${System.currentTimeMillis()}"
                            )
                        }
                    }
                }
            } else if (cabinTtsReady) {
                val tts = cabinTts
                if (tts != null) {
                    applyTtsLocale(tts, lang)
                    val queueMode = if (urgent) TextToSpeech.QUEUE_FLUSH else TextToSpeech.QUEUE_ADD
                    tts.speak(
                        message,
                        queueMode,
                        null,
                        "rs_alert_${System.currentTimeMillis()}"
                    )
                }
            } else {
                pendingTtsMessage = message
                pendingTtsLang = lang
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun queryInstalledLaunchableApps(): List<Map<String, Any?>> {
        return try {
            val mainIntent = Intent(Intent.ACTION_MAIN, null).apply {
                addCategory(Intent.CATEGORY_LAUNCHER)
            }
            val resolved = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                packageManager.queryIntentActivities(
                    mainIntent,
                    PackageManager.ResolveInfoFlags.of(0)
                )
            } else {
                packageManager.queryIntentActivities(mainIntent, 0)
            }

            val seen = HashSet<String>()
            val apps = ArrayList<Map<String, Any?>>()
            for (info in resolved) {
                val pkg = info.activityInfo?.packageName ?: continue
                val activityName = info.activityInfo?.name ?: ""
                val uniqueKey = if (activityName.isNotEmpty()) "$pkg/$activityName" else pkg
                if (pkg == packageName || !seen.add(uniqueKey)) continue
                val label = info.loadLabel(packageManager)?.toString()?.trim()
                    ?.takeIf { it.isNotEmpty() } ?: pkg
                val iconBytes = try {
                    val drawable = info.loadIcon(packageManager)
                    val bmp = Bitmap.createBitmap(64, 64, Bitmap.Config.ARGB_8888)
                    val canvas = Canvas(bmp)
                    drawable.setBounds(0, 0, canvas.width, canvas.height)
                    drawable.draw(canvas)
                    val baos = ByteArrayOutputStream()
                    bmp.compress(Bitmap.CompressFormat.PNG, 90, baos)
                    bmp.recycle()
                    baos.toByteArray()
                } catch (_: Exception) {
                    null
                }
                apps.add(
                    mapOf(
                        "packageName" to pkg,
                        "activityName" to activityName,
                        "label" to label,
                        "iconBytes" to iconBytes
                    )
                )
            }
            apps.sortBy { (it["label"] as? String)?.lowercase(Locale.getDefault()) ?: "" }
            apps
        } catch (_: Exception) {
            emptyList()
        }
    }

    @Suppress("DEPRECATION")
    private fun readInstalledVersionName(): String = readPackageVersionName(packageName)

    @Suppress("DEPRECATION")
    private fun readPackageVersionName(targetPackage: String): String {
        return try {
            val pkgInfo = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                packageManager.getPackageInfo(
                    targetPackage,
                    PackageManager.PackageInfoFlags.of(0)
                )
            } else {
                packageManager.getPackageInfo(targetPackage, 0)
            }
            pkgInfo.versionName ?: ""
        } catch (_: Exception) {
            ""
        }
    }

    private fun isOpenHeadunitSessionActive(): Boolean {
        val state = lastOhuSessionMap["state"] as? String ?: return false
        return state == "connected" || state == "projecting"
    }

    private fun launchOpenHeadunitClean(splitScreen: Boolean): Boolean {
        if (splitScreen) {
            return launchAppOrFallback(OHU_PACKAGE, null, null, true)
        }
        return try {
            val launchIntent = packageManager.getLaunchIntentForPackage(OHU_PACKAGE)
                ?: return false
            // Usar solo NEW_TASK | REORDER_TO_FRONT para retomar la tarea existente
            // sin reiniciar la Activity ni cortar la proyección activa de Open Headunit.
            launchIntent.flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_REORDER_TO_FRONT
            startActivity(launchIntent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun dispatchOpenHeadunitKeyCode(keyCode: Int): Boolean {
        if (!isPackageInstalled(OHU_PACKAGE)) return false
        return try {
            val now = SystemClock.uptimeMillis()
            val events = listOf(
                KeyEvent(now, now, KeyEvent.ACTION_DOWN, keyCode, 0),
                KeyEvent(now, now, KeyEvent.ACTION_UP, keyCode, 0),
            )
            for (ev in events) {
                val intent = Intent(OHU_ACTION_MEDIA_KEYPRESS).apply {
                    setPackage(OHU_PACKAGE)
                    putExtra("event", ev)
                }
                sendBroadcast(intent)
            }
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun dispatchOpenHeadunitMediaKey(command: String): Boolean {
        val keyCode = when (command) {
            "next" -> KeyEvent.KEYCODE_MEDIA_NEXT
            "previous" -> KeyEvent.KEYCODE_MEDIA_PREVIOUS
            "play" -> KeyEvent.KEYCODE_MEDIA_PLAY
            "pause" -> KeyEvent.KEYCODE_MEDIA_PAUSE
            "stop" -> KeyEvent.KEYCODE_MEDIA_STOP
            else -> KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE
        }
        return dispatchOpenHeadunitKeyCode(keyCode)
    }

    private fun dispatchOpenHeadunitAaKey(key: String): Boolean {
        return when (key) {
            "voice_assist" -> dispatchOpenHeadunitKeyCode(KeyEvent.KEYCODE_SEARCH)
            "call_answer" -> {
                val sentKey = dispatchOpenHeadunitKeyCode(KeyEvent.KEYCODE_CALL)
                var sentPending = false
                if (!isOpenHeadunitSessionActive()) {
                    try {
                        RsMediaNotificationListenerService.lastAnswerIntent?.send()
                        sentPending = RsMediaNotificationListenerService.lastAnswerIntent != null
                    } catch (_: Exception) {
                    }
                }
                sentKey || sentPending
            }
            "call_end" -> {
                val sentKey = dispatchOpenHeadunitKeyCode(KeyEvent.KEYCODE_ENDCALL)
                var sentPending = false
                if (!isOpenHeadunitSessionActive()) {
                    try {
                        RsMediaNotificationListenerService.lastDeclineIntent?.send()
                        sentPending = RsMediaNotificationListenerService.lastDeclineIntent != null
                    } catch (_: Exception) {
                    }
                }
                sentKey || sentPending
            }
            "navigation" -> dispatchOpenHeadunitKeyCode(65538)
            "phone" -> dispatchOpenHeadunitKeyCode(65540)
            else -> false
        }
    }

    private fun openExternalNavigationDestination(
        lat: Double,
        lng: Double,
        label: String?,
    ): Boolean {
        if (!lat.isFinite() || !lng.isFinite() || lat !in -90.0..90.0 || lng !in -180.0..180.0) {
            return false
        }
        try {
            val navUri = Uri.parse("google.navigation:q=$lat,$lng")
            val navIntent = Intent(Intent.ACTION_VIEW, navUri).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK
            }
            startActivity(navIntent)
            return true
        } catch (_: Exception) {
        }
        return try {
            val safeLabel = (label ?: "").trim()
            val geoString = if (safeLabel.isNotEmpty()) {
                "geo:$lat,$lng?q=$lat,$lng(${Uri.encode(safeLabel)})"
            } else {
                "geo:$lat,$lng?q=$lat,$lng"
            }
            val geoIntent = Intent(Intent.ACTION_VIEW, Uri.parse(geoString)).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK
            }
            startActivity(geoIntent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun sendOpenHeadunitCommand(
        action: String,
        extras: Map<String, Any?>?,
        result: MethodChannel.Result,
    ) {
        if (action !in ALLOWED_OHU_ACTIONS) {
            result.success(
                mapOf<String, Any?>(
                    "sent" to false,
                    "ok" to false,
                    "error" to "Action not allowed: $action",
                ),
            )
            return
        }
        if (!isPackageInstalled(OHU_PACKAGE)) {
            result.success(
                mapOf<String, Any?>(
                    "sent" to false,
                    "ok" to false,
                    "error" to "Open Headunit not installed",
                ),
            )
            return
        }

        val intent = Intent(action).apply {
            component = ComponentName(OHU_PACKAGE, OHU_AUTOMATION_RECEIVER)
            extras?.forEach { (key, value) ->
                when (value) {
                    is String -> putExtra(key, value)
                    is Boolean -> putExtra(key, value)
                    is Int -> putExtra(key, value)
                    is Long -> putExtra(key, value)
                    is Double -> putExtra(key, value.toLong())
                }
            }
        }

        val completed = AtomicBoolean(false)
        val timeoutTask = connectWatchdog.schedule(
            {
                if (completed.compareAndSet(false, true)) {
                    runOnUiThread {
                        result.success(
                            mapOf<String, Any?>(
                                "sent" to true,
                                "ok" to true,
                                "resultCode" to -1,
                                "replyJson" to null,
                                "timedOut" to true,
                            ),
                        )
                    }
                }
            },
            1500L,
            TimeUnit.MILLISECONDS,
        )

        try {
            sendOrderedBroadcast(
                intent,
                null,
                object : BroadcastReceiver() {
                    override fun onReceive(context: Context?, resultIntent: Intent?) {
                        timeoutTask.cancel(false)
                        if (completed.compareAndSet(false, true)) {
                            val code = resultCode
                            val data = resultData
                            runOnUiThread {
                                result.success(
                                    mapOf<String, Any?>(
                                        "sent" to true,
                                        "ok" to (code == 0 || data == null),
                                        "resultCode" to code,
                                        "replyJson" to data,
                                    ),
                                )
                            }
                        }
                    }
                },
                null,
                0,
                null,
                null,
            )
        } catch (e: Exception) {
            timeoutTask.cancel(false)
            if (completed.compareAndSet(false, true)) {
                result.success(
                    mapOf<String, Any?>(
                        "sent" to false,
                        "ok" to false,
                        "error" to (e.message ?: e.javaClass.simpleName),
                    ),
                )
            }
        }
    }

    private fun openValidatedExternalHttpsUrl(rawUrl: String): Boolean {
        return try {
            val uri = Uri.parse(rawUrl.trim())
            if (!uri.scheme.equals("https", ignoreCase = true) ||
                uri.host.isNullOrBlank() ||
                !uri.userInfo.isNullOrEmpty()
            ) {
                return false
            }
            val intent = Intent(Intent.ACTION_VIEW, uri).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK
            }
            startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun launchAppOrFallback(
        packageName: String,
        activityName: String? = null,
        fallbackUrl: String? = null,
        splitScreen: Boolean = false
    ): Boolean {
        if (!activityName.isNullOrBlank()) {
            try {
                val compIntent = Intent(Intent.ACTION_MAIN).apply {
                    addCategory(Intent.CATEGORY_LAUNCHER)
                    component = ComponentName(packageName, activityName)
                    if (splitScreen) {
                        addFlags(
                            Intent.FLAG_ACTIVITY_LAUNCH_ADJACENT or
                                Intent.FLAG_ACTIVITY_NEW_TASK or
                                Intent.FLAG_ACTIVITY_MULTIPLE_TASK or
                                Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED
                        )
                    } else {
                        addFlags(
                            Intent.FLAG_ACTIVITY_NEW_TASK or
                                Intent.FLAG_ACTIVITY_RESET_TASK_IF_NEEDED
                        )
                    }
                }
                startActivity(compIntent)
                return true
            } catch (_: Exception) {
            }
        }
        return try {
            val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
            if (launchIntent != null) {
                if (splitScreen) {
                    launchIntent.addFlags(
                        Intent.FLAG_ACTIVITY_LAUNCH_ADJACENT or
                            Intent.FLAG_ACTIVITY_NEW_TASK or
                            Intent.FLAG_ACTIVITY_MULTIPLE_TASK
                    )
                } else {
                    launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                startActivity(launchIntent)
                true
            } else if (!fallbackUrl.isNullOrEmpty()) {
                val uriIntent = Intent(Intent.ACTION_VIEW, Uri.parse(fallbackUrl)).apply {
                    if (splitScreen) {
                        addFlags(
                            Intent.FLAG_ACTIVITY_LAUNCH_ADJACENT or
                                Intent.FLAG_ACTIVITY_NEW_TASK
                        )
                    } else {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                }
                startActivity(uriIntent)
                true
            } else {
                false
            }
        } catch (_: Exception) {
            false
        }
    }

    @SuppressLint("MissingPermission")
    private fun getBondedElmDevices(): List<Map<String, String>> {
        return try {
            val btManager = getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
            val adapter: BluetoothAdapter? = btManager?.adapter
            val bonded: Set<BluetoothDevice> = adapter?.bondedDevices ?: emptySet()
            bonded.map { device ->
                mapOf(
                    "name" to (device.name ?: "OBD-II Bluetooth"),
                    "address" to device.address
                )
            }
        } catch (_: Exception) {
            emptyList()
        }
    }

    @SuppressLint("MissingPermission")
    private fun connectRfcommSocket(macAddress: String, gen: Int) {
        if (connectGeneration.get() != gen) {
            throw IllegalStateException("Conexión cancelada")
        }
        val closedPrevious = abortActiveSockets(gen - 1)
        if (closedPrevious) {
            try {
                Thread.sleep(200L)
            } catch (_: InterruptedException) {
            }
            if (connectGeneration.get() != gen) {
                throw IllegalStateException("Conexión cancelada")
            }
        }

        val btManager = getSystemService(Context.BLUETOOTH_SERVICE) as BluetoothManager
        val adapter = btManager.adapter ?: throw IllegalStateException("Bluetooth apagado")
        val device = adapter.getRemoteDevice(macAddress)
        try {
            adapter.cancelDiscovery()
        } catch (_: Exception) {
        }

        val strategies: List<Pair<String, () -> BluetoothSocket>> = listOf(
            "insecure_spp" to { device.createInsecureRfcommSocketToServiceRecord(SPP_UUID) },
            "insecure_ch1" to {
                val createMethod = device.javaClass.getMethod(
                    "createInsecureRfcommSocket",
                    Int::class.javaPrimitiveType,
                )
                createMethod.invoke(device, 1) as BluetoothSocket
            },
            "secure_spp" to { device.createRfcommSocketToServiceRecord(SPP_UUID) },
            "secure_ch1" to {
                val createMethod = device.javaClass.getMethod(
                    "createRfcommSocket",
                    Int::class.javaPrimitiveType,
                )
                createMethod.invoke(device, 1) as BluetoothSocket
            },
        )

        var connectedSocket: BluetoothSocket? = null
        val strategyErrors = mutableListOf<String>()
        for ((index, pair) in strategies.withIndex()) {
            val (name, strategy) = pair
            if (connectGeneration.get() != gen) {
                throw IllegalStateException("Conexión cancelada")
            }
            try {
                connectedSocket = tryOpenSocket(gen, strategy)
                break
            } catch (e: Exception) {
                if (connectGeneration.get() != gen) {
                    throw IllegalStateException("Conexión cancelada")
                }
                val errMsg = e.cause?.message ?: e.message ?: e.javaClass.simpleName
                strategyErrors.add("$name: $errMsg")
                if (index < strategies.lastIndex) {
                    try {
                        Thread.sleep(250L)
                    } catch (_: InterruptedException) {
                    }
                }
            }
        }

        val socket = connectedSocket
            ?: throw IllegalStateException(
                if (strategyErrors.isNotEmpty()) {
                    strategyErrors.joinToString(" | ")
                } else {
                    "No se pudo abrir socket RFCOMM"
                },
            )

        synchronized(socketStateLock) {
            if (connectGeneration.get() != gen) {
                try {
                    socket.close()
                } catch (_: Exception) {
                }
                throw IllegalStateException("Conexión cancelada")
            }
            bluetoothSocket = socket
            activeSocketGeneration = gen
            inputStream = socket.inputStream
            outputStream = socket.outputStream
        }
    }

    @SuppressLint("MissingPermission")
    private fun tryOpenSocket(gen: Int, create: () -> BluetoothSocket): BluetoothSocket {
        if (connectGeneration.get() != gen) {
            throw IllegalStateException("Conexión cancelada")
        }
        val sock = create()
        synchronized(socketStateLock) {
            if (connectGeneration.get() != gen) {
                try {
                    sock.close()
                } catch (_: Exception) {
                }
                throw IllegalStateException("Conexión cancelada")
            }
            pendingConnectSocket = sock
            pendingConnectGeneration = gen
        }

        val timedOut = AtomicBoolean(false)
        val watchdogFuture = connectWatchdog.schedule(
            {
                val shouldClose = synchronized(socketStateLock) {
                    if (pendingConnectSocket === sock) {
                        timedOut.set(true)
                        true
                    } else {
                        false
                    }
                }
                if (shouldClose) {
                    try {
                        sock.close()
                    } catch (_: Exception) {
                    }
                }
            },
            7500L,
            TimeUnit.MILLISECONDS,
        )

        try {
            sock.connect()
            if (connectGeneration.get() != gen || timedOut.get()) {
                try {
                    sock.close()
                } catch (_: Exception) {
                }
                throw IllegalStateException(
                    if (timedOut.get()) "timeout 7.5s" else "Conexión cancelada",
                )
            }
            return sock
        } catch (e: Exception) {
            try {
                sock.close()
            } catch (_: Exception) {
            }
            if (timedOut.get()) {
                throw IllegalStateException("timeout 7.5s", e)
            }
            throw e
        } finally {
            watchdogFuture.cancel(false)
            synchronized(socketStateLock) {
                if (pendingConnectSocket === sock) {
                    pendingConnectSocket = null
                    pendingConnectGeneration = 0
                }
            }
        }
    }

    private fun sendRawElmCommand(cmd: String, timeoutMs: Int): String {
        synchronized(ioLock) {
            val sock: BluetoothSocket?
            val out: OutputStream?
            val inp: InputStream?
            val sockGen: Int
            synchronized(socketStateLock) {
                sock = bluetoothSocket
                out = outputStream
                inp = inputStream
                sockGen = activeSocketGeneration
            }
            if (sock == null || !sock.isConnected || out == null || inp == null) {
                abortActiveSockets(sockGen)
                throw IllegalStateException("OBD2 desconectado")
            }

            try {
                while (inp.available() > 0) {
                    if (inp.read() < 0) {
                        abortActiveSockets(sockGen)
                        throw IllegalStateException("Conexión Bluetooth cerrada (EOF)")
                    }
                }

                val payload = "${cmd.trim()}\r".toByteArray(Charsets.US_ASCII)
                out.write(payload)
                out.flush()

                val sb = StringBuilder()
                val buffer = ByteArray(128)
                val startTime = System.currentTimeMillis()
                var promptReceived = false
                while (System.currentTimeMillis() - startTime < timeoutMs && !promptReceived) {
                    if (!sock.isConnected) {
                        abortActiveSockets(sockGen)
                        throw IllegalStateException("Conexión Bluetooth perdida")
                    }
                    val avail = inp.available()
                    if (avail > 0) {
                        val toRead = if (avail > buffer.size) buffer.size else avail
                        val bytesRead = inp.read(buffer, 0, toRead)
                        if (bytesRead < 0) {
                            abortActiveSockets(sockGen)
                            throw IllegalStateException("Conexión Bluetooth cerrada por el adaptador")
                        }
                        if (bytesRead == 0) break
                        for (i in 0 until bytesRead) {
                            val ch = buffer[i].toInt().toChar()
                            if (ch == '>') {
                                promptReceived = true
                                break
                            }
                            sb.append(ch)
                        }
                    } else {
                        Thread.sleep(1)
                    }
                }

                val cleaned = sb.toString()
                    .replace("\r", " ")
                    .replace("\n", " ")
                    .replace(Regex("\\s+"), " ")
                    .trim()

                if (!promptReceived && cleaned.isEmpty()) {
                    return "TIMEOUT"
                }
                return cleaned
            } catch (e: Exception) {
                abortActiveSockets(sockGen)
                throw e
            }
        }
    }

    private fun abortActiveSockets(maxGeneration: Int = Int.MAX_VALUE): Boolean {
        var pending: BluetoothSocket? = null
        var inp: InputStream? = null
        var out: OutputStream? = null
        var sock: BluetoothSocket? = null

        synchronized(socketStateLock) {
            if (pendingConnectSocket != null && pendingConnectGeneration <= maxGeneration) {
                pending = pendingConnectSocket
                pendingConnectSocket = null
                pendingConnectGeneration = 0
            }
            if ((bluetoothSocket != null || inputStream != null || outputStream != null) &&
                activeSocketGeneration <= maxGeneration
            ) {
                inp = inputStream
                inputStream = null
                out = outputStream
                outputStream = null
                sock = bluetoothSocket
                bluetoothSocket = null
                activeSocketGeneration = 0
            }
        }

        val hadAny = pending != null || inp != null || out != null || sock != null
        try {
            pending?.close()
        } catch (_: Exception) {
        }
        try {
            inp?.close()
        } catch (_: Exception) {
        }
        try {
            out?.close()
        } catch (_: Exception) {
        }
        try {
            sock?.close()
        } catch (_: Exception) {
        }
        return hadAny
    }

    private fun hasRecordAudioPermission(): Boolean {
        return ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.RECORD_AUDIO,
        ) == PackageManager.PERMISSION_GRANTED
    }

    private fun isAudioVisualizerSupported(): Boolean {
        return try {
            val range = Visualizer.getCaptureSizeRange()
            range.size >= 2 && range[1] >= 128 && Visualizer.getMaxCaptureRate() > 0
        } catch (_: Throwable) {
            false
        }
    }

    private fun resumeAudioVisualizerIfNeeded() {
        if (audioSpectrumRequested && audioSpectrumSink != null && hasRecordAudioPermission()) {
            startAudioVisualizerInternal()
        }
    }

    private fun startAudioVisualizerInternal() {
        synchronized(audioVisualizerLock) {
            releaseAudioVisualizerLocked()
            if (!hasRecordAudioPermission() || audioSpectrumSink == null) return
            try {
                val vis = Visualizer(0)
                val range = Visualizer.getCaptureSizeRange()
                val desired = 1024.coerceIn(range[0], range[1])
                var pow2 = range[0].coerceAtLeast(128)
                while (pow2 * 2 <= desired && pow2 * 2 <= range[1]) {
                    pow2 *= 2
                }
                vis.captureSize = pow2
                try {
                    vis.scalingMode = Visualizer.SCALING_MODE_AS_PLAYED
                } catch (_: Throwable) {
                }
                agcRefDb = 32.0
                val maxRate = Visualizer.getMaxCaptureRate().coerceAtLeast(1000)
                vis.setDataCaptureListener(
                    object : Visualizer.OnDataCaptureListener {
                        override fun onWaveFormDataCapture(
                            visualizer: Visualizer?,
                            waveform: ByteArray?,
                            samplingRate: Int,
                        ) {
                        }

                        override fun onFftDataCapture(
                            visualizer: Visualizer?,
                            fft: ByteArray?,
                            samplingRate: Int,
                        ) {
                            if (fft == null || fft.size < 4 || audioSpectrumSink == null) return
                            val payload = computeFftBandsPayload(fft, samplingRate)
                            runOnUiThread {
                                try {
                                    audioSpectrumSink?.success(payload)
                                } catch (_: Throwable) {
                                }
                            }
                        }
                    },
                    maxRate,
                    false,
                    true,
                )
                vis.enabled = true
                audioVisualizer = vis
            } catch (_: Throwable) {
                releaseAudioVisualizerLocked()
            }
        }
    }

    private fun releaseAudioVisualizer() {
        synchronized(audioVisualizerLock) {
            releaseAudioVisualizerLocked()
        }
    }

    private fun releaseAudioVisualizerLocked() {
        val vis = audioVisualizer
        audioVisualizer = null
        if (vis != null) {
            try {
                vis.enabled = false
            } catch (_: Throwable) {
            }
            try {
                vis.release()
            } catch (_: Throwable) {
            }
        }
    }

    private fun computeFftBandsPayload(fft: ByteArray, samplingRateMilliHz: Int): DoubleArray {
        val out = DoubleArray(SPECTRUM_BAND_COUNT + 1)
        val nBins = (fft.size / 2) - 1
        if (nBins < 2) return out

        val sampleRateHz = if (samplingRateMilliHz > 0) samplingRateMilliHz / 1000.0 else 44100.0
        val binHz = sampleRateHz / fft.size.toDouble()
        val minFreq = 55.0
        val maxFreq = min(14000.0, sampleRateHz * 0.45)
        val ratio = (maxFreq / minFreq).coerceAtLeast(1.1)

        fun magAt(k: Int): Double {
            val idx = k.coerceIn(1, nBins)
            val re = fft[2 * idx].toDouble()
            val im = fft[2 * idx + 1].toDouble()
            return hypot(re, im)
        }

        var maxRawMag = 0.0
        var framePeakDb = -40.0
        val bandDb = DoubleArray(SPECTRUM_BAND_COUNT)
        for (i in 0 until SPECTRUM_BAND_COUNT) {
            val fLow = minFreq * Math.pow(ratio, i.toDouble() / SPECTRUM_BAND_COUNT)
            val fHigh = minFreq * Math.pow(ratio, (i + 1).toDouble() / SPECTRUM_BAND_COUNT)
            val lowBinF = fLow / binHz
            val highBinF = fHigh / binHz

            val bandMag: Double
            if (highBinF - lowBinF < 1.0) {
                val centerBinF = (sqrt(fLow * fHigh) / binHz).coerceIn(1.0, nBins.toDouble())
                val lo = centerBinF.toInt().coerceIn(1, nBins)
                val hi = (lo + 1).coerceIn(1, nBins)
                val frac = (centerBinF - lo).coerceIn(0.0, 1.0)
                bandMag = magAt(lo) * (1.0 - frac) + magAt(hi) * frac
            } else {
                val startBin = lowBinF.toInt().coerceIn(1, nBins)
                val endBin = highBinF.toInt().coerceIn(startBin, nBins)
                var sumSq = 0.0
                var maxBin = 0.0
                var count = 0
                for (k in startBin..endBin) {
                    val mag = magAt(k)
                    sumSq += mag * mag
                    if (mag > maxBin) maxBin = mag
                    count++
                }
                val rms = if (count > 0) sqrt(sumSq / count) else 0.0
                bandMag = 0.7 * rms + 0.3 * maxBin
            }

            if (bandMag > maxRawMag) maxRawMag = bandMag
            val weight = 0.65 + 0.70 * (i.toDouble() / (SPECTRUM_BAND_COUNT - 1))
            val db = 20.0 * log10((bandMag * weight).coerceAtLeast(0.01))
            bandDb[i] = db
            if (db > framePeakDb) framePeakDb = db
        }

        val nowMs = SystemClock.elapsedRealtime()
        if (maxRawMag > 0.8) {
            lastNonZeroFftAtMs = nowMs
        }

        val currentRef = agcRefDb
        val nextRef = if (framePeakDb > currentRef) {
            min(46.0, currentRef * 0.70 + framePeakDb * 0.30)
        } else if (maxRawMag > 0.8) {
            max(16.0, currentRef - 0.08)
        } else {
            currentRef
        }
        agcRefDb = nextRef

        val topDb = (nextRef + 2.5).coerceAtLeast(18.0)
        val floorDb = max(2.0, topDb - 34.0)
        val spanDb = (topDb - floorDb).coerceAtLeast(14.0)

        for (i in 0 until SPECTRUM_BAND_COUNT) {
            val linear = ((bandDb[i] - floorDb) / spanDb).coerceIn(0.0, 1.0)
            out[i] = Math.pow(linear, 1.45).coerceIn(0.0, 1.0)
        }
        out[SPECTRUM_BAND_COUNT] = if (nowMs - lastNonZeroFftAtMs <= 1400L) 1.0 else 0.0
        return out
    }
}
