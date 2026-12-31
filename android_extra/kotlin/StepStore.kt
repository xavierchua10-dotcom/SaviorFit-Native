package com.saviorfitlogger.saviorfit_native

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

/** Reads the phone's step counter (steps since boot) and turns it into steps per day. Never throws. */
object StepSensor {
    fun supported(context: Context): Boolean = try {
        (context.getSystemService(Context.SENSOR_SERVICE) as SensorManager).getDefaultSensor(Sensor.TYPE_STEP_COUNTER) != null
    } catch (_: Throwable) {
        false
    }

    /** One reading of the counter, or null if there is none within the time limit. */
    fun readOnce(context: Context, timeoutMs: Long, cb: (Long?) -> Unit) {
        try {
            val sm = context.getSystemService(Context.SENSOR_SERVICE) as SensorManager
            val s = sm.getDefaultSensor(Sensor.TYPE_STEP_COUNTER)
            if (s == null) {
                cb(null)
                return
            }
            val h = Handler(Looper.getMainLooper())
            var done = false
            var l: SensorEventListener? = null
            val finish = fun(v: Long?) {
                if (done) return
                done = true
                try {
                    l?.let { sm.unregisterListener(it) }
                } catch (_: Throwable) {
                }
                cb(v)
            }
            l = object : SensorEventListener {
                override fun onSensorChanged(e: SensorEvent) {
                    finish(e.values[0].toLong())
                }

                override fun onAccuracyChanged(s: Sensor?, a: Int) {}
            }
            val ok = sm.registerListener(l, s, SensorManager.SENSOR_DELAY_NORMAL, h)
            if (!ok) {
                finish(null)
                return
            }
            h.postDelayed({ finish(null) }, timeoutMs)
        } catch (_: Throwable) {
            cb(null)
        }
    }
}

object StepStore {
    private const val PREFS = "steps_prefs"

    private fun p(c: Context) = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun dayStr(ms: Long): String = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date(ms))

    fun startOfDay(ms: Long): Long {
        val c = Calendar.getInstance()
        c.timeInMillis = ms
        c.set(Calendar.HOUR_OF_DAY, 0)
        c.set(Calendar.MINUTE, 0)
        c.set(Calendar.SECOND, 0)
        c.set(Calendar.MILLISECOND, 0)
        return c.timeInMillis
    }

    /** The step counting switch in Settings. */
    fun enabled(c: Context): Boolean = try {
        c.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE).getBoolean("flutter.steps_on", false)
    } catch (_: Throwable) {
        false
    }

    private fun midnightIntent(c: Context) = PendingIntent.getBroadcast(
        c, 21, Intent(c, StepAlarmReceiver::class.java),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    )

    /** Counting was switched off: no more midnight alarm, and steps walked while it is off are never added. */
    fun turnedOff(c: Context) {
        try {
            (c.getSystemService(Context.ALARM_SERVICE) as AlarmManager).cancel(midnightIntent(c))
        } catch (_: Throwable) {
        }
        p(c).edit().putBoolean("paused", true).apply()
    }

    /** Shares [steps] walked between two times over the days in between, by how much of the time each day covers. */
    fun spread(fromMs: Long, toMs: Long, steps: Int): Map<String, Int> {
        val out = LinkedHashMap<String, Int>()
        val total = toMs - fromMs
        if (steps <= 0) return out
        if (total <= 0 || startOfDay(fromMs) == startOfDay(toMs)) {
            out[dayStr(toMs)] = steps
            return out
        }
        var at = fromMs
        var given = 0
        while (at < toMs) {
            val cal = Calendar.getInstance()
            cal.timeInMillis = startOfDay(at)
            cal.add(Calendar.DAY_OF_YEAR, 1)
            val end = minOf(cal.timeInMillis, toMs)
            val upTo = (steps.toDouble() * (end - fromMs) / total).toInt()
            out[dayStr(at)] = upTo - given
            given = upTo
            at = end
        }
        val last = dayStr(toMs)
        out[last] = (out[last] ?: 0) + (steps - given)
        return out
    }

    /**
     * Adds the steps taken since the last reading. Usually that is all one day. If the phone gave no reading at
     * midnight, the steps are shared over the days since then. Returns the total for the day of [atMs].
     */
    @Synchronized
    fun record(c: Context, counter: Long, atMs: Long): Int {
        val sp = p(c)
        val d = dayStr(atMs)
        val lastC = sp.getLong("last_c", -1L)
        val lastT = sp.getLong("last_t", -1L)
        val boot = System.currentTimeMillis() - SystemClock.elapsedRealtime()
        val ed = sp.edit()
        val add = HashMap<String, Int>()
        if (sp.getBoolean("paused", false)) {
            ed.remove("paused") // just switched back on: start counting from here
        } else if (lastC >= 0) {
            val restarted = counter < lastC
            val delta = (if (restarted) counter else counter - lastC).toInt()
            if (lastT in 1 until atMs) add.putAll(spread(if (restarted) minOf(maxOf(lastT, boot), atMs) else lastT, atMs, delta)) else add[d] = delta
        } else if (boot >= startOfDay(atMs)) {
            add[d] = counter.toInt()
        }
        for ((k, v) in add) ed.putInt("d_$k", sp.getInt("d_$k", 0) + v)
        ed.putInt("d_$d", sp.getInt("d_$d", 0) + (add[d] ?: 0)).putLong("last_c", counter).putLong("last_t", atMs).apply()
        return sp.getInt("d_$d", 0)
    }

    fun today(c: Context): Int = p(c).getInt("d_" + dayStr(System.currentTimeMillis()), 0)

    fun history(c: Context): Map<String, Int> {
        val out = HashMap<String, Int>()
        for ((k, v) in p(c).all) {
            if (k.startsWith("d_") && v is Int) out[k.substring(2)] = v
        }
        return out
    }

    fun scheduleMidnight(c: Context) {
        try {
            val am = c.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val cal = Calendar.getInstance()
            cal.add(Calendar.DAY_OF_YEAR, 1)
            cal.set(Calendar.HOUR_OF_DAY, 0)
            cal.set(Calendar.MINUTE, 2)
            cal.set(Calendar.SECOND, 0)
            cal.set(Calendar.MILLISECOND, 0)
            am.set(AlarmManager.RTC_WAKEUP, cal.timeInMillis, midnightIntent(c))
        } catch (_: Throwable) {
        }
    }
}
