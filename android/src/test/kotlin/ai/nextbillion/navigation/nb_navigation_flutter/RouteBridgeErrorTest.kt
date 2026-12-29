package ai.nextbillion.navigation.nb_navigation_flutter

import android.os.Handler
import android.os.Looper
import ai.nextbillion.maps.Nextbillion
import ai.nextbillion.maps.exceptions.NbmapConfigurationException
import ai.nextbillion.navigation.ui.SpeedometerStyle
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.Implementation
import org.robolectric.annotation.Implements
import java.time.Duration
import java.net.UnknownHostException
import java.net.SocketTimeoutException
import ai.nextbillion.kits.directions.models.DirectionsRoute
import org.json.JSONObject
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.ResponseBody.Companion.toResponseBody

@RunWith(RobolectricTestRunner::class)
@Config(manifest = Config.NONE, sdk = [28], shadows = [RouteRequestAccountShadow::class])
class RouteBridgeErrorTest {
    private fun launchJson(): String {
        val params = RouteFetcherHandler.prepareRouteRequest(
            """{"origin":[-120.2,38.5],"destination":[-120.95,40.7],"geometry":"polyline"}"""
        )
        val route = DirectionsRoute.builder().distance(1000.0).duration(100.0)
            .routeOptions(params).geometry("_p~iF~ps|U_ulLnnqC").build()
        return JSONObject(Convert.routeToJson(route)).put("legs", org.json.JSONArray("""
            [{"distance":{"value":1000},"duration":{"value":100},"steps":[
              {"distance":{"value":1000},"duration":{"value":100},
               "geometry":"_p~iF~ps|U_ulLnnqC",
               "maneuver":{"maneuver_type":"depart","coordinate":{"latitude":38.5,"longitude":-120.2}}}
            ]}]
        """)).toString()
    }

    @Test fun malformedAlternativesDoNotBlockTheSelectedRoute() {
        val good = launchJson()
        val broken = JSONObject(good).put("distance", JSONObject.NULL).toString()
        assertNull(Convert.convertLauncherConfig(mapOf("route" to broken, "routes" to listOf(good))))
        assertNull(Convert.launchRoute(JSONObject(good).put("geometry", "_").toString()))
        assertNull(Convert.launchRoute(JSONObject(good).put("legs", org.json.JSONArray()).toString()))
        val config = Convert.convertLauncherConfig(mapOf(
            "route" to good, "routes" to listOf(1, null, broken, "bad json", good),
            "locationLayerRenderMode" to 9
        ))!!.build()
        assertEquals(1, config.routes().size)
        assertEquals(ai.nextbillion.maps.location.modes.RenderMode.GPS, config.locationLayerRenderMode())
    }

    @Test fun cachedTollCoordinatesAreCheckedBeforeSdkParsing() {
        val raw = JSONObject(launchJson()).put("road_info", JSONObject(
            """{"toll_info":[{"latitude":"oops","longitude":0,"name":"Gate"}]}"""
        ))
        val toll = Convert.launchRoute(raw.toString())!!.roadInfo()!!.tollInfo()!!.single()
        assertNull(toll.latitude())
        assertEquals(0.0, toll.longitude()!!, 0.0)
        assertEquals("Gate", toll.name())
    }

    @Test fun speedometerStyleIsIndependentOfVisibilityAndDefaultsToCircle() {
        val route = launchJson()
        fun launch(vararg options: Pair<String, Any>) = Convert.convertLauncherConfig(
            mapOf("route" to route, *options)
        )!!.build()

        assertEquals(SpeedometerStyle.CIRCLE, launch().speedometerStyle())
        assertEquals(SpeedometerStyle.CIRCLE, launch("speedometerStyle" to "circle").speedometerStyle())
        assertEquals(SpeedometerStyle.CIRCLE, launch("speedometerStyle" to "future").speedometerStyle())
        val config = launch("speedometerStyle" to "square", "showSpeedometer" to false)
        assertEquals(SpeedometerStyle.SQUARE, config.speedometerStyle())
        assertFalse(config.showSpeedometer())
    }

