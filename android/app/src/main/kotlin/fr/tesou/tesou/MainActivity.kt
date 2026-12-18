package fr.tesou.tesou

import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val portraits by lazy { PortraitPicker(this) }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (!portraits.handle(requestCode, resultCode, data)) {
            super.onActivityResult(requestCode, resultCode, data)
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= 33) setRecentsScreenshotEnabled(false)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tesou/portrait")
            .setMethodCallHandler { call, result ->
                if (call.method == "choose") portraits.choose(result) else result.notImplemented()
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tesou/invitations")
            .setMethodCallHandler { call, result ->
                val message = call.arguments as? String
                if (call.method != "share" || message.isNullOrBlank()) {
                    result.notImplemented()
                } else {
                    val share = Intent(Intent.ACTION_SEND).apply {
                        type = "text/plain"
                        putExtra(Intent.EXTRA_TEXT, message)
                    }
                    startActivity(Intent.createChooser(share, null))
                    result.success(null)
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tesou/privacy")
            .setMethodCallHandler { call, result ->
                if (call.method != "protectRecovery" || call.arguments !is Boolean) {
                    result.notImplemented()
                } else {
                    val flag = WindowManager.LayoutParams.FLAG_SECURE
                    if (call.arguments == true) window.addFlags(flag) else window.clearFlags(flag)
                    result.success(null)
                }
            }
    }
}
