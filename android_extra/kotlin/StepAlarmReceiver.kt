package com.saviorfitlogger.saviorfit_native

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Fires just after midnight: saves yesterday's steps so the day is split correctly. Also sets that alarm again after a phone restart or an app update. */
class StepAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (!StepStore.enabled(context)) return
        if (intent?.action != null) {
            StepStore.scheduleMidnight(context) // restart or update: Android dropped the alarm
            return
        }
        val pending = try {
            goAsync()
        } catch (_: Throwable) {
            null
        }
        try {
            StepSensor.readOnce(context, 5000) { v ->
                try {
                    if (v != null) StepStore.record(context, v, StepStore.startOfDay(System.currentTimeMillis()) - 1000)
                } catch (_: Throwable) {
                }
                try {
                    StepsWidget.refresh(context)
                } catch (_: Throwable) {
                }
                try {
                    StepStore.scheduleMidnight(context)
                } catch (_: Throwable) {
                }
                try {
                    pending?.finish()
                } catch (_: Throwable) {
                }
            }
        } catch (_: Throwable) {
            try {
                pending?.finish()
            } catch (_: Throwable) {
            }
        }
    }
}
