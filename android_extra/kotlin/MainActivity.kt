package com.saviorfitlogger.saviorfit_native

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var startFlag = false
    private var coachFlag = false
    private var permResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        readIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        readIntent(intent)
    }

    private fun readIntent(i: Intent?) {
        try {
            if (i != null && i.getBooleanExtra("nw_start", false)) {
                startFlag = true
                i.removeExtra("nw_start")
            }
            if (i != null && i.getBooleanExtra("nw_coach", false)) {
                coachFlag = true
                i.removeExtra("nw_coach")
            }
        } catch (_: Throwable) {
        }
    }

    private fun stepsGranted(): Boolean =
        Build.VERSION.SDK_INT < 29 || checkSelfPermission(Manifest.permission.ACTIVITY_RECOGNITION) == PackageManager.PERMISSION_GRANTED

    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == 4321) {
            try {
                permResult?.success(stepsGranted())
            } catch (_: Throwable) {
            }
            permResult = null
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "saviorfit/steps").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "supported" -> result.success(StepSensor.supported(applicationContext))
                    "permission" -> result.success(stepsGranted())
                    "request" -> {
                        if (stepsGranted()) {
                            result.success(true)
                        } else {
                            permResult = result
                            requestPermissions(arrayOf(Manifest.permission.ACTIVITY_RECOGNITION), 4321)
                        }
                    }
                    "read" -> {
                        StepSensor.readOnce(applicationContext, 3000) { v ->
                            try {
                                val today = if (v != null) StepStore.record(applicationContext, v, System.currentTimeMillis()) else StepStore.today(applicationContext)
                                StepsWidget.refresh(applicationContext)
                                result.success(mapOf("ok" to (v != null), "today" to today, "history" to StepStore.history(applicationContext)))
                            } catch (_: Throwable) {
                                result.success(null)
                            }
                        }
                    }
                    "schedule" -> {
                        StepStore.scheduleMidnight(applicationContext)
                        result.success(true)
                    }
                    "cancel" -> {
                        StepStore.turnedOff(applicationContext)
                        StepsWidget.refresh(applicationContext)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            } catch (_: Throwable) {
                try {
                    result.success(null)
                } catch (_: Throwable) {
                }
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "saviorfit/widget").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "update" -> {
                        NextWorkoutWidget.save(applicationContext, call.argument<String>("title") ?: "", call.argument<String>("sub") ?: "")
                        result.success(true)
                    }
                    "week" -> {
                        WeekWidget.save(applicationContext, call.argument<Int>("count") ?: 0, call.argument<Int>("goal") ?: 0)
                        result.success(true)
                    }
                    "consumeCoach" -> {
                        val f = coachFlag
                        coachFlag = false
                        result.success(f)
                    }
                    "consumeStart" -> {
                        val f = startFlag
                        startFlag = false
                        result.success(f)
                    }
                    else -> result.notImplemented()
                }
            } catch (_: Throwable) {
                result.success(false)
            }
        }
    }
}
