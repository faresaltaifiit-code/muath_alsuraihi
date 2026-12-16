package com.faresaltaifi.muath_alsuraihi

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PathMeasure
import android.graphics.Shader
import android.graphics.Typeface
import android.os.Build
import android.os.Bundle
import android.os.SystemClock
import android.util.SizeF
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject
import java.util.Calendar
import java.util.Locale
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.sin

private const val PRAYERS = "prayers"
private const val KHATMA = "khatma"
private const val TICK = "com.faresaltaifi.muath_alsuraihi.WIDGET_TICK"
private const val TEN_MINUTES = 600_000L

private const val FOREST = 0xFF14503F.toInt()
private const val EMERALD = 0xFF2F8F78.toInt()
private const val GOLD = 0xFFB98A2E.toInt()
private const val DARK_GOLD = 0xFF7A5B1C.toInt()
private const val MUTED = 0xFF4D5E57.toInt()

/** What the app last saved for the widgets, and when they must be drawn again. */
object StarWidgets {
    private fun store(context: Context) = context.getSharedPreferences("moeen_widgets", Context.MODE_PRIVATE)

    /** [method] and [arguments] come from the same channel that iOS serves. */
    fun save(context: Context, method: String, arguments: Any?): Boolean {
        val key = when (method) {
            "savePrayerSnapshot" -> PRAYERS
            "saveKhatmaSnapshot" -> KHATMA
            else -> return false
        }
        val json = JSONObject(arguments as? Map<*, *> ?: return false).toString()
        if (store(context).getString(key, null) != json) {
            store(context).edit().putString(key, json).apply()
            updateAll(context)
        }
        return true
    }

    /** Null until the app has been opened once with this version. */
    private fun rows(context: Context, key: String, list: String): List<JSONObject>? = try {
        store(context).getString(key, null)?.let { saved ->
            val array = JSONObject(saved).getJSONArray(list)
            List(array.length()) { array.getJSONObject(it) }
        }
    } catch (_: org.json.JSONException) {
        null
    }

    private fun JSONObject.millis(name: String) = (getDouble(name) * 1000).toLong()

    class Next(val name: String, val time: Long, val from: Long, val iqama: Boolean, val after: Pair<String, Long>?)

    fun next(context: Context, now: Long): Next? {
        val prayers = rows(context, PRAYERS, "prayers")?.sortedBy { it.getDouble("adhan") } ?: return null
        prayers.forEachIndexed { index, prayer ->
            val name = prayer.getString("name")
            val adhan = prayer.millis("adhan")
            val iqama = prayer.millis("iqama")
            val after = prayers.getOrNull(index + 1)?.let { it.getString("name") to it.millis("adhan") }
            if (now < adhan) {
                val from = prayers.getOrNull(index - 1)?.millis("adhan") ?: (adhan - 8 * 3_600_000L)
                return Next(name, adhan, from, false, after)
            }
            if (now < iqama) return Next(name, iqama, adhan, true, after)
        }
        return null
    }

    class Portion(val active: Boolean, val read: Int, val target: Int)

    fun portion(context: Context, now: Long): Portion? {
        val days = rows(context, KHATMA, "days") ?: return null
        val day = days.lastOrNull { it.millis("start") <= now } ?: return Portion(false, 0, 0)
        return Portion(true, day.getInt("read"), day.getInt("target"))
    }

    fun updateAll(context: Context) {
        val manager = AppWidgetManager.getInstance(context) ?: return
        val prayer = manager.getAppWidgetIds(ComponentName(context, PrayerStarWidget::class.java))
        val khatma = manager.getAppWidgetIds(ComponentName(context, KhatmaStarWidget::class.java))
        prayer.forEach { PrayerStarWidget().draw(context, manager, it) }
        khatma.forEach { KhatmaStarWidget().draw(context, manager, it) }
        schedule(context, prayer.isNotEmpty(), khatma.isNotEmpty())
    }

