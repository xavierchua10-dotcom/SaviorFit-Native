package com.saviorfitlogger.saviorfit_native

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews

/** Home screen widget: next workout + Start. Every step is wrapped so a widget problem can never crash the app. */
class NextWorkoutWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        for (id in appWidgetIds) {
            try {
                appWidgetManager.updateAppWidget(id, build(context))
            } catch (_: Throwable) {
            }
        }
    }

    companion object {
        private const val PREFS = "nw_prefs"

        fun save(context: Context, title: String, sub: String) {
            try {
                context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString("t", title).putString("s", sub).putString("d", StepStore.dayStr(System.currentTimeMillis())).apply()
                val mgr = AppWidgetManager.getInstance(context)
                val ids = mgr.getAppWidgetIds(ComponentName(context, NextWorkoutWidget::class.java))
                for (id in ids) {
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
            val v = RemoteViews(context.packageName, R.layout.next_workout_widget)
            // the pick is only right on the day it was made
            val fresh = p.getString("d", null) == StepStore.dayStr(System.currentTimeMillis())
            v.setTextViewText(R.id.nw_title, (if (fresh) p.getString("t", null) else null) ?: "Open SaviorFit")
            v.setTextViewText(R.id.nw_sub, (if (fresh) p.getString("s", null) else null) ?: "Tap to see today's workout")
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            val start = Intent(context, MainActivity::class.java).apply {
                putExtra("nw_start", true)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            }
            val open = Intent(context, MainActivity::class.java).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            }
            v.setOnClickPendingIntent(R.id.nw_start, PendingIntent.getActivity(context, 11, start, flags))
            v.setOnClickPendingIntent(R.id.nw_root, PendingIntent.getActivity(context, 12, open, flags))
            return v
        }
    }
}
