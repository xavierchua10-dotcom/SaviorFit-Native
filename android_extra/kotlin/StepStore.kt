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

    /** Adds the steps taken since the last reading to the day of [atMs]. Returns that day's total. */
    @Synchronized
    fun record(c: Context, counter: Long, atMs: Long): Int {
        val sp = p(c)
        val d = dayStr(atMs)
        val lastC = sp.getLong("last_c", -1L)
        var steps = sp.getInt("d_$d", 0)
        if (lastC >= 0) {
            val delta = if (counter >= lastC) counter - lastC else counter
            steps += delta.toInt()
        } else {
            val boot = System.currentTimeMillis() - SystemClock.elapsedRealtime()
            if (boot >= startOfDay(atMs)) steps += counter.toInt()
        }
        sp.edit().putInt("d_$d", steps).putLong("last_c", counter).apply()
        return steps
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
            val pi = PendingIntent.getBroadcast(
                c, 21, Intent(c, StepAlarmReceiver::class.java),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            am.set(AlarmManager.RTC_WAKEUP, cal.timeInMillis, pi)
        } catch (_: Throwable) {
        }
    }
}