    @Test fun offlinePrecisionSurvivesCachedRelaunchWithoutChangingRequestGeometry() {
        val params = RouteFetcherHandler.prepareRouteRequest(
            """{"origin":[-120.2,38.5],"destination":[-120.95,40.7],"geometry":"polyline"}"""
        )
        val offline = DirectionsRoute.builder().distance(1000.0).duration(100.0)
            .routeOptions(params).geometry("_izlhA~rlgdF_{geC~ywl@").geometryPrecision(6).build()
        val encoded = Convert.routeToJson(offline)
        assertEquals(6, JSONObject(encoded).getInt("geometry_precision"))
        assertFalse(JSONObject(encoded).getJSONObject("routeOptions").has("key"))
        assertEquals(Nextbillion.getAccessKey(), Convert.navigationRoute(encoded).routeOptions()!!.key())
        val restored = Convert.navigationRoute(encoded)
        assertEquals("polyline", restored.routeOptions()!!.geometry())
        assertEquals(6, restored.precision())
        assertEquals(offline.geometry(), restored.geometry())
    }

    @Test fun newRoutingFieldsSurvivePublishedSdkModelsAndCachedRoutes() {
        val params = RouteFetcherHandler.prepareRouteRequest("""{"origin":[-77.1,38.8],"destination":[-77.2,38.9],"option":"flexible","mode":"truck","truckAxleCount":6,"emissionClasses":["euro5","euro6"],"honorRestrictions":true,"hazmatType":["gas","flammable_liquid","toxic"],"roadInfo":["toll_distance","toll_cost","toll_info"]}""")
        assertEquals(6, params.truckAxleCount())
        assertEquals(listOf("euro5", "euro6"), params.emissionClasses())
        assertEquals(true, params.honorRestrictions())
        assertEquals(listOf("gas", "flammable_liquid", "toxic"), params.hazmatType())
        val route = DirectionsRoute.builder().distance(1.0).duration(2.0).routeOptions(params).build()
        val restored = Convert.navigationRoute(Convert.routeToJson(route)).routeOptions()!!
        assertEquals(params.truckAxleCount(), restored.truckAxleCount())
        assertEquals(params.honorRestrictions(), restored.honorRestrictions())
        assertEquals(params.emissionClasses(), restored.emissionClasses())
        assertEquals(params.roadInfo(), restored.roadInfo())
    }

    @Test fun sdk33OptionsAndEventsSurviveRelaunch() {
        val params = RouteFetcherHandler.prepareRouteRequest("""
            {"origin":[-77.1,38.8],"destination":[-77.2,38.9],"option":"flexible",
             "mode":"truck","fuelType":"lng","tunnelRestrictionCode":"B|D","alternatives":true,
             "altCount":null,"roadInfo":["hazard","fixed_speed_camera","toll"]}
        """.trimIndent())
        assertEquals(3, params.altCount())
        assertEquals("lng", params.fuelType())
        assertEquals("B|D", params.tunnelRestrictionCode()!!.code)
        val route = DirectionsRoute.builder().distance(1.0).duration(2.0).routeOptions(params).build()
        val raw = JSONObject(Convert.routeToJson(route))
        raw.put("road_info", JSONObject("""{"hazard":[{"offset":0,"latitude":38.8,"longitude":-77.1,"value":"curve"}],
            "fixed_speed_camera":[],"toll":[{"offset":0,"length":2,"value":"hgv"}]}"""))
        val restored = Convert.navigationRoute(raw.toString())
        assertEquals(params.fuelType(), restored.routeOptions()!!.fuelType())
        assertEquals(params.tunnelRestrictionCode(), restored.routeOptions()!!.tunnelRestrictionCode())
        assertEquals(params.roadInfo(), restored.routeOptions()!!.roadInfo())
        val info = JSONObject(Convert.routeToJson(restored)).getJSONObject("road_info")
        assertEquals("hgv", info.getJSONArray("toll").getJSONObject(0).getString("value"))
        assertEquals("curve", info.getJSONArray("hazard").getJSONObject(0).getString("value"))
        assertEquals(0, info.getJSONArray("fixed_speed_camera").length())
    }

