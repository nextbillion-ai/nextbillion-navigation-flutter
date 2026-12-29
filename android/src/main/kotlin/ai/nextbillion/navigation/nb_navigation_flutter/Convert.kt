
package ai.nextbillion.navigation.nb_navigation_flutter

import ai.nextbillion.kits.directions.models.DirectionsRoute
import ai.nextbillion.maps.Nextbillion
import ai.nextbillion.maps.location.modes.RenderMode
import ai.nextbillion.navigation.ui.NavLauncherConfig
import ai.nextbillion.navigation.ui.SpeedometerStyle
import android.text.TextUtils
import org.json.JSONObject

/**
 * @author qiuyu
 * @Date 2023/2/23
 **/
object Convert {
    /** SDK null means the fast provider. Keep the public Flutter name on the
     * wire, including cached routes and embedded reroute callbacks. */
    fun routeToJson(route: DirectionsRoute): String {
        val json = JSONObject(route.toJson())
        json.optJSONObject("routeOptions")?.let { options ->
            options.remove("key")
            if (options.isNull("option") || options.optString("option") == "none") {
                options.put("option", "fast")
            }
        }
        return json.toString()
    }

    /** Restore the native provider sentinel before launching a Dart route. */
    fun navigationRoute(json: String): DirectionsRoute {
        // Cached routes and reroute callbacks never need to persist the SDK key.
        val payload = JSONObject(json)
        payload.optJSONObject("routeOptions")?.let { options ->
            if (options.isNull("key")) {
                options.put("key", Nextbillion.getAccessKey())
            }
        }
        // Older caches may contain incomplete toll points. Keep the readable
        // fields and omit invalid coordinates before the SDK's Double adapter.
        payload.optJSONObject("road_info")?.optJSONArray("toll_info")?.let { points ->
            for (i in 0 until points.length()) {
                val point = points.optJSONObject(i) ?: continue
                if (point.optDouble("latitude") !in -90.0..90.0) point.remove("latitude")
                if (point.optDouble("longitude") !in -180.0..180.0) point.remove("longitude")
            }
        }
        val route = DirectionsRoute.fromJson(payload.toString())
        val params = route.routeOptions() ?: return route
        return if (params.option() == "fast" || params.option() == "none") {
            route.toBuilder().routeOptions(params.toBuilder().option(null).build()).build()
        } else route
    }

    // A malformed cache entry must not escape the asynchronous map-ready callback.
    fun launchRoute(value: Any?): DirectionsRoute? {
        if (value !is String || value.isBlank()) return null
        return try {
            navigationRoute(value).takeIf { route ->
                route.distance().isFinite() && route.distance() >= 0 &&
                    route.duration().isFinite() && route.duration() >= 0 &&
                    route.routeOptions() != null && validLine(route.geometry()) &&
                    !route.legs().isNullOrEmpty() && route.legs()!!.all { leg ->
                        !leg.steps().isNullOrEmpty() && leg.steps()!!.all { step ->
                            step.geometry().isNullOrEmpty() || validLine(step.geometry(), 1)
                        }
                    }
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun validLine(line: String?, minimumPoints: Int = 2): Boolean {
        if (line.isNullOrEmpty()) return false
        var groups = 0
        var components = 0
        for (c in line) {
            groups++
            if (c.code !in 63..126 || groups > 6) return false
            if (c.code < 95) {
                groups = 0
                components++
            }
        }
        return groups == 0 && components % 2 == 0 && components / 2 >= minimumPoints
    }

    fun convertLauncherConfig(arguments: Map<*, *>): NavLauncherConfig.Builder? {
        val routesJson = arguments["routes"] as? List<*>
        val singleRouteJson = arguments["route"] as? String
        if (!singleRouteJson.isNullOrEmpty()) {
            val route = launchRoute(singleRouteJson) ?: return null
            val routes = routesJson.orEmpty().mapNotNullTo(mutableListOf()) {
                if (it == singleRouteJson) route else launchRoute(it)
            }
            if (route !in routes) routes.add(0, route)
            val configBuilder = NavLauncherConfig.builder(route)
            configBuilder.routes(routes)

            val themeMode = arguments["themeMode"] as? String
            if (!TextUtils.isEmpty(themeMode)) {
                configBuilder.themeMode(themeMode)
            }

            val locationLayerRenderMode = arguments["locationLayerRenderMode"] as? Int
            if (locationLayerRenderMode != null) {
                val nbMapRenderModes = intArrayOf(RenderMode.NORMAL, RenderMode.COMPASS, RenderMode.GPS)
                configBuilder.locationLayerRenderMode(nbMapRenderModes.getOrNull(locationLayerRenderMode) ?: RenderMode.GPS)
            }

            val shouldSimulateRoute = arguments["shouldSimulateRoute"] as? Boolean
            if (shouldSimulateRoute != null) {
                configBuilder.shouldSimulateRoute(shouldSimulateRoute)
            }

            val wayNameChipEnabled = arguments["wayNameChipEnabled"] as? Boolean
            if (wayNameChipEnabled != null) {
                configBuilder.waynameChipEnabled(wayNameChipEnabled)
            }

            val navigationMapStyle = arguments["navigationMapStyleUrl"] as? String
            if (navigationMapStyle != null) {
                configBuilder.navigationMapStyle(navigationMapStyle)
            }

            val showSpeedometer = arguments["showSpeedometer"] as? Boolean
            configBuilder.showSpeedometer(showSpeedometer ?: true)
            configBuilder.speedometerStyle(
                if (arguments["speedometerStyle"] == "square") SpeedometerStyle.SQUARE
                else SpeedometerStyle.CIRCLE
            )

            val darkModeInTunnel = arguments["darkModeInTunnel"] as? Boolean
            configBuilder.darkModeInTunnel(darkModeInTunnel ?: true)

            val dissolvedRouteLineStyle = arguments["enableDissolvedRouteLine"] as? Boolean
            if (dissolvedRouteLineStyle != null) {
                configBuilder.dissolvedRouteEnabled(dissolvedRouteLineStyle)
            }

            val showArriveDialog = arguments["showArriveDialog"] as? Boolean
            if (showArriveDialog != null) {
                configBuilder.shouldShowArriveDialog(showArriveDialog)
            }

            val enableCustomStyle = arguments["useCustomNavigationStyle"] as? Boolean ?: true
            if (enableCustomStyle) {
                configBuilder?.lightThemeResId(R.style.CustomNavigationViewLight)
                configBuilder?.darkThemeResId(R.style.CustomNavigationViewDark)
            }

//            val maxNavCameraTilt = arguments["maxNavCameraTilt"] as? Float
//            if (maxNavCameraTilt != null) {
//                configBuilder.maxNavCameraTilt(maxNavCameraTilt)
//            }
//
//            val minNavCameraTilt = arguments["minNavCameraTilt"] as? Float
//            if (minNavCameraTilt != null) {
//                configBuilder.minNavCameraTilt(minNavCameraTilt)
//            }
//
//            val maxNavCameraZoom = arguments["maxNavCameraZoom"] as? Float
//            if (maxNavCameraZoom != null) {
//                configBuilder.maxNavCameraZoom(maxNavCameraZoom)
//            }
//
//            val minNavCameraZoom = arguments["minNavCameraZoom"] as? Float
//            if (minNavCameraZoom != null) {
//                configBuilder.minNavCameraZoom(minNavCameraZoom)
//            }
            return configBuilder
        }
        return null
    }
}
