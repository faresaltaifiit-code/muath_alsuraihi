package com.faresaltaifi.muath_alsuraihi

import android.app.Activity
import android.content.Context
import android.hardware.GeomagneticField
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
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
    private var upright = false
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
        upright = false
        magnetic = SensorManager.SENSOR_STATUS_UNRELIABLE
        lastHeading = null
        lastAccuracy = -2.0
        sink = events
        manager.registerListener(this, rotation, SensorManager.SENSOR_DELAY_UI)
        // It tells when the compass needs calibration or metal is near.
        manager.registerListener(this, field, SensorManager.SENSOR_DELAY_UI)
    }

    override fun onCancel(arguments: Any?) {
        manager.unregisterListener(this)
        sink = null
    }

    override fun onAccuracyChanged(sensor: Sensor, accuracy: Int) {
        if (sensor.type == Sensor.TYPE_MAGNETIC_FIELD) magnetic = accuracy
    }

    override fun onSensorChanged(event: SensorEvent) {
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
        // back of the phone faces is used.
        upright = screen[7] > if (upright) .75f else .85f
        val east = if (upright) -screen[2] else screen[1]
        val north = if (upright) -screen[5] else screen[4]
        val heading = ((Math.toDegrees(atan2(east, north).toDouble()) + declination) % 360 + 360) % 360

        // The page steadies the reading itself, so it gets more than whole degrees.
        val previous = lastHeading
        if (previous != null && accuracy == lastAccuracy) {
            val change = abs(heading - previous)
            if (minOf(change, 360 - change) < .2) return
        }
        lastHeading = heading
        lastAccuracy = accuracy
        sink?.success(mapOf("ready" to true, "heading" to heading, "accuracy" to accuracy))
    }
}
