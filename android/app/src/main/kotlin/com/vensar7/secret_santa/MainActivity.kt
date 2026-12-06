package com.vensar7.secret_santa

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.ContactsContract.CommonDataKinds.Phone
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val pickPhoneRequest = 100
    private var contactResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.vensar7.secret_santa/phone")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "filesDir" -> result.success(filesDir.absolutePath)
                    "sms" -> {
                        val phone = call.argument<String>("phone")
                        val intent = Intent(Intent.ACTION_SENDTO, Uri.fromParts("smsto", phone, null))
                            .putExtra("sms_body", call.argument<String>("body"))
                        try {
                            startActivity(intent)
                            result.success(null)
                        } catch (error: Exception) {
                            result.error("sms_unavailable", error.message, null)
                        }
                    }
                    "pickContact" -> {
                        if (contactResult != null) {
                            result.error("picker_busy", null, null)
                        } else {
                            contactResult = result
                            try {
                                startActivityForResult(Intent(Intent.ACTION_PICK, Phone.CONTENT_URI), pickPhoneRequest)
                            } catch (error: Exception) {
                                contactResult = null
                                result.error("picker_unavailable", error.message, null)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != pickPhoneRequest) return
        val result = contactResult ?: return
        contactResult = null
        val uri = data?.data
        if (resultCode != Activity.RESULT_OK || uri == null) {
            result.success(null)
            return
        }
        try {
            val contact = contentResolver.query(uri, arrayOf(Phone.DISPLAY_NAME, Phone.NUMBER), null, null, null)
                ?.use { cursor ->
                    if (cursor.moveToFirst()) {
                        mapOf("name" to cursor.getString(0).orEmpty(), "phone" to cursor.getString(1).orEmpty())
                    } else null
                }
            result.success(contact)
        } catch (error: Exception) {
            result.error("contact_unavailable", error.message, null)
        }
    }
}
