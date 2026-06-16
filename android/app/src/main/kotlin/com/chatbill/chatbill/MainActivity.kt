package com.chatbill.chatbill

import android.content.ComponentName
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var shouldTriggerRecord = false
    private var quickRecordChannel: MethodChannel? = null

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        super.onCreate(savedInstanceState)
        handleIntent(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleIntent(intent)
    }

    private fun handleIntent(intent: Intent?) {
        val data: Uri? = intent?.data
        if (data?.toString() == "chatbill://record") {
            shouldTriggerRecord = true
            triggerQuickRecordEvent()
        }
    }

    private fun triggerQuickRecordEvent() {
        if (shouldTriggerRecord) {
            quickRecordChannel?.invokeMethod("trigger", null)
            shouldTriggerRecord = false // 消费掉
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        quickRecordChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.screenremind/quick_record").apply {
            setMethodCallHandler { call, result ->
                if (call.method == "check") {
                    result.success(shouldTriggerRecord)
                    shouldTriggerRecord = false // 消费掉
                } else {
                    result.notImplemented()
                }
            }
        }

        // 页面再次处于活跃状态时检查是否有待处理的快捷录音
        triggerQuickRecordEvent()

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.screenremind/screensaver")
            .setMethodCallHandler { call, result ->
                if (call.method == "openScreenSaverSettings") {
                    startActivity(Intent(Settings.ACTION_DREAM_SETTINGS))
                    result.success(true)
                } else {
                    result.notImplemented()
                }
            }

        // ── Xiaomi / MIUI / HyperOS helper channel ──────────────────────────
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.screenremind/miui_settings")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "isXiaomi" -> {
                        val brand = Build.BRAND?.lowercase() ?: ""
                        val manufacturer = Build.MANUFACTURER?.lowercase() ?: ""
                        val isXiaomi = brand.contains("xiaomi") ||
                                       brand.contains("redmi") ||
                                       brand.contains("poco")  ||
                                       manufacturer.contains("xiaomi")
                        result.success(isXiaomi)
                    }
                    "openAutostart" -> {
                        // MIUI autostart settings
                        try {
                            val intent = Intent().apply {
                                component = ComponentName(
                                    "com.miui.securitycenter",
                                    "com.miui.permcenter.autostart.AutoStartManagementActivity"
                                )
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (_: Exception) {
                            // HyperOS / MIUI 14+ alternate path
                            try {
                                val intent = Intent("miui.intent.action.APP_PERM_EDITOR").apply {
                                    setClassName("com.miui.securitycenter",
                                        "com.miui.permcenter.permissions.AppPermissionsEditorActivity")
                                    putExtra("extra_pkgname", packageName)
                                }
                                startActivity(intent)
                                result.success(true)
                            } catch (_: Exception) {
                                openAppSettings(result)
                            }
                        }
                    }
                    "openBatteryOptimization" -> {
                        try {
                            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                                val intent = Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS).apply {
                                    data = Uri.parse("package:$packageName")
                                }
                                startActivity(intent)
                            } else {
                                openAppSettings(result)
                                return@setMethodCallHandler
                            }
                            result.success(true)
                        } catch (_: Exception) {
                            openAppSettings(result)
                        }
                    }
                    "openNotificationSettings" -> {
                        try {
                            val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).apply {
                                putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                            }
                            startActivity(intent)
                            result.success(true)
                        } catch (_: Exception) {
                            openAppSettings(result)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun openAppSettings(result: MethodChannel.Result) {
        try {
            val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                data = Uri.parse("package:$packageName")
            }
            startActivity(intent)
            result.success(true)
        } catch (_: Exception) {
            result.error("SETTINGS_ERROR", "Cannot open settings", null)
        }
    }
}
