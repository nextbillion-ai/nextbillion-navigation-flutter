package ai.nextbillion.navigation.nb_navigation_flutter

import ai.nextbillion.navigation.ui.NBNavigation
import ai.nextbillion.navigation.core.offline.NavigationException
import ai.nextbillion.navigation.core.routefetcher.OfflineEmissionClassException
import ai.nextbillion.navigation.core.routefetcher.NavigationRouteException
import ai.nextbillion.maps.exceptions.NbmapConfigurationException
import org.json.JSONObject
import retrofit2.HttpException
import java.net.UnknownHostException
import java.net.SocketTimeoutException
import java.io.InterruptedIOException
import java.util.Collections
import java.util.IdentityHashMap

internal object RouteBridgeError {
    fun response(error: Throwable): Map<String, Any?> {
        val native = NBNavigation.toNavigationError(error)
        var code = if (native.code.name == "UNKNOWN") "EXECUTION_FAILED" else native.code.name
        var message = native.message
        var status: Int? = null
        var engineCode: String? = null
        var routingFailure: String? = null
        val seen = Collections.newSetFromMap(IdentityHashMap<Throwable, Boolean>())
        var cause: Throwable? = error
        while (cause != null && seen.add(cause)) {
            when (cause) {
                is NavigationException.RouteNotPossibleUnderRestrictions -> {
                    routingFailure = "ROUTE_NOT_POSSIBLE_UNDER_RESTRICTIONS"
                }
                is OfflineEmissionClassException -> routingFailure = "OFFLINE_EMISSION_CLASS"
                is NavigationException.DataVersionMismatch -> routingFailure = "OFFLINE_DATA_VERSION_MISMATCH"
            }
            if (cause is NbmapConfigurationException) {
                code = "ENGINE_NOT_INITIALIZED"
                message = "Initialize the NextBillion account first"
            }
            if (cause is HttpException) status = cause.code()
            if (cause is NavigationRouteException) {
                status = cause.statusCode().takeIf { it in 400..599 }
                message = cause.message ?: message
            }
            if (cause is UnknownHostException) code = "NETWORK_UNAVAILABLE"
            if (cause is SocketTimeoutException) code = "TIMEOUT"
            else if (cause is InterruptedIOException) code = "INTERRUPTED"
            val body = runCatching { JSONObject(cause.message ?: "") }.getOrNull()
            body?.optJSONObject("error")?.let { failure ->
                engineCode = failure.optString("code").takeIf { it.isNotBlank() }
                message = failure.optString("message").takeIf { it.isNotBlank() } ?: message
                code = when (engineCode) {
                    "engineNotInitialized" -> "ENGINE_NOT_INITIALIZED"
                    "dataNotReady" -> "OFFLINE_DATA_NOT_READY"
                    "dataVersionMismatch" -> "OFFLINE_DATA_VERSION_MISMATCH"
                    "invalidConfig", "invalidRequest" -> "INVALID_ARGUMENT"
                    "timeout" -> "TIMEOUT"
                    "interrupted" -> "INTERRUPTED"
                    "executionFailed" -> "EXECUTION_FAILED"
                    else -> code
                }
            }
            val bodyStatus = body?.optInt("status", -1) ?: -1
            if (bodyStatus in 400..599) {
                status = bodyStatus
                message = body?.optString("msg", message) ?: message
            }
            // SDK 3.1.2 exposes HTTP failures through this fixed envelope,
            // rather than an HttpException. It discards the response body.
            val legacy = Regex("^Request failed with code:(\\d{3}) message:(.*?) body:(.*)$", RegexOption.DOT_MATCHES_ALL)
                .matchEntire(cause.message ?: "")
            val legacyStatus = legacy?.groupValues?.get(1)?.toIntOrNull()
            if (legacyStatus != null && legacyStatus in 400..599) {
                status = legacyStatus
                val reason = legacy.groupValues[2].trim()
                val payload = runCatching { JSONObject(legacy.groupValues[3]) }.getOrNull()
                message = payload?.optString("msg")?.takeIf { it.isNotBlank() }
                    ?: reason.takeIf { it.isNotBlank() } ?: "Route request failed (HTTP $status)"
            }
            cause = cause.cause
        }
        if (routingFailure != null) {
            code = routingFailure
            status = null
        } else if (status != null && status in 400..599) code = "HTTP_ERROR"
        return mapOf("message" to message, "errorCode" to (status ?: numericCode(code)),
            "errorDetails" to mapOf("code" to code, "nativeCode" to native.code.name,
                "nativeEngineCode" to engineCode,
                "nativeMessage" to native.message,
                "nativeRecoverable" to native.recoverable,
                "recoverable" to if (status != null) status >= 500 else code in setOf("NETWORK_UNAVAILABLE", "TIMEOUT", "INTERRUPTED", "OFFLINE_DATA_NOT_READY"),
                "causeCode" to native.causeCode,
                "restrictionViolations" to NavigationRouteException.findRestrictionViolations(error).map {
                    mapOf("type" to it.type(), "limit" to it.limit(), "vehicle_value" to it.vehicleValue(),
                        "names" to it.names(), "geometry" to it.geometry(), "offset" to it.offset(),
                        "length" to it.length(), "hazmat_type" to it.hazmatType())
                }))
    }

    private fun numericCode(code: String): Int = when (code) {
        "ENGINE_NOT_INITIALIZED" -> -1001
        "OFFLINE_DATA_NOT_READY" -> -1002
        "OFFLINE_DATA_VERSION_MISMATCH" -> -1003
        "INVALID_ARGUMENT" -> -1004
        "TIMEOUT" -> -1005
        "INTERRUPTED" -> -1006
        "NETWORK_UNAVAILABLE" -> -1007
        else -> -1
    }
}
