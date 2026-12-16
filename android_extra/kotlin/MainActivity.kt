package com.saviorfitlogger.saviorfit_native

import android.content.Intent
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var startFlag = false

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
        } catch (_: Throwable) {
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "saviorfit/widget").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "update" -> {
                        NextWorkoutWidget.save(applicationContext, call.argument<String>("title") ?: "", call.argument<String>("sub") ?: "")
                        result.success(true)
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
