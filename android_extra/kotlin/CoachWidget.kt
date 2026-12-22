package com.saviorfitlogger.saviorfit_native

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews

/** Home screen widget: one tap opens Tell Coach and starts listening. */
class CoachWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        for (id in appWidgetIds) {
            try {
                val v = RemoteViews(context.packageName, R.layout.coach_widget)
                val i = Intent(context, MainActivity::class.java).apply {
                    putExtra("nw_coach", true)
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
                }
                v.setOnClickPendingIntent(R.id.cw_root, PendingIntent.getActivity(context, 41, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
                appWidgetManager.updateAppWidget(id, v)
            } catch (_: Throwable) {
            }
        }
    }
}
