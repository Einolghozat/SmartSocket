package com.smartsocket.smart_socket

import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val requestCode = 8266
    private val localPermission = "android.permission.ACCESS_LOCAL_NETWORK"
    private var waiting: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "smart_socket/local_network")
            .setMethodCallHandler { call, result ->
                if (call.method != "ensurePermission") {
                    result.notImplemented()
                } else if (Build.VERSION.SDK_INT < 37 ||
                    applicationInfo.targetSdkVersion < 37 ||
                    checkSelfPermission(localPermission) == PackageManager.PERMISSION_GRANTED) {
                    result.success(true)
                } else if (waiting != null) {
                    result.error("busy", "A permission request is already in progress.", null)
                } else {
                    waiting = result
                    requestPermissions(arrayOf(localPermission), requestCode)
                }
            }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int, permissions: Array<out String>, grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == this.requestCode) {
            waiting?.success(grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED)
            waiting = null
        }
    }
}

