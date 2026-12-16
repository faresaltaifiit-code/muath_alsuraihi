package com.faresaltaifi.muath_alsuraihi

import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.SoundPool
import android.net.Uri
import android.os.Build
import android.os.StatFs
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import android.view.WindowManager
import com.ryanheise.audioservice.AudioServiceActivity
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

/** The Android side of the channels that AppDelegate.swift serves on iOS. */
class MainActivity : AudioServiceActivity() {
    private var bellPool: SoundPool? = null
    private var bellSound = 0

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
                "vibrate" -> {
                    vibrate((call.arguments as? Number)?.toLong() ?: 40L)
                    result.success(null)
                }
                "vibrateStrong" -> {
                    vibrateStrong()
                    result.success(null)
                }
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
        MethodChannel(messenger, "$PREFIX/prayer_notifications").setMethodCallHandler { call, result ->
            when (call.method) {
                "takePendingNotificationPayload" -> result.success(null)
                "openNotificationSettings" -> {
                    openNotificationSettings()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        EventChannel(messenger, "$PREFIX/qibla_heading").setStreamHandler(QiblaHeadingHandler(this))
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

    private fun vibrate(milliseconds: Long) {
        if (Build.VERSION.SDK_INT >= 26) {
            vibrator.vibrate(VibrationEffect.createOneShot(milliseconds, VibrationEffect.DEFAULT_AMPLITUDE))
        } else {
            @Suppress("DEPRECATION")
            vibrator.vibrate(milliseconds)
        }
    }

    private companion object {
        const val PREFIX = "com.faresaltaifi.muath_alsuraihi"
    }
}
