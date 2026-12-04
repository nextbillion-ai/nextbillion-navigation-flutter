package ai.nextbillion.navigation.nb_navigation_flutter

import ai.nextbillion.kits.directions.models.RouteRequestParams
import ai.nextbillion.kits.geojson.Point
import ai.nextbillion.kits.turf.TurfConstants
import ai.nextbillion.kits.turf.TurfMeasurement
import ai.nextbillion.kits.turf.TurfMisc
import ai.nextbillion.navigation.ui.NBNavigation
import ai.nextbillion.navigation.core.offline.RouteSource
import ai.nextbillion.kits.directions.models.DirectionsRoute
import android.os.Handler
import android.os.Looper
import java.util.concurrent.atomic.AtomicBoolean
import ai.nextbillion.navigation.core.utils.time.TimeFormatter
import ai.nextbillion.navigation.ui.event.NextBillionNavigation
import ai.nextbillion.navigation.ui.route.DefaultWayPointStyle
import ai.nextbillion.navigation.ui.view.DurationSymbol
import android.app.Activity
import android.graphics.Bitmap
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.ByteArrayOutputStream


/**
 * @author qiuyu
 * @Date 2023/3/7
 **/
class RouteFetcherHandler(methodChannel: MethodChannel?) : MethodChannelHandler() {
    @Volatile private var closed = false
    init {
        this.methodChannel = methodChannel
    }
    override fun handleMethodCallResult(
        activity: Activity?,
        call: MethodCall?,
        result: MethodChannel.Result?,
    ) {
        super.handleMethodCallResult(activity, call, result)
        if (closed) return
        if (call == null || result == null) return
        if (call.method == MethodID.NAVIGATION_FETCH_ROUTE) {
            fetchRoute(call, result)
            return
        }
        if (activity == null) {
            result.error("NO_ACTIVITY", "A foreground Activity is required", null)
            return
        }

        when (call.method) {
            MethodID.NAVIGATION_FETCH_ROUTE -> {
                fetchRoute(call, result)
            }
            MethodID.NAVIGATION_FIND_SELECTED_ROUTE -> {
                findSelectedRouteIndex(call, result)
            }
            MethodID.NAVIGATION_GET_FORMATTED_ROUTE_DURATION -> {
                val arguments = call.arguments as? Map<*, *>
                val duration = arguments?.get("duration") as? Double
                var formatDuration = ""
                if (duration != null) {
                    formatDuration = TimeFormatter.formatTimeRemaining(activity, duration).toString()
                }
                result.success(formatDuration)
            }
            MethodID.NAVIGATION_CAPTURE_ROUTE_DURATION_SYMBOL -> {
                val arguments = call.arguments as? Map<*, *>
                val duration = arguments?.get("duration") as? Double
                val isPrimaryRoute = arguments?.get("isPrimaryRoute") as Boolean
                val durationSymbol = DurationSymbol(activity)
                durationSymbol.setDurationText(duration, false)
                durationSymbol.setPrimaryStatus(isPrimaryRoute)
                val bitmapSymbol = durationSymbol.shareContentShootByViewCache
                val stream = ByteArrayOutputStream()
                bitmapSymbol.compress(Bitmap.CompressFormat.PNG, 100, stream)
                val imageBytes = stream.toByteArray()
                result.success(imageBytes)
            }
            MethodID.NAVIGATION_CAPTURE_ROUTE_WAY_POINTS -> {
                val arguments = call.arguments as? Map<*, *>
                val waypointIndex = arguments?.get("waypointIndex") as Int
                var wayPointStyle = NextBillionNavigation.getInstance().wayPointStyle
                if (wayPointStyle == null) {
                    wayPointStyle = DefaultWayPointStyle()
                }
                val waypointBitmap = wayPointStyle.createWayPointBitmap(waypointIndex)

                val stream = ByteArrayOutputStream()
                waypointBitmap.compress(Bitmap.CompressFormat.PNG, 100, stream)
                val imageBytes = stream.toByteArray()
                result.success(imageBytes)
            }
        }
    }

