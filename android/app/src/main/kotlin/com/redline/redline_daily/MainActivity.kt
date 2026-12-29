package com.redline.redline_daily

import android.app.Activity
import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.MediaStore
import android.view.WindowManager
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/** Shares story images from the cache folder. */
class StoryFileProvider : FileProvider()

class MainActivity : FlutterActivity() {
    private var pendingSave: Pair<ByteArray, MethodChannel.Result>? = null
    private var launchAction: String? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val replayed = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (savedInstanceState == null && !replayed) {
            launchAction = intent.getStringExtra(WidgetStore.EXTRA_ACTION)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        intent.getStringExtra(WidgetStore.EXTRA_ACTION)?.let {
            launchAction = it
            channel?.invokeMethod("widgetEvent", null)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messenger, "com.redline.redline_daily/browser")
            .setMethodCallHandler { call, result ->
                if (call.method == "openUrl") openUrl(call, result) else result.notImplemented()
            }
        channel = MethodChannel(messenger, "redline/native").also {
            it.setMethodCallHandler { call, result ->
                try {
                    onNative(call, result)
                } catch (e: Exception) {
                    result.error("NATIVE", e.message, null)
                }
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        channel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    private fun openUrl(call: MethodCall, result: MethodChannel.Result) {
        val url = call.argument<String>("url")
        if (url.isNullOrBlank()) {
            result.error("INVALID_URL", "URL is empty", null)
            return
        }
        try {
            val intent = Intent(Intent.ACTION_VIEW, Uri.parse(url))
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            startActivity(intent)
            result.success(true)
        } catch (e: Exception) {
            result.error("LAUNCH_FAILED", e.message, null)
        }
    }

    private fun onNative(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "saveDocument" -> askWhereToSave(
                call.argument<ByteArray>("bytes")!!,
                call.argument<String>("name")!!,
                call.argument<String>("mime")!!,
                result
            )
            "saveImage" -> {
                val bytes = call.argument<ByteArray>("bytes")!!
                val name = call.argument<String>("name")!!
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    result.success(saveToGallery(bytes, name))
                } else {
                    askWhereToSave(bytes, name, "image/png", result)
                }
            }
            "shareImage" -> {
                shareImage(call.argument<ByteArray>("bytes")!!, call.argument<String>("name")!!)
                result.success(true)
            }
            "pushWidgets" -> {
                WidgetStore.setSnapshot(this, call.argument<String>("json")!!)
                result.success(null)
            }
            "keepAwake" -> {
                val flag = WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
                if (call.argument<Boolean>("on") == true) window.addFlags(flag)
                else window.clearFlags(flag)
                result.success(null)
            }
            "peekWidgetTicks" -> result.success(WidgetStore.ticks(this).toString())
            "clearWidgetTicks" -> {
                WidgetStore.dropTicks(this, call.argument<Int>("count") ?: 0)
                result.success(null)
            }
            "takeLaunchAction" -> {
                result.success(launchAction)
                launchAction = null
            }
            else -> result.notImplemented()
        }
    }

    private fun askWhereToSave(
        bytes: ByteArray, name: String, mime: String, result: MethodChannel.Result
    ) {
        if (pendingSave != null) {
            result.error("BUSY", "A save is already open", null)
            return
        }
        val intent = Intent(Intent.ACTION_CREATE_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType(mime)
            .putExtra(Intent.EXTRA_TITLE, name)
        startActivityForResult(intent, SAVE_REQUEST)
        pendingSave = Pair(bytes, result)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != SAVE_REQUEST) {
            super.onActivityResult(requestCode, resultCode, data)
            return
        }
        val (bytes, result) = pendingSave ?: return
        pendingSave = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(false)
            return
        }
        try {
            contentResolver.openOutputStream(uri, "wt")!!.use { it.write(bytes) }
            result.success(true)
        } catch (e: Exception) {
            result.error("SAVE_FAILED", e.message, null)
        }
    }

    private fun saveToGallery(bytes: ByteArray, name: String): Boolean {
        val values = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, name)
            put(MediaStore.Images.Media.MIME_TYPE, "image/png")
            put(
                MediaStore.Images.Media.RELATIVE_PATH,
                Environment.DIRECTORY_PICTURES + "/Redline Daily"
            )
            put(MediaStore.Images.Media.IS_PENDING, 1)
        }
        val uri = contentResolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
            ?: return false
        try {
            contentResolver.openOutputStream(uri)!!.use { it.write(bytes) }
            values.clear()
            values.put(MediaStore.Images.Media.IS_PENDING, 0)
            contentResolver.update(uri, values, null, null)
            return true
        } catch (e: Exception) {
            contentResolver.delete(uri, null, null)
            throw e
        }
    }

    private fun shareImage(bytes: ByteArray, name: String) {
        val dir = File(cacheDir, "stories").apply { mkdirs() }
        val file = File(dir, File(name).name)
        file.writeBytes(bytes)
        val uri = FileProvider.getUriForFile(this, "$packageName.stories", file)
        val send = Intent(Intent.ACTION_SEND)
            .setType("image/png")
            .putExtra(Intent.EXTRA_STREAM, uri)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        startActivity(Intent.createChooser(send, null))
    }

    companion object {
        private const val SAVE_REQUEST = 7301

        /** Set while the app's engine is alive, so a widget tick reaches it at once. */
        var channel: MethodChannel? = null
    }
}
