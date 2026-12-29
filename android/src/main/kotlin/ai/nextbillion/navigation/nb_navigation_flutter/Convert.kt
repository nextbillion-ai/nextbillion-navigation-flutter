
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
        val route = DirectionsRoute.fromJson(payload.toString())
        val params = route.routeOptions() ?: return route
        return if (params.option() == "fast" || params.option() == "none") {
            route.toBuilder().routeOptions(params.toBuilder().option(null).build()).build()
        } else route
    }

    fun convertLauncherConfig(arguments: Map<*, *>): NavLauncherConfig.Builder? {
        val routesJson = arguments["routes"] as? List<*>
        val singleRouteJson = arguments["route"] as? String
        if (!singleRouteJson.isNullOrEmpty()) {
            val route = navigationRoute(singleRouteJson)
            val routes: MutableList<DirectionsRoute> = routesJson?.map { json -> navigationRoute(json as String) }
                ?.toMutableList() ?: mutableListOf()
            if (routes.isEmpty()) routes.add(route)
            val configBuilder = NavLauncherConfig.builder(route)
            configBuilder.routes(routes)

            val themeMode = arguments["themeMode"] as? String
            if (!TextUtils.isEmpty(themeMode)) {
                configBuilder.themeMode(themeMode)
            }

            val locationLayerRenderMode = arguments["locationLayerRenderMode"] as? Int
            if (locationLayerRenderMode != null) {
                val nbMapRenderModes = intArrayOf(RenderMode.NORMAL, RenderMode.COMPASS, RenderMode.GPS)
                configBuilder.locationLayerRenderMode(nbMapRenderModes[locationLayerRenderMode])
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