    /** Never wakes the phone: a late drawing is done as soon as it is in use. */
    fun schedule(context: Context, prayer: Boolean, khatma: Boolean) {
        val alarms = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = PendingIntent.getBroadcast(
            context, 0, Intent(context, PrayerStarWidget::class.java).setAction(TICK),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        alarms.cancel(intent)
        val now = System.currentTimeMillis()
        val midnight = Calendar.getInstance().apply {
            add(Calendar.DAY_OF_YEAR, 1)
            set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0); set(Calendar.SECOND, 1); set(Calendar.MILLISECOND, 0)
        }.timeInMillis
        val change = listOfNotNull(
            if (prayer) next(context, now)?.time else null,
            if (khatma) midnight else null
        ).minOrNull() ?: return
        val exact = Build.VERSION.SDK_INT < 31 || alarms.canScheduleExactAlarms()
        if (prayer && change > now + TEN_MINUTES) {
            alarms.set(AlarmManager.RTC, now + TEN_MINUTES, intent)
        } else if (exact) {
            alarms.setExact(AlarmManager.RTC, change, intent)
        } else {
            alarms.set(AlarmManager.RTC, change, intent)
        }
    }

    /** 12-hour clock with western digits, as in the app. */
    fun clock(millis: Long): String {
        val time = Calendar.getInstance().apply { timeInMillis = millis }
        val hour = time.get(Calendar.HOUR).let { if (it == 0) 12 else it }
        return String.format(Locale.US, "%d:%02d", hour, time.get(Calendar.MINUTE))
    }
}

/** A cream card with the app's star, whose outline fills as the moment approaches. */
private class Card(private val context: Context, widthDp: Float, heightDp: Float) {
    private val density = min(context.resources.displayMetrics.density, 3f)
    val width = (widthDp * density).coerceIn(80f, 1400f)
    val height = (heightDp * density).coerceIn(80f, 1400f)
    val bitmap: Bitmap = Bitmap.createBitmap(width.toInt(), height.toInt(), Bitmap.Config.ARGB_8888)
    private val canvas = Canvas(bitmap)

    init {
        val fill = Paint(Paint.ANTI_ALIAS_FLAG)
        fill.shader = LinearGradient(width, 0f, 0f, height, 0xFFFFFDF8.toInt(), 0xFFF2E8D2.toInt(), Shader.TileMode.CLAMP)
        val radius = 24 * density
        canvas.drawRoundRect(0f, 0f, width, height, radius, radius, fill)
        val edge = outline(0xFFE3D3AC.toInt(), density)
        canvas.drawRoundRect(density / 2, density / 2, width - density / 2, height - density / 2, radius, radius, edge)
    }

    private fun outline(color: Int, thickness: Float) = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        this.color = color
        style = Paint.Style.STROKE
        strokeWidth = thickness
        strokeCap = Paint.Cap.ROUND
        strokeJoin = Paint.Join.ROUND
    }

    fun star(x: Float, y: Float, radius: Float, progress: Float, color: Int) {
        val path = Path()
        for (i in 0 until 16) {
            val angle = -PI / 2 + i * PI / 8
            val length = if (i % 2 == 0) radius else radius * .765f
            val px = x + (cos(angle) * length).toFloat()
            val py = y + (sin(angle) * length).toFloat()
            if (i == 0) path.moveTo(px, py) else path.lineTo(px, py)
        }
        path.close()
        val thickness = radius * .09f
        canvas.drawPath(path, outline((color and 0xFFFFFF) or 0x33000000, thickness))
        if (progress <= 0f) return
        val measure = PathMeasure(path, false)
        val done = Path()
        measure.getSegment(0f, measure.length * progress.coerceAtMost(1f), done, true)
        canvas.drawPath(done, outline(color, thickness))
    }

    private fun paint(text: String, size: Float, color: Int, font: String, maxWidth: Float): Paint {
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        paint.typeface = typeface(context, font)
        paint.color = color
        paint.textSize = size
        val measured = paint.measureText(text)
        if (measured > maxWidth) paint.textSize = size * maxWidth / measured
        return paint
    }

    /** [y] is the baseline. */
    fun center(text: String, x: Float, y: Float, size: Float, color: Int, font: String, maxWidth: Float) {
        val paint = paint(text, size, color, font, maxWidth)
        paint.textAlign = Paint.Align.CENTER
        canvas.drawText(text, x, y, paint)
    }

    fun right(text: String, x: Float, y: Float, size: Float, color: Int, font: String, maxWidth: Float): Float {
        val paint = paint(text, size, color, font, maxWidth)
        paint.textAlign = Paint.Align.RIGHT
        canvas.drawText(text, x, y, paint)
        return paint.measureText(text)
    }

    companion object {
        const val AMIRI = "Amiri-Bold"
        const val BOLD = "Tajawal-Bold"
        const val MEDIUM = "Tajawal-Medium"
        private val fonts = HashMap<String, Typeface>()

        private fun typeface(context: Context, name: String) = fonts.getOrPut(name) {
            try {
                Typeface.createFromAsset(context.assets, "flutter_assets/assets/fonts/$name.ttf")
            } catch (_: RuntimeException) {
                Typeface.DEFAULT_BOLD
            }
        }
    }
}

