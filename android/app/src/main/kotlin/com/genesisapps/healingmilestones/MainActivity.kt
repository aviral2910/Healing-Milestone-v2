package com.genesisapps.healingmilestones

import android.content.ActivityNotFoundException
import android.content.Intent
import android.provider.ContactsContract
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val contactChannel = "com.genesisapps.healingmilestones/contact_card"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, contactChannel)
            .setMethodCallHandler { call, result ->
                if (call.method == "openVcard") {
                    val path = call.argument<String>("path")
                    val name = call.argument<String>("name") ?: "Healing Milestones"
                    val phone = call.argument<String>("phone") ?: ""
                    if (path.isNullOrBlank()) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    result.success(openVcardOrInsert(path, name, phone))
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun openVcardOrInsert(path: String, name: String, phone: String): Boolean {
        val file = File(path)
        if (!file.exists()) return false
        val contentUri = try {
            FileProvider.getUriForFile(this, "$packageName.vcard_provider", file)
        } catch (_: IllegalArgumentException) {
            return false
        }

        val mimeTypes = listOf("text/x-vcard", "text/vcard")
        for (mime in mimeTypes) {
            val viewIntent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(contentUri, mime)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            try {
                startActivity(viewIntent)
                return true
            } catch (_: ActivityNotFoundException) {
                // Try next MIME type / fallback intent
            }
        }

        val insertIntent = Intent(Intent.ACTION_INSERT).apply {
            type = ContactsContract.Contacts.CONTENT_TYPE
            putExtra(ContactsContract.Intents.Insert.NAME, name)
            if (phone.isNotBlank()) {
                putExtra(ContactsContract.Intents.Insert.PHONE, phone)
            }
        }
        return try {
            startActivity(insertIntent)
            true
        } catch (_: ActivityNotFoundException) {
            false
        }
    }
}
