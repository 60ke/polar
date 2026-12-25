package dev.polar.polar

import android.app.Activity
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null
    private var payload: ByteArray? = null

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        MethodChannel(engine.dartExecutor.binaryMessenger, "dev.polar/export")
            .setMethodCallHandler { call, result ->
                if (call.method != "save") {
                    result.notImplemented()
                } else if (pending != null) {
                    result.error("busy", "已有导出任务", null)
                } else {
                    pending = result
                    payload = call.argument<ByteArray>("bytes")
                    val intent = Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                        addCategory(Intent.CATEGORY_OPENABLE)
                        type = "application/json"
                        putExtra(Intent.EXTRA_TITLE, call.argument<String>("name"))
                    }
                    try {
                        startActivityForResult(intent, 8137)
                    } catch (error: Exception) {
                        pending = null
                        payload = null
                        result.error("picker", error.message, null)
                    }
                }
            }
    }

    override fun onDestroy() {
        val reply = pending
        pending = null
        payload = null
        reply?.error("cancelled", "文件选择已中断，请重新导出", null)
        super.onDestroy()
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != 8137) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val reply = pending ?: return
        val content = payload
        pending = null
        payload = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null || content == null) {
            reply.success(false)
            return
        }
        Thread {
            try {
                requireNotNull(contentResolver.openOutputStream(uri, "wt")).use { it.write(content) }
                runOnUiThread { reply.success(true) }
            } catch (error: Exception) {
                runOnUiThread { reply.error("write", error.message, null) }
            }
        }.start()
    }
}