abstract class StarWidget : AppWidgetProvider() {
    /** The page that a tap opens, see PrayerNotificationEvents. */
    protected abstract val payload: String

    /** Draws the card and returns its views. */
    protected abstract fun views(context: Context, width: Float, height: Float): RemoteViews

    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            TICK, Intent.ACTION_TIME_CHANGED, Intent.ACTION_TIMEZONE_CHANGED -> StarWidgets.updateAll(context)
            else -> super.onReceive(context, intent)
        }
    }

    // Also sent by the system after a restart, which clears the alarms.
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) = StarWidgets.updateAll(context)

    override fun onDisabled(context: Context) = StarWidgets.updateAll(context)

    override fun onAppWidgetOptionsChanged(context: Context, manager: AppWidgetManager, id: Int, options: Bundle) =
        draw(context, manager, id)

    fun draw(context: Context, manager: AppWidgetManager, id: Int) {
        val options = manager.getAppWidgetOptions(id)
        if (Build.VERSION.SDK_INT >= 31) {
            @Suppress("DEPRECATION")
            val sizes = options.getParcelableArrayList<SizeF>(AppWidgetManager.OPTION_APPWIDGET_SIZES)
                ?.distinct()?.filter { it.width > 0 && it.height > 0 }?.take(4)
            if (!sizes.isNullOrEmpty()) {
                manager.updateAppWidget(id, RemoteViews(sizes.associateWith { tappable(context, it.width, it.height) }))
                return
            }
        }
        val info = manager.getAppWidgetInfo(id)
        val density = context.resources.displayMetrics.density
        fun option(name: String, fallback: Int?) =
            options.getInt(name).takeIf { it > 0 }?.toFloat() ?: ((fallback ?: 0) / density).coerceAtLeast(110f)
        val portrait = tappable(
            context,
            option(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, info?.minWidth),
            option(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, info?.minHeight)
        )
        val landscape = tappable(
            context,
            option(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH, info?.minWidth),
            option(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, info?.minHeight)
        )
        manager.updateAppWidget(id, RemoteViews(landscape, portrait))
    }

    private fun tappable(context: Context, width: Float, height: Float): RemoteViews {
        val open = Intent(context, MainActivity::class.java)
            .setAction("com.faresaltaifi.muath_alsuraihi.$payload")
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            .putExtra(MainActivity.WIDGET_PAGE, payload)
        val tap = PendingIntent.getActivity(
            context, 0, open, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        return views(context, width, height).apply { setOnClickPendingIntent(R.id.star_widget, tap) }
    }

    /** A square card: the star with a title and a value inside it. */
    internal fun small(
        context: Context, width: Float, height: Float,
        title: String, value: String, valueSize: Float, progress: Float, color: Int
    ): RemoteViews {
        val card = Card(context, width, height)
        val unit = min(card.width, card.height) / 165f
        val x = card.width / 2
        val y = card.height / 2
        card.star(x, y, 71 * unit, progress, color)
        card.center(title, x, y - 11 * unit, 29 * unit, FOREST, Card.AMIRI, 92 * unit)
        card.center(value, x, y + 31 * unit, valueSize * unit, FOREST, Card.BOLD, 94 * unit)
        return image(context, card, "$title $value")
    }

    internal fun message(context: Context, width: Float, height: Float, title: String): RemoteViews {
        val card = Card(context, width, height)
        val unit = min(card.width, card.height) / 165f
        val x = card.width / 2
        val y = card.height / 2
        card.star(x, y, 71 * unit, 0f, GOLD)
        card.center(title, x, y - 11 * unit, 27 * unit, FOREST, Card.AMIRI, 92 * unit)
        card.center("افتح التطبيق", x, y + 24 * unit, 18 * unit, DARK_GOLD, Card.BOLD, 92 * unit)
        return image(context, card, "$title، افتح التطبيق")
    }

    private fun image(context: Context, card: Card, description: String) =
        RemoteViews(context.packageName, R.layout.star_widget).apply {
            setImageViewBitmap(R.id.star_card, card.bitmap)
            setContentDescription(R.id.star_card, description)
            setViewVisibility(R.id.star_countdown_box, View.GONE)
        }
}

