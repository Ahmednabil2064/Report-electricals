package com.cement.maint.cement_maintenance_app

import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    private val CHANNEL = "com.cement.maint/share"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "sharePdfToWhatsApp" -> {
                    val path = call.argument<String>("path")
                    val text = call.argument<String>("text") ?: ""
                    if (path.isNullOrEmpty()) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    result.success(sharePdfToWhatsApp(path, text))
                }
                "openPdf" -> {
                    val path = call.argument<String>("path")
                    if (path.isNullOrEmpty()) {
                        result.success(false)
                        return@setMethodCallHandler
                    }
                    result.success(openPdf(path))
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun getFileUri(path: String): Uri {
        val file = File(path)
        return FileProvider.getUriForFile(
            this,
            "${applicationContext.packageName}.maintfileprovider",
            file
        )
    }

    private fun isPackageInstalled(pkg: String): Boolean {
        return try {
            packageManager.getPackageInfo(pkg, PackageManager.GET_ACTIVITIES)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun sharePdfToWhatsApp(path: String, text: String): Boolean {
        return try {
            val targetPkg = when {
                isPackageInstalled("com.whatsapp") -> "com.whatsapp"
                isPackageInstalled("com.whatsapp.w4b") -> "com.whatsapp.w4b"
                else -> return false
            }
            val uri = getFileUri(path)
            val intent = Intent(Intent.ACTION_SEND).apply {
                type = "application/pdf"
                setPackage(targetPkg)
                putExtra(Intent.EXTRA_STREAM, uri)
                if (text.isNotEmpty()) {
                    putExtra(Intent.EXTRA_TEXT, text)
                }
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            startActivity(intent)
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun openPdf(path: String): Boolean {
        return try {
            val uri = getFileUri(path)
            val intent = Intent(Intent.ACTION_VIEW).apply {
                setDataAndType(uri, "application/pdf")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            startActivity(Intent.createChooser(intent, "Open PDF Report"))
            true
        } catch (_: Exception) {
            false
        }
    }
}
