package ai.nextbillion.navigation.nb_navigation_flutter_example

import android.Manifest
import android.content.pm.PackageManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterFragmentActivity() {
    private val permissionChannelName = "nb_navigation_flutter_example/permissions"
    private val locationRequestCode = 7001
    private var pendingPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "example/offline_regression")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "documents" -> result.success(applicationContext.filesDir.absolutePath)
                    "phase" -> result.success(intent?.getStringExtra("OFFLINE_REGRESSION_PHASE") ?: "")
                    "network" -> {
                        val manager = getSystemService(android.content.Context.CONNECTIVITY_SERVICE) as android.net.ConnectivityManager
                        val capabilities = manager.getNetworkCapabilities(manager.activeNetwork)
                        result.success(mapOf(
                            "connected" to (capabilities != null),
                            "validated" to (capabilities?.hasCapability(android.net.NetworkCapabilities.NET_CAPABILITY_VALIDATED) == true),
                            "wifi" to (capabilities?.hasTransport(android.net.NetworkCapabilities.TRANSPORT_WIFI) == true),
                            "cellular" to (capabilities?.hasTransport(android.net.NetworkCapabilities.TRANSPORT_CELLULAR) == true),
                        ))
                    }
                    "memory" -> result.success(mapOf(
                        "pid" to android.os.Process.myPid(),
                        "pssBytes" to android.os.Debug.getPss() * 1024L,
                    ))
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, permissionChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "requestLocationPermission" -> requestLocationPermission(result)
                    else -> result.notImplemented()
                }
            }
    }

    private fun requestLocationPermission(result: MethodChannel.Result) {
        val hasFineLocationPermission = ContextCompat.checkSelfPermission(
            this,
            Manifest.permission.ACCESS_FINE_LOCATION,
        ) == PackageManager.PERMISSION_GRANTED

        if (hasFineLocationPermission) {
            result.success(true)
            return
        }

        if (pendingPermissionResult != null) {
            result.error(
                "permission_request_in_progress",
                "Location permission request is already in progress.",
                null,
            )
            return
        }

        pendingPermissionResult = result
        ActivityCompat.requestPermissions(
            this,
            arrayOf(Manifest.permission.ACCESS_FINE_LOCATION),
            locationRequestCode,
        )
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != locationRequestCode) {
            return
        }

        val isGranted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        pendingPermissionResult?.success(isGranted)
        pendingPermissionResult = null
    }
}
