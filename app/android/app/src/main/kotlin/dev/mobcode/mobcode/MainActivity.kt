package dev.mobcode.mobcode

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "mobcode/platform").setMethodCallHandler { call, result ->
            when (call.method) {
                // Facts the Linux environment needs and only the platform knows.
                "environment" -> result.success(
                    mapOf(
                        "nativeLibraryDir" to applicationInfo.nativeLibraryDir,
                        "abi" to (Build.SUPPORTED_ABIS.firstOrNull() ?: ""),
                        "sdk" to Build.VERSION.SDK_INT,
                    )
                )
                // Hands an APK (already copied under cache/apk/) to the system
                // installer. Returns "started", or "permission" after sending
                // the user to the "install unknown apps" setting.
                "installApk" -> {
                    val path = call.argument<String>("path")
                    if (path == null) {
                        result.error("args", "path manquant", null)
                        return@setMethodCallHandler
                    }
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && !packageManager.canRequestPackageInstalls()) {
                        startActivity(
                            Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:$packageName"))
                        )
                        result.success("permission")
                        return@setMethodCallHandler
                    }
                    try {
                        val uri = FileProvider.getUriForFile(this, "$packageName.files", File(path))
                        val intent = Intent(Intent.ACTION_VIEW)
                            .setDataAndType(uri, "application/vnd.android.package-archive")
                            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
                        startActivity(intent)
                        result.success("started")
                    } catch (e: Exception) {
                        result.error("install", e.message, null)
                    }
                }
                // Network state for remote builds: a connected network is not proof of internet
                // access, so VALIDATED (Android's own internet check) is reported separately.
                "network" -> {
                    val cm = getSystemService(android.net.ConnectivityManager::class.java)
                    val caps = cm?.activeNetwork?.let { cm.getNetworkCapabilities(it) }
                    result.success(
                        mapOf(
                            "connected" to (caps != null),
                            "validated" to (caps?.hasCapability(android.net.NetworkCapabilities.NET_CAPABILITY_VALIDATED) == true),
                            "wifi" to (caps?.hasTransport(android.net.NetworkCapabilities.TRANSPORT_WIFI) == true),
                            "cellular" to (caps?.hasTransport(android.net.NetworkCapabilities.TRANSPORT_CELLULAR) == true),
                            "ethernet" to (caps?.hasTransport(android.net.NetworkCapabilities.TRANSPORT_ETHERNET) == true),
                        )
                    )
                }
                // Apps cannot switch Wi-Fi or mobile data on themselves: open the system panel.
                "openNetworkSettings" -> {
                    val action = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) Settings.Panel.ACTION_INTERNET_CONNECTIVITY else Settings.ACTION_WIRELESS_SETTINGS
                    startActivity(Intent(action).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }
}
