package ai.nextbillion.navigation.nb_navigation_flutter_example

import ai.nextbillion.kits.directions.models.DirectionsRoute
import ai.nextbillion.navigation.core.offline.NBNavigationTaskCallback
import ai.nextbillion.navigation.core.offline.OfflineRegionListResult
import ai.nextbillion.navigation.core.offline.region.OfflineCountyQueryOptions
import ai.nextbillion.kits.geojson.utils.PolylineUtils
import ai.nextbillion.navigation.core.offline.RouteMode
import ai.nextbillion.navigation.core.offline.RoutingConfig
import ai.nextbillion.navigation.core.routefetcher.NextbillionRoutingCallback
import ai.nextbillion.kits.directions.models.RouteRequestParams
import ai.nextbillion.navigation.ui.NBNavigation
import ai.nextbillion.navigation.core.offroute.NbLogger
import ai.nextbillion.navigation.developer.DeveloperOptionsActivity
import ai.nextbillion.navigation.developer.NavigationStyleActivity
import ai.nextbillion.navigation.developer.RouteLineStyleActivity
import android.content.Intent
import android.Manifest
import android.content.pm.PackageManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterFragmentActivity() {
    private val permissionChannelName = "nb_navigation_flutter_example/permissions"
    private var restoreLogging = false
    private val locationRequestCode = 7001
    private var pendingPermissionResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "example/navigation_settings")
            .setMethodCallHandler { call, result ->
                if (call.method == "startLog") {
                    NbLogger.initialize(applicationContext)
                    val logger = NbLogger.getInstance()
                    val available = !logger.isCSVLogging()
                    if (available) {
                        restoreLogging = !logger.isLoggingEnabled()
                        if (restoreLogging) logger.enableLogging()
                        logger.startCSVSession()
                    }
                    result.success(available)
                    return@setMethodCallHandler
                }
                if (call.method == "stopLog") {
                    val logger = NbLogger.getInstance()
                    logger.stopCSVSession()
                    if (restoreLogging) logger.disableLogging()
                    result.success(null)
                    return@setMethodCallHandler
                }
                val screen = when (call.method) {
                    "developer" -> DeveloperOptionsActivity::class.java
                    "routeLine" -> RouteLineStyleActivity::class.java
                    "navigationView" -> NavigationStyleActivity::class.java
                    else -> return@setMethodCallHandler result.notImplemented()
                }
                startActivity(Intent(this, screen))
                result.success(null)
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "example/offline_discovery")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "offline/regionsAround", "offline/regionsAlongRoute" -> discoverOfflineRegions(call, result)
                    else -> result.notImplemented()
                }
            }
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

    private fun discoverOfflineRegions(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        val country = call.argument<String>("country")
        if (country.isNullOrBlank()) {
            result.error("INVALID_ARGUMENTS", "Select a country first.", null)
            return
        }
        val options = OfflineCountyQueryOptions(supportedCountries = listOf(country))
        fun callback(coordinates: List<List<Double>> = emptyList()) = object : NBNavigationTaskCallback<OfflineRegionListResult> {
            override fun onSuccess(value: OfflineRegionListResult?) {
                val rows = value?.regionRows.orEmpty().map { row ->
                    mapOf(
                        "regionId" to row.regionId,
                        "name" to row.displayName,
                        "routingSizeBytes" to row.routeSizeBytes,
                        "mapSizeBytes" to row.mapSizeBytes
                    )
                }
                runOnUiThread { result.success(mapOf("regions" to rows, "coordinates" to coordinates)) }
            }

            override fun onError(error: Throwable) {
                runOnUiThread { result.error("REGION_DISCOVERY_FAILED", error.message, null) }
            }
        }
        try {
            if (call.method == "offline/regionsAlongRoute") {
                val params = RouteRequestParams.fromJson(requireNotNull(call.argument<String>("request")))
                // Match the Flutter SDK bridge: Android uses null for the fast provider.
                val request = if (params.option() == "fast") params.toBuilder().option(null).build() else params
                NBNavigation.fetchRoute(request, RoutingConfig(RouteMode.ONLINE_ONLY), object : NextbillionRoutingCallback {
                    override fun onRoutingReady(routes: List<DirectionsRoute>) {
                        val route = routes.firstOrNull()
                        val geometry = route?.geometry()
                        if (route == null || geometry.isNullOrEmpty()) {
                            runOnUiThread { result.error("NO_ROUTE", "No route was found.", null) }
                            return
                        }
                        try {
                            val coordinates = PolylineUtils.decode(geometry, 6).map { listOf(it.latitude(), it.longitude()) }
                            NBNavigation.getCountiesAlongRoute(route, options, null, callback(coordinates))
                        } catch (error: Exception) {
                            onRoutingError(error)
                        }
                    }

                    override fun onRoutingError(error: Throwable) {
                        runOnUiThread { result.error("REGION_DISCOVERY_FAILED", error.message, null) }
                    }
                })
            } else {
                val latitude = requireNotNull(call.argument<Double>("latitude"))
                val longitude = requireNotNull(call.argument<Double>("longitude"))
                val radius = requireNotNull(call.argument<Double>("radiusMeters"))
                NBNavigation.getCountiesInRadius(latitude, longitude, radius, options, null, callback())
            }
        } catch (error: Exception) {
            result.error("REGION_DISCOVERY_FAILED", error.message, null)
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
