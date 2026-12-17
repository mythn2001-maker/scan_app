package vn.khaitoan.xaydung_calc

import android.app.Activity
import android.content.Intent
import android.net.Uri
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import android.provider.ContactsContract.CommonDataKinds.Phone
import android.speech.RecognizerIntent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

// Danh bạ, giọng nói, lưu file: dùng màn hình có sẵn của Android, không cần xin quyền
class MainActivity : FlutterActivity() {
    private var pending: MethodChannel.Result? = null
    private var source: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app/native")
            .setMethodCallHandler { call, result ->
                if (call.method == "ocr") {
                    try {
                        val image = InputImage.fromFilePath(
                            this, Uri.fromFile(File(call.argument<String>("path")!!)))
                        val reader = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
                        reader.process(image)
                            .addOnSuccessListener { result.success(it.text) }
                            .addOnFailureListener { result.error("ocr", it.message, null) }
                            .addOnCompleteListener { reader.close() }
                    } catch (e: Exception) {
                        result.error("ocr", e.message, null)
                    }
                    return@setMethodCallHandler
                }
                val (intent, code) = when (call.method) {
                    "contact" -> Intent(Intent.ACTION_PICK, Phone.CONTENT_URI) to 7101
                    "speak" -> Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                        .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL,
                            RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                        .putExtra(RecognizerIntent.EXTRA_LANGUAGE, "vi-VN") to 7102
                    "save" -> {
                        source = call.argument("path")
                        Intent(Intent.ACTION_CREATE_DOCUMENT)
                            .addCategory(Intent.CATEGORY_OPENABLE)
                            .setType(call.argument("mime"))
                            .putExtra(Intent.EXTRA_TITLE, call.argument<String>("name")) to 7103
                    }
                    else -> return@setMethodCallHandler result.notImplemented()
                }
                if (pending != null) return@setMethodCallHandler result.success(null)
                pending = result
                try {
                    startActivityForResult(intent, code)
                } catch (e: Exception) {
                    pending = null
                    result.error("unavailable", "Máy không hỗ trợ chức năng này", null)
                }
            }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode !in 7101..7103) return super.onActivityResult(requestCode, resultCode, data)
        val result = pending ?: return
        pending = null
        if (resultCode != Activity.RESULT_OK || data == null) return result.success(null)
        try {
            when (requestCode) {
                7101 -> contentResolver.query(data.data!!,
                    arrayOf(Phone.DISPLAY_NAME, Phone.NUMBER), null, null, null).use { c ->
                    result.success(if (c != null && c.moveToFirst())
                        mapOf("n" to (c.getString(0) ?: ""), "t" to (c.getString(1) ?: "")) else null)
                }
                7102 -> result.success(
                    data.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)?.firstOrNull())
                else -> {
                    contentResolver.openOutputStream(data.data!!)!!.use { out ->
                        File(source!!).inputStream().use { it.copyTo(out) }
                    }
                    result.success(true)
                }
            }
        } catch (e: Exception) {
            result.error("failed", e.message, null)
        }
    }
}
