package com.saviorfitlogger.saviorfit_native

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews

/** Home screen widget: workouts done this week (and the weekly goal, if set). */
class WeekWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        for (id in appWidgetIds) {
            try {
                appWidgetManager.updateAppWidget(id, build(context))
            } catch (_: Throwable) {
            }
        }
    }

    companion object {
        private const val PREFS = "wk_prefs"

        /** The date of this week's Monday. */
        private fun monday(): String {
            val c = java.util.Calendar.getInstance()
            c.add(java.util.Calendar.DAY_OF_YEAR, -((c.get(java.util.Calendar.DAY_OF_WEEK) + 5) % 7))
            return StepStore.dayStr(c.timeInMillis)
        }

        fun save(context: Context, count: Int, goal: Int) {
            try {
                context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putInt("c", count).putInt("g", goal).putString("w", monday()).apply()
                val mgr = AppWidgetManager.getInstance(context)
                for (id in mgr.getAppWidgetIds(ComponentName(context, WeekWidget::class.java))) {
                    try {
                        mgr.updateAppWidget(id, build(context))
                    } catch (_: Throwable) {
                    }
                }
            } catch (_: Throwable) {
            }
        }

        private fun build(context: Context): RemoteViews {
            val p = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            // a count saved in an earlier week is not this week's count
            val c = if (p.getString("w", null) == monday()) p.getInt("c", 0) else 0
            val g = p.getInt("g", 0)
            val v = RemoteViews(context.packageName, R.layout.week_widget)
            if (g > 0) {
                v.setTextViewText(R.id.ww_text, "$c of $g workouts")
                v.setViewVisibility(R.id.ww_bar, android.view.View.VISIBLE)
                v.setProgressBar(R.id.ww_bar, g, c.coerceAtMost(g), false)
            } else {
                v.setTextViewText(R.id.ww_text, if (c == 1) "1 workout" else "$c workouts")
                v.setViewVisibility(R.id.ww_bar, android.view.View.GONE)
            }
            val i = Intent(context, MainActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            }
            v.setOnClickPendingIntent(R.id.ww_root, PendingIntent.getActivity(context, 51, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
            return v
        }
    }
}
