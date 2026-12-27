package com.faresaltaifi.muath_alsuraihi

import android.app.Activity
import android.content.Context
import android.hardware.GeomagneticField
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.SystemClock
import android.view.Surface
import io.flutter.plugin.common.EventChannel
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.sqrt

/**
 * Sends the direction of true north. The sensor measures magnetic north, so the
 * difference at the reader's position is added, as Core Location does on iOS.
 */
class QiblaHeadingHandler(private val activity: Activity) : EventChannel.StreamHandler, SensorEventListener {
    private val manager = activity.getSystemService(Context.SENSOR_SERVICE) as SensorManager
    private var sink: EventChannel.EventSink? = null
    private var declination = 0f
    /** The normal strength of the field here, in microtesla, and the one measured. */
    private var expectedField = 0f
    private var measuredField = 0f
    /**
     * How many degrees the phone has turned to the right, felt by the phone itself.
     * Metal bends the compass, but not this. Null where the phone cannot feel it.
     */
    private var turn: Double? = null
    private var turnSent = 0.0
    private var feltAt = 0L
    private var up: FloatArray? = null
    private var magnetic = SensorManager.SENSOR_STATUS_UNRELIABLE
    private var lastHeading: Double? = null
    private var lastAccuracy = -2.0

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        manager.unregisterListener(this)
        val rotation = manager.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)
        val field = manager.getDefaultSensor(Sensor.TYPE_MAGNETIC_FIELD)
        val position = arguments as? Map<*, *>
        val latitude = (position?.get("latitude") as? Number)?.toFloat()
        val longitude = (position?.get("longitude") as? Number)?.toFloat()
        if (rotation == null || field == null || latitude == null || longitude == null) {
            events.error("heading_unavailable", "البوصلة غير متوفرة على هذا الجهاز", null)
            return
        }
        val earth = GeomagneticField(latitude, longitude, 0f, System.currentTimeMillis())
        declination = earth.declination
        expectedField = earth.fieldStrength / 1000
        measuredField = 0f
        turn = null
        feltAt = 0L
        up = null
        magnetic = SensorManager.SENSOR_STATUS_UNRELIABLE
        lastHeading = null
        lastAccuracy = -2.0
        sink = events
        manager.registerListener(this, rotation, SensorManager.SENSOR_DELAY_UI)
        // It tells when the compass needs calibration or metal is near.
        manager.registerListener(this, field, SensorManager.SENSOR_DELAY_UI)
        val gyroscope = manager.getDefaultSensor(Sensor.TYPE_GYROSCOPE)
        val gravity = manager.getDefaultSensor(Sensor.TYPE_GRAVITY)
        if (gyroscope != null && gravity != null) {
            manager.registerListener(this, gravity, SensorManager.SENSOR_DELAY_UI)
            manager.registerListener(this, gyroscope, SensorManager.SENSOR_DELAY_GAME)
        }
    }

    /** Adds up the turning about the vertical, however the phone is tilted. */
    private fun feel(event: SensorEvent) {
        val up = up ?: return
        val passed = if (feltAt == 0L) 0.0 else (event.timestamp - feltAt) / 1e9
        feltAt = event.timestamp
        val (x, y, z) = event.values
        // Seen from above, a positive rate turns to the left.
        val left = x * up[0] + y * up[1] + z * up[2]
        val first = turn == null
        val now = (turn ?: 0.0) - if (passed < .5) Math.toDegrees(left * passed) else 0.0
        turn = now
        if (!first && abs(now - turnSent) < .05) return
        turnSent = now
        sink?.success(mapOf("turn" to now))
    }

    override fun onCancel(arguments: Any?) {
        manager.unregisterListener(this)
        sink = null
    }

    override fun onAccuracyChanged(sensor: Sensor, accuracy: Int) {
        if (sensor.type == Sensor.TYPE_MAGNETIC_FIELD) magnetic = accuracy
    }

    override fun onSensorChanged(event: SensorEvent) {
        if (event.sensor.type == Sensor.TYPE_GYROSCOPE) return feel(event)
        if (event.sensor.type == Sensor.TYPE_GRAVITY) {
            val (x, y, z) = event.values
            val strength = sqrt(x * x + y * y + z * z)
            if (strength > 0) up = floatArrayOf(x / strength, y / strength, z / strength)
            return
        }
        if (event.sensor.type == Sensor.TYPE_MAGNETIC_FIELD) {
            magnetic = event.accuracy
            val (x, y, z) = event.values
            val strength = sqrt(x * x + y * y + z * z)
            measuredField = if (measuredField == 0f) strength else measuredField * .9f + strength * .1f
            return
        }
        // The largest error in degrees. Below medium it is not shown as reliable.
        val status = when (magnetic) {
            SensorManager.SENSOR_STATUS_ACCURACY_HIGH -> 10.0
            SensorManager.SENSOR_STATUS_ACCURACY_MEDIUM -> 20.0
            SensorManager.SENSOR_STATUS_ACCURACY_LOW -> 45.0
            else -> -1.0
        }
        val measured = event.values.getOrNull(4)?.takeIf { it > 0 }?.let { Math.toDegrees(it.toDouble()) }
        // Metal or a magnetic case bends the needle while the sensor still reports a good state.
        val disturbed = measuredField > 0 && expectedField > 0 && abs(measuredField / expectedField - 1) > .35f
        val accuracy = if (status < 0) status else maxOf(status, measured ?: 0.0, if (disturbed) 45.0 else 0.0)
        if (accuracy < 0) {
            if (lastAccuracy != accuracy) sink?.success(mapOf("ready" to false, "accuracy" to accuracy))
            lastAccuracy = accuracy
            lastHeading = null
            return
        }

        val matrix = FloatArray(9)
        SensorManager.getRotationMatrixFromVector(matrix, event.values.copyOf(minOf(event.values.size, 4)))
        @Suppress("DEPRECATION")
        val (x, y) = when (activity.windowManager.defaultDisplay.rotation) {
            Surface.ROTATION_90 -> SensorManager.AXIS_Y to SensorManager.AXIS_MINUS_X
            Surface.ROTATION_180 -> SensorManager.AXIS_MINUS_X to SensorManager.AXIS_MINUS_Y
            Surface.ROTATION_270 -> SensorManager.AXIS_MINUS_Y to SensorManager.AXIS_X
            else -> SensorManager.AXIS_X to SensorManager.AXIS_Y
        }
        val screen = FloatArray(9)
        SensorManager.remapCoordinateSystem(matrix, x, y, screen)
        // Held upright, the top of the phone points at the sky, so the direction the
        // back of the phone faces is used. The one passes into the other: with the
        // phone a little on its side they differ, and the dial would jump.
        val rising = ((screen[7] - .6f) / .3f).coerceIn(0f, 1f)
        val upright = rising * rising * (3 - 2 * rising)
        val east = (1 - upright) * screen[1] - upright * screen[2]
        val north = (1 - upright) * screen[4] - upright * screen[5]
        val heading = ((Math.toDegrees(atan2(east, north).toDouble()) + declination) % 360 + 360) % 360

        // The page steadies the reading itself, so it gets more than whole degrees.
        val previous = lastHeading
        val turned = turn
        // Beside its own turning every reading tells the page where north is.
        if (turned == null && previous != null && accuracy == lastAccuracy) {
            val change = abs(heading - previous)
            if (minOf(change, 360 - change) < .2) return
        }
        lastHeading = heading
        lastAccuracy = accuracy
        val told = mutableMapOf<String, Any>("ready" to true, "heading" to heading, "accuracy" to accuracy)
        if (turned != null) {
            told["turn"] = turned
            told["time"] = SystemClock.elapsedRealtimeNanos() / 1e9
            told["steep"] = false
        }
        sink?.success(told)
    }
}