class PrayerStarWidget : StarWidget() {
    override val payload = "open_prayer_times"

    override fun views(context: Context, width: Float, height: Float): RemoteViews {
        val now = System.currentTimeMillis()
        val next = StarWidgets.next(context, now) ?: return message(context, width, height, "مواقيت الصلاة")
        val progress = (now - next.from).toFloat() / (next.time - next.from).coerceAtLeast(1)
        val name = if (next.iqama) "إقامة ${next.name}" else next.name
        val time = StarWidgets.clock(next.time)
        if (width < height * 1.45f) return small(context, width, height, name, time, 37f, progress, GOLD)

        val card = Card(context, width, height)
        val unit = min(card.width / 345f, card.height / 165f)
        val middle = card.height / 2
        val right = card.width - 24 * unit
        card.star(85 * unit, middle, 66 * unit, progress, GOLD)
        card.center(time, 85 * unit, middle + 13 * unit, 38 * unit, FOREST, Card.BOLD, 92 * unit)
        val room = right - 174 * unit
        card.right(name, right, middle - 15 * unit, 50 * unit, FOREST, Card.AMIRI, room)
        val label = card.right("باقي", right, middle + 24 * unit, 22 * unit, DARK_GOLD, Card.BOLD, room)
        next.after?.let { (after, at) ->
            card.right("ثم $after ${StarWidgets.clock(at)}", right, middle + 56 * unit, 20 * unit, MUTED, Card.MEDIUM, room)
        }

        // The card is drawn at most at density 3; the views use the real pixels.
        val real = width * context.resources.displayMetrics.density / card.width
        return RemoteViews(context.packageName, R.layout.star_widget).apply {
            setImageViewBitmap(R.id.star_card, card.bitmap)
            setContentDescription(R.id.star_card, "$name $time")
            setViewVisibility(R.id.star_countdown_box, View.VISIBLE)
            setViewPadding(
                R.id.star_countdown_box, 0, ((middle + 1 * unit) * real).toInt(),
                ((24 * unit + label + 7 * unit) * real).toInt(), ((card.height - middle - 32 * unit) * real).toInt()
            )
            setTextViewTextSize(R.id.star_countdown, TypedValue.COMPLEX_UNIT_PX, 25 * unit * real)
            setChronometerCountDown(R.id.star_countdown, true)
            setChronometer(R.id.star_countdown, SystemClock.elapsedRealtime() + next.time - now, null, true)
        }
    }
}

class KhatmaStarWidget : StarWidget() {
    override val payload = "open_khatma"

    override fun views(context: Context, width: Float, height: Float): RemoteViews {
        val portion = StarWidgets.portion(context, System.currentTimeMillis())
            ?: return message(context, width, height, "وردك")
        if (!portion.active) return small(context, width, height, "ختمتك", "ابدأ الآن", 20f, 0f, EMERALD)
        val progress = portion.read.toFloat() / portion.target.coerceAtLeast(1)
        return small(context, width, height, "وردك", "${portion.read} من ${portion.target}", 24f, progress, EMERALD)
    }
}