    @Test fun offlineFailuresKeepBusinessCodes() {
        // The published AAR exposes this constructor to Java but not in its Kotlin metadata.
        val failure = ai.nextbillion.navigation.core.offline.NavigationException.RouteNotPossibleUnderRestrictions::class.java
            .getConstructor(String::class.java, String::class.java, Int::class.javaPrimitiveType)
            .newInstance("no valid path", null, 174)
        val details = RouteBridgeError.response(RuntimeException(failure))["errorDetails"] as Map<*, *>
        assertEquals("ROUTE_NOT_POSSIBLE_UNDER_RESTRICTIONS", details["code"])
        assertEquals(false, details["recoverable"])
        val emission = ai.nextbillion.navigation.core.routefetcher.OfflineEmissionClassException()
        assertEquals("OFFLINE_EMISSION_CLASS", (RouteBridgeError.response(emission)["errorDetails"] as Map<*, *>)["code"])
    }

    @Test fun arrivalApproachesKeepTheirOrderAcrossTheBridgeAndCache() {
        val params = RouteFetcherHandler.prepareRouteRequest("""
            {"origin":[-77.1,38.8],"destination":[-77.2,38.9],
             "waypoints":[[-77.12,38.82],[-77.14,38.84]],
             "approaches":["curb","unrestricted","curb"]}
        """.trimIndent())
        val expected = listOf("curb", "unrestricted", "curb")
        assertEquals(expected, params.approaches())
        val route = DirectionsRoute.builder().distance(1.0).duration(2.0).routeOptions(params).build()
        val restored = Convert.navigationRoute(Convert.routeToJson(route))
        assertEquals(expected, restored.routeOptions()!!.approaches())
    }

