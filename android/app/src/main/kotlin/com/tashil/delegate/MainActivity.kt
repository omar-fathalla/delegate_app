package com.tashil.delegate

import android.content.ClipData
import android.content.ClipDescription
import android.content.ClipboardManager
import android.content.Context
import android.os.Build
import android.os.PersistableBundle
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterActivity() {
    // TAS-261: device_info_plus' androidInfo.id is Build.ID (a build number
    // shared by many phones). Settings.Secure.ANDROID_ID is unique per device,
    // app signing key and user, and survives reinstalls.
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tashil/device_id")
            .setMethodCallHandler { call, result ->
                if (call.method == "androidId") {
                    val id = try {
                        Settings.Secure.getString(contentResolver, Settings.Secure.ANDROID_ID)
                    } catch (e: Exception) {
                        null
                    }
                    result.success(id ?: "")
                } else {
                    result.notImplemented()
                }
            }
        // TAS-829: copy a secret with EXTRA_IS_SENSITIVE so Android 13+
        // shows dots in the clipboard preview instead of the text.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tashil/sensitive_clipboard")
            .setMethodCallHandler { call, result ->
                if (call.method != "copy") {
                    result.notImplemented()
                    return@setMethodCallHandler
                }
                val text = call.argument<String>("text")
                if (text == null) {
                    result.error("bad_args", "text is required", null)
                    return@setMethodCallHandler
                }
                try {
                    val clip = ClipData.newPlainText("", text)
                    // ClipDescription.setExtras is API 24+; below that the
                    // copy works without the flag.
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.N) {
                        clip.description.extras = PersistableBundle().apply {
                            val key = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                                ClipDescription.EXTRA_IS_SENSITIVE
                            } else {
                                "android.content.extra.IS_SENSITIVE"
                            }
                            putBoolean(key, true)
                        }
                    }
                    val manager = getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                    manager.setPrimaryClip(clip)
                    result.success(null)
                } catch (e: Exception) {
                    result.error("copy_failed", e.javaClass.simpleName, null)
                }
            }
    }
}
