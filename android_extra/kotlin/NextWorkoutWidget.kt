package com.saviorfitlogger.saviorfit_native

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

class NextWorkoutWidget : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences
    ) {
        for (id in appWidgetIds) {
            val v = RemoteViews(context.packageName, R.layout.next_workout_widget)
            v.setTextViewText(R.id.nw_title, widgetData.getString("nw_title", null) ?: "Open SaviorFit")
            v.setTextViewText(R.id.nw_sub, widgetData.getString("nw_sub", null) ?: "Tap to pick a workout")
            val start = HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("saviorfit://start"))
            v.setOnClickPendingIntent(R.id.nw_start, start)
            val open = HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java)
            v.setOnClickPendingIntent(R.id.nw_root, open)
            appWidgetManager.updateAppWidget(id, v)
        }
    }
}