    private fun findSelectedRouteIndex(call: MethodCall, result: MethodChannel.Result) {
        fun point(value: Any?): Point? {
            val pair = value as? List<*> ?: return null
            if (pair.size < 2) return null
            val latitude = (pair[0] as? Number)?.toDouble() ?: return null
            val longitude = (pair[1] as? Number)?.toDouble() ?: return null
            if (!latitude.isFinite() || !longitude.isFinite() || latitude !in -90.0..90.0 || longitude !in -180.0..180.0) return null
            return Point.fromLngLat(longitude, latitude)
        }
        val data = call.arguments as? Map<*, *>
        val clickedPoint = point(data?.get("clickPoint"))
        val coordinates = data?.get("coordinates") as? List<*>
        if (clickedPoint == null || coordinates == null) {
            result.error("INVALID_ARGUMENT", "Invalid route selection coordinates", null)
            return
        }
        val routeDistancesAwayFromClick = HashMap<Double, Int>()

        for (index in coordinates.indices) {
            val coords = coordinates[index] as? List<*>
            if (coords == null) {
                result.error("INVALID_ARGUMENT", "Invalid route selection coordinates", null)
                return
            }
            val points = arrayListOf<Point>()
            for (coord in coords) {
                val value = point(coord)
                if (value == null) {
                    result.error("INVALID_ARGUMENT", "Invalid route selection coordinates", null)
                    return
                }
                points.add(value)
            }
            if (points.size < 2) continue
            val pointOnLine = findPointOnLine(clickedPoint, points)
            pointOnLine?.let {
                val distance = TurfMeasurement.distance(clickedPoint, pointOnLine, TurfConstants.UNIT_METERS)
                routeDistancesAwayFromClick.put(distance, index)
            }
        }

        val distancesAwayFromClick: List<Double> = routeDistancesAwayFromClick.keys.sorted()
        if (distancesAwayFromClick.isNotEmpty()) {
            val routeIndex = routeDistancesAwayFromClick[distancesAwayFromClick[0]]
            result.success(routeIndex)
        } else { result.success(null) }
    }

    private fun findPointOnLine(clickPoint: Point, points: List<Point>): Point? {
        val feature = TurfMisc.nearestPointOnLine(clickPoint, points)
        return feature.geometry() as Point?
    }

    private fun fetchRoute(call: MethodCall, result: MethodChannel.Result) {
        val replied = AtomicBoolean(false)
        val main = Handler(Looper.getMainLooper())
        fun complete(value: Any) {
            main.post { if (!closed && replied.compareAndSet(false, true)) result.success(value) }
        }
        try {
            val data = call.arguments as? String
            require(!data.isNullOrEmpty()) { "Route parameters must be JSON" }
            NBNavigation.fetchRoute(prepareRouteRequest(data), object : NBNavigation.SourceAwareRoutingCallback {
                override fun onRoutingReady(routes: MutableList<DirectionsRoute>, source: RouteSource) {
                    if (routes.isEmpty()) {
                        complete(mapOf("message" to "No routes returned", "errorCode" to -1,
                            "errorDetails" to mapOf("code" to "NO_ROUTES")))
                        return
                    }
                    complete(mapOf("routeResult" to routes.map { Convert.routeToJson(it) },
                        "routeSource" to if (source == RouteSource.Offline) "offline" else "online"))
                }
                override fun onRoutingError(error: Throwable) {
                    complete(RouteBridgeError.response(error))
                }
            })
        } catch (error: Exception) {
            complete(RouteBridgeError.response(error))
        }
    }

    override fun deInit() {
        closed = true
        activity = null
        methodChannel = null
    }

    companion object {
        internal fun prepareRouteRequest(data: String): RouteRequestParams {
            try {
                require(data.isNotBlank()) { "Route parameters must be JSON" }
                val json = JSONObject(data)
                if (json.has("truckAxleCount") && !json.isNull("truckAxleCount")) {
                    val count = json.get("truckAxleCount")
                    require(count is Number && count.toDouble().isFinite() &&
                        count.toDouble() == count.toInt().toDouble()) { "truckAxleCount must be a 32-bit integer" }
                }
                if (json.has("honorRestrictions") && !json.isNull("honorRestrictions")) {
                    require(json.get("honorRestrictions") is Boolean) { "honorRestrictions must be a boolean" }
                }
                if (json.has("emissionClasses") && !json.isNull("emissionClasses")) {
                    val classes = json.getJSONArray("emissionClasses")
                    require((0 until classes.length()).all { classes.get(it) is String }) {
                        "emissionClasses entries must be strings"
                    }
                }
                val params = RouteRequestParams.fromJson(data)
                val builder = params.toBuilder()
                if (params.option() == "fast" || params.option() == "none") builder.option(null)
                if (json.has("roadInfo") && !json.isNull("roadInfo")) {
                    val roads = json.getJSONArray("roadInfo")
                    builder.roadInfo((0 until roads.length()).map {
                        val value = roads.get(it)
                        require(value is String) { "roadInfo entries must be strings" }
                        value
                    })
                }
                return builder.build()
            } catch (error: Exception) {
                throw IllegalArgumentException("Invalid route parameters", error)
            }
        }
    }
}