    @Test fun newHttpExceptionPreservesStatusMessageAndRestrictionDetails() {
        val body = """{"msg":"Restricted road","restriction_violations":[{"type":"height","limit":0,"vehicle_value":4.5,"offset":0}]}"""
            .toResponseBody("application/json".toMediaType())
        val response = retrofit2.Response.error<ai.nextbillion.kits.directions.models.DirectionsResponse>(422, body)
        val error = ai.nextbillion.navigation.core.routefetcher.NavigationRouteException.fromResponse(response)
        val mapped = RouteBridgeError.response(RuntimeException("wrapped", error))
        assertEquals(422, mapped["errorCode"])
        assertEquals("Restricted road", mapped["message"])
        val details = mapped["errorDetails"] as Map<*, *>
        val violation = (details["restrictionViolations"] as List<*>).single() as Map<*, *>
        assertEquals(0.0, violation["limit"])
        assertEquals(0, violation["offset"])
        assertNull(violation["geometry"])
    }
    @Test fun serverStatusAndMessageSurviveMapping() {
        for (status in listOf(400, 401, 403, 422, 500)) {
            val value = RouteBridgeError.response(RuntimeException("{\"status\":$status,\"msg\":\"Denied\"}"))
            assertEquals(status, value["errorCode"])
            assertEquals("Denied", value["message"])
            assertEquals("HTTP_ERROR", (value["errorDetails"] as Map<*, *>)["code"])
        }
    }
    @Test fun invalidArgumentsTimeoutAndNetworkUseCommonCodes() {
        assertEquals(-1004, RouteBridgeError.response(IllegalArgumentException("bad params"))["errorCode"])
        assertEquals(-1005, RouteBridgeError.response(SocketTimeoutException())["errorCode"])
        assertEquals(-1007, RouteBridgeError.response(UnknownHostException())["errorCode"])
    }
    @Test fun publishedSdkHttpEnvelopeRetainsStatusEvenWithoutBody() {
        val value = RouteBridgeError.response(Exception("Request failed with code:401 message: body:null"))
        assertEquals(401, value["errorCode"])
        assertEquals("HTTP_ERROR", (value["errorDetails"] as Map<*, *>)["code"])
        assertFalse((value["errorDetails"] as Map<*, *>)["recoverable"] as Boolean)
    }
    @Test fun publishedNativeEngineEnvelopeKeepsCodeAndReadableMessage() {
        val value = RouteBridgeError.response(RuntimeException("""{"error":{"code":"dataNotReady","message":"Missing tiles","details":{}}}"""))
        assertEquals(-1002, value["errorCode"])
        assertEquals("Missing tiles", value["message"])
        assertEquals("dataNotReady", (value["errorDetails"] as Map<*, *>)["nativeEngineCode"])
    }
    @Test fun missingAccountIsAnInitializationFailureEvenInsideParserError() {
        assertEquals(-1001, RouteBridgeError.response(IllegalArgumentException("Invalid route parameters", NbmapConfigurationException()))["errorCode"])
    }
    @Test fun fastOptionAndRoadInfoUseNativeRequestContract() {
        val json = """{"origin":[-77.1712,38.8822],"destination":[-77.156,38.886],"option":"fast","roadInfo":["max_speed","truck_route"]}"""
        val params = RouteFetcherHandler.prepareRouteRequest(json)
        assertNull(params.option())
        assertEquals(listOf("max_speed", "truck_route"), params.roadInfo())
        for (bad in listOf("", "not JSON", json.replace("[\"max_speed\",\"truck_route\"]", "42"))) {
            try { RouteFetcherHandler.prepareRouteRequest(bad); fail("Invalid parameters accepted") }
            catch (error: IllegalArgumentException) { assertEquals(-1004, RouteBridgeError.response(error)["errorCode"]) }
        }
    }
    @Test fun optionalRoadInfoAcceptsNullMissingAndEmptyButRejectsWrongTypes() {
        val base = """{"origin":[-77.1,38.8],"destination":[-77.2,38.9],"option":"flexible"}"""
        assertNotNull(RouteFetcherHandler.prepareRouteRequest(base))
        for (value in listOf("null", "[]", "[\"max_speed\"]")) {
            assertNotNull(RouteFetcherHandler.prepareRouteRequest(base.dropLast(1) + ",\"roadInfo\":$value}"))
        }
        for (value in listOf("42", "true", "\"max_speed\"", "[42]", "[null]", "[true]")) {
            try {
                RouteFetcherHandler.prepareRouteRequest(base.dropLast(1) + ",\"roadInfo\":$value}")
                fail("Invalid roadInfo accepted: $value")
            } catch (error: IllegalArgumentException) {
                assertEquals(-1004, RouteBridgeError.response(error)["errorCode"])
            }
        }
    }
    @Test fun fastAndFlexibleOptionsSurviveSerializationCachingAndNativeRelaunch() {
        for (option in listOf("fast", "none", "flexible")) {
            val params = RouteFetcherHandler.prepareRouteRequest("""{"origin":[-77.1,38.8],"destination":[-77.2,38.9],"option":"$option"}""")
            val route = DirectionsRoute.builder().distance(1.0).duration(1.0).routeOptions(params).build()
            val encoded = Convert.routeToJson(route)
            val expected = if (option == "flexible") "flexible" else "fast"
            assertEquals(expected, JSONObject(encoded).getJSONObject("routeOptions").getString("option"))
            val restored = Convert.navigationRoute(encoded)
            assertEquals(if (expected == "fast") null else "flexible", restored.routeOptions()!!.option())
            assertEquals(encoded, Convert.routeToJson(restored))
        }
    }
    @Test fun completedDiagnosticReadsReturnImmediatelyOnlyOnce() {
        var replies = 0
        val gate = FailureProbeGate(Handler(Looper.getMainLooper())) { replies++ }
        gate.start()
        gate.progressComplete()
        assertEquals(0, replies)
        gate.installedComplete()
        assertEquals(1, replies)
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofSeconds(2))
        gate.installedComplete()
        assertEquals(1, replies)
    }
    @Test fun missingDiagnosticReadIsBoundedAndDetachCancelsReply() {
        var replies = 0
        val gate = FailureProbeGate(Handler(Looper.getMainLooper())) { replies++ }
        gate.start()
        gate.progressComplete()
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(1499))
        assertEquals(0, replies)
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(1))
        assertEquals(1, replies)
        val detached = FailureProbeGate(Handler(Looper.getMainLooper())) { replies++ }
        detached.start(); detached.close()
        detached.progressComplete(); detached.installedComplete()
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofSeconds(2))
        assertEquals(1, replies)
    }
}

/** Only supplies the account default needed by the SDK JSON builder. Route
 * parsing, SDK models, error mapping and production transformations are real. */
@Implements(Nextbillion::class, isInAndroidSdk = false)
class RouteRequestAccountShadow {
    companion object {
        @JvmStatic @Implementation fun getAccessKey(): String = "unit-test-account"
        @JvmStatic @Implementation fun getBaseUri(): String = "https://api.nextbillion.io"
    }
}
