package com.saviorfitlogger.saviorfit_native

import android.Manifest
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.os.Build
import android.widget.RemoteViews
import java.util.Locale

/** Home screen widget: today's steps (ring) + a START WORKOUT button. Every step is wrapped so it can never crash the app. */
class StepsWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        val pending = try {
            goAsync()
        } catch (_: Throwable) {
            null
        }
        var drawn = false
        val draw = fun() {
            if (drawn) return
            drawn = true
            for (id in appWidgetIds) {
                try {
                    appWidgetManager.updateAppWidget(id, build(context))
                } catch (_: Throwable) {
                }
            }
            try {
                pending?.finish()
            } catch (_: Throwable) {
            }
        }
        try {
            if (canRead(context)) {
                StepSensor.readOnce(context, 3000) { v ->
                    try {
                        if (v != null) StepStore.record(context, v, System.currentTimeMillis())
                    } catch (_: Throwable) {
                    }
                    draw()
                }
            } else {
                draw()
            }
        } catch (_: Throwable) {
            draw()
        }
    }

    companion object {
        private fun fl(context: Context) = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)

        private fun canRead(context: Context): Boolean = try {
            val on = fl(context).getBoolean("flutter.steps_on", false)
            val perm = Build.VERSION.SDK_INT < 29 || context.checkSelfPermission(Manifest.permission.ACTIVITY_RECOGNITION) == PackageManager.PERMISSION_GRANTED
            on && perm
        } catch (_: Throwable) {
            false
        }

        private fun goal(context: Context): Int = try {
            ((fl(context).all["flutter.steps_goal"] as? Number)?.toInt() ?: 8000).coerceAtLeast(1)
        } catch (_: Throwable) {
            8000
        }

        /** Redraws every steps widget with the latest saved numbers. */
        fun refresh(context: Context) {
            try {
                val mgr = AppWidgetManager.getInstance(context)
                val ids = mgr.getAppWidgetIds(ComponentName(context, StepsWidget::class.java))
                for (id in ids) {
                    try {
                        mgr.updateAppWidget(id, build(context))
                    } catch (_: Throwable) {
                    }
                }
            } catch (_: Throwable) {
            }
        }

        private fun fmt(n: Int): String = String.format(Locale.US, "%,d", n)

        private fun ring(frac: Float, done: Boolean): Bitmap {
            val size = 240
            val bmp = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
            val c = Canvas(bmp)
            val stroke = 24f
            val r = RectF(stroke, stroke, size - stroke, size - stroke)
            val p = Paint(Paint.ANTI_ALIAS_FLAG)
            p.style = Paint.Style.STROKE
            p.strokeWidth = stroke
            p.color = 0xFF2A303A.toInt()
            c.drawArc(r, 0f, 360f, false, p)
            if (frac > 0f) {
                p.color = if (done) 0xFFF2B134.toInt() else 0xFFE9B83B.toInt()
                p.strokeCap = Paint.Cap.ROUND
                c.drawArc(r, -90f, 360f * frac.coerceAtMost(1f), false, p)
            }
            val t = Paint(Paint.ANTI_ALIAS_FLAG)
            t.color = if (done) 0xFFF2B134.toInt() else 0xFFE9E6DF.toInt()
            t.textSize = 56f
            t.typeface = Typeface.DEFAULT_BOLD
            t.textAlign = Paint.Align.CENTER
            c.drawText("${(frac * 100).toInt().coerceAtMost(100)}%", size / 2f, size / 2f + 20f, t)
            return bmp
        }

        private fun build(context: Context): RemoteViews {
            val v = RemoteViews(context.packageName, R.layout.steps_widget)
            val on = canRead(context)
            val g = goal(context)
            val steps = if (on) StepStore.today(context) else 0
            val done = on && steps >= g
            val frac = if (on) steps.toFloat() / g else 0f
            v.setImageViewBitmap(R.id.sw_ring, ring(frac, done))
            if (on) {
                v.setTextViewText(R.id.sw_steps, fmt(steps))
                v.setTextViewText(R.id.sw_sub, if (done) "Goal done \u2713" else "${fmt(g - steps)} to go \u00b7 goal ${fmt(g)}")
            } else {
                v.setTextViewText(R.id.sw_steps, "Steps off")
                v.setTextViewText(R.id.sw_sub, "Turn on in SaviorFit")
            }
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            val f = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
            val start = Intent(context, MainActivity::class.java).apply {
                putExtra("nw_start", true)
                addFlags(f)
            }
            val open = Intent(context, MainActivity::class.java).apply { addFlags(f) }
            v.setOnClickPendingIntent(R.id.sw_start, PendingIntent.getActivity(context, 31, start, flags))
            v.setOnClickPendingIntent(R.id.sw_root, PendingIntent.getActivity(context, 32, open, flags))
            return v
        }
    }
}
