package com.genesisapps.healingmilestones

import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.ContactsContract
import android.view.WindowManager
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val contactChannel = "com.genesisapps.healingmilestones/contact_card"
    private val browserChannel = "com.genesisapps.healingmilestones/browser"
    private val screenChannel = "com.genesisapps.healingmilestones/screen"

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

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, browserChannel)
            .setMethodCallHandler { call, result ->
                if (call.method == "openInBrowser") {
                    val url = call.argument<String>("url")
                    if (url.isNullOrBlank()) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    result.success(openUrlInBrowserApp(url))
                } else {
                    result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, screenChannel)
            .setMethodCallHandler { call, result ->
                if (call.method == "setKeepScreenOn") {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    runOnUiThread {
                        if (enabled) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                        }
                    }
                    result.success(true)
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun openUrlInBrowserApp(url: String): Boolean {
        val uri = Uri.parse(url)
        val probeIntent = Intent(Intent.ACTION_VIEW, Uri.parse("https://example.com")).apply {
            addCategory(Intent.CATEGORY_BROWSABLE)
        }

        val candidates = mutableListOf<String>()
        val defaultResolve = packageManager.resolveActivity(
            probeIntent,
            PackageManager.MATCH_DEFAULT_ONLY
        )
        val defaultPkg = defaultResolve?.activityInfo?.packageName
        if (!defaultPkg.isNullOrBlank() && defaultPkg != packageName && defaultPkg != "android") {
            candidates.add(defaultPkg)
        }

        val allBrowsers = packageManager.queryIntentActivities(
            probeIntent,
            PackageManager.MATCH_ALL
        )
        for (info in allBrowsers) {
            val pkg = info.activityInfo?.packageName
            if (!pkg.isNullOrBlank() && pkg != packageName && !candidates.contains(pkg)) {
                candidates.add(pkg)
            }
        }

        for (pkg in listOf(
            "com.android.chrome",
            "com.sec.android.app.sbrowser",
            "org.mozilla.firefox",
            "com.microsoft.emmx"
        )) {
            if (!candidates.contains(pkg)) {
                candidates.add(pkg)
            }
        }

        for (pkg in candidates) {
            val intent = Intent(Intent.ACTION_VIEW, uri).apply {
                addCategory(Intent.CATEGORY_BROWSABLE)
                setPackage(pkg)
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            try {
                startActivity(intent)
                return true
            } catch (_: ActivityNotFoundException) {
                // Try next installed browser
            } catch (_: SecurityException) {
                // Try next installed browser
            }
        }
        return false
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
