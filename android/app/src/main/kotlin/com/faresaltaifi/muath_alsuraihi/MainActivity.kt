package com.faresaltaifi.muath_alsuraihi

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.SoundPool
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.StatFs
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.ContactsContract.CommonDataKinds.Phone
import android.provider.Settings
import android.view.WindowManager
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.lang.ref.WeakReference

/** The Android side of the channels that AppDelegate.swift serves on iOS. */
class MainActivity : AudioServiceActivity() {
    private var bellPool: SoundPool? = null
    private var bellSound = 0
    private var tapChannel: MethodChannel? = null
    private var clipMaker: ClipMaker? = null
    private var contactAsked: MethodChannel.Result? = null

    /** The phone's own list: only the number that is touched is given to the app. */
    private fun pickContact(result: MethodChannel.Result) {
        contactAsked?.success(null)
        contactAsked = result
        try {
            @Suppress("DEPRECATION")
            startActivityForResult(Intent(Intent.ACTION_PICK, Phone.CONTENT_URI), PICK_CONTACT)
        } catch (error: ActivityNotFoundException) {
            contactAsked = null
            result.error("no_contacts", error.message, null)
        }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION")
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != PICK_CONTACT) return
        val asked = contactAsked ?: return
        contactAsked = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) return asked.success(null)
        try {
            val columns = arrayOf(Phone.DISPLAY_NAME, Phone.NUMBER)
            asked.success(contentResolver.query(uri, columns, null, null, null)?.use {
                if (it.moveToFirst()) mapOf("name" to (it.getString(0) ?: ""), "phone" to (it.getString(1) ?: ""))
                else null
            })
        } catch (error: SecurityException) {
            asked.error("no_contacts", error.message, null)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger

        MethodChannel(messenger, "$PREFIX/screen").setMethodCallHandler { call, result ->
            when (call.method) {
                "keepAwake" -> {
                    if (call.arguments == true) window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    else window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    result.success(null)
                }
                "vibrateStrong" -> {
                    vibrateStrong()
                    result.success(null)
                }
                "pickContact" -> pickContact(result)
                "bell" -> {
                    (call.arguments as? String)?.let(::ringBell)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(messenger, "$PREFIX/downloads").setMethodCallHandler { call, result ->
            if (call.method == "availableStorage") {
                try {
                    result.success(StatFs(filesDir.path).availableBytes)
                } catch (error: IllegalArgumentException) {
                    result.error("available_storage_failed", error.message, null)
                }
            } else {
                result.notImplemented()
            }
        }

        // Scheduling itself is done by the notifications plugin on Android.
        val taps = MethodChannel(messenger, "$PREFIX/prayer_notifications")
        tapChannel = taps
        taps.setMethodCallHandler { call, result ->
            when (call.method) {
                "takePendingNotificationPayload" -> {
                    listeningEngine = WeakReference(flutterEngine)
                    result.success(pendingTap)
                    pendingTap = null
                }
                "openNotificationSettings" -> {
                    openNotificationSettings()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(messenger, "$PREFIX/prayer_widget").setMethodCallHandler { call, result ->
            if (StarWidgets.save(applicationContext, call.method, call.arguments)) result.success(null)
            else result.notImplemented()
        }

        MethodChannel(messenger, "$PREFIX/clip").let { channel ->
            clipMaker = ClipMaker(channel).also(channel::setMethodCallHandler)
        }

        EventChannel(messenger, "$PREFIX/qibla_heading").setStreamHandler(QiblaHeadingHandler(this))
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Returning from the recent apps repeats the first intent, not the tap.
        val repeated = savedInstanceState != null ||
            intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (!repeated) openWidgetPage(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        openWidgetPage(intent)
    }

    /** Sent like a notification tap: at once if Dart already listens, else when it asks. */
    private fun openWidgetPage(intent: Intent) {
        val page = intent.getStringExtra(WIDGET_PAGE) ?: return
        intent.removeExtra(WIDGET_PAGE)
        val tap = mapOf("payload" to page, "eventId" to "widget|${System.currentTimeMillis()}")
        val engine = flutterEngine
        if (engine != null && listeningEngine?.get() === engine) {
            tapChannel?.invokeMethod("notificationTapped", tap)
        } else {
            pendingTap = tap
        }
    }

    private fun openNotificationSettings() {
        val intent = if (Build.VERSION.SDK_INT >= 26) {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
        } else {
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null))
        }
        startActivity(intent)
    }

    /** Takes no audio focus, so neither the microphone nor a recitation stops for it. */
    private fun ringBell(asset: String) {
        bellPool?.let {
            it.play(bellSound, 1f, 1f, 1, 0, 1f)
            return
        }
        val attributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_MEDIA)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        val pool = SoundPool.Builder().setMaxStreams(1).setAudioAttributes(attributes).build()
        pool.setOnLoadCompleteListener { loaded, id, status ->
            if (status == 0) loaded.play(id, 1f, 1f, 1, 0, 1f)
        }
        val key = FlutterInjector.instance().flutterLoader().getLookupKeyForAsset(asset)
        bellSound = assets.openFd(key).use { pool.load(it, 1) }
        bellPool = pool
    }

    override fun onDestroy() {
        bellPool?.release()
        bellPool = null
        clipMaker?.close()
        super.onDestroy()
    }

    private val vibrator: Vibrator
        get() = if (Build.VERSION.SDK_INT >= 31) {
            (getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager).defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
        }

    /** Two long pulses at full strength. */
    private fun vibrateStrong() {
        val timings = longArrayOf(0, 350, 200, 350)
        if (Build.VERSION.SDK_INT >= 26) {
            vibrator.vibrate(VibrationEffect.createWaveform(timings, intArrayOf(0, 255, 0, 255), -1))
        } else {
            @Suppress("DEPRECATION")
            vibrator.vibrate(timings, -1)
        }
    }

    companion object {
        const val WIDGET_PAGE = "widget_page"
        private const val PICK_CONTACT = 4217
        private const val PREFIX = "com.faresaltaifi.muath_alsuraihi"
        private var listeningEngine: WeakReference<FlutterEngine>? = null
        private var pendingTap: Map<String, String>? = null
    }
}
