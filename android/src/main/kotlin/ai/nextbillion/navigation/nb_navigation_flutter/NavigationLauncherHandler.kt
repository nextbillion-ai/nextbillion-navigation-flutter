package ai.nextbillion.navigation.nb_navigation_flutter

import ai.nextbillion.navigation.core.navigation.NavigationResultEventDispatcher
import ai.nextbillion.navigation.core.navigation.NavigationResultListener
import ai.nextbillion.navigation.nb_navigation_flutter.MethodID.NAVIGATION_ON_NAVIGATION_EXIT
import ai.nextbillion.navigation.ui.NavigationLauncher
import ai.nextbillion.navigation.ui.NextBillionPreviewActivity
import android.app.Activity
import android.content.Intent
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * @author qiuyu
 * @Date 2023/3/7
 **/
class NavigationLauncherHandler(methodChannel: MethodChannel?) : MethodChannelHandler() {
    init {
        this.methodChannel = methodChannel
    }

    override fun handleMethodCallResult(
        activity: Activity?,
        call: MethodCall?,
        result: MethodChannel.Result?,
    ) {
        super.handleMethodCallResult(activity, call, result)
        if (result == null || call == null) return
        if (activity == null) {
            result.error("NO_ACTIVITY", "Navigation requires an activity", null)
            return
        }
        val args = call.arguments as? Map<*, *>
        try {
            when (call.method) {
                MethodID.NAVIGATION_LAUNCH_NAVIGATION -> {
                    val options = args?.get("launcherConfig") as? Map<*, *>
                    val config = options?.let { Convert.convertLauncherConfig(it) }?.build()
                        ?: return result.error("INVALID_ARGUMENT", "Invalid navigation route", null)
                    NavigationLauncher.startNavigation(activity, config)
                    NavigationResultEventDispatcher.getInstance().setNavigationResultListeners(mResultListener)
                }
                MethodID.NAVIGATION_PREVIEW_NAVIGATION -> {
                    val route = Convert.launchRoute(args?.get("route"))
                        ?: return result.error("INVALID_ARGUMENT", "Invalid preview route", null)
                    val intent = Intent(activity, NextBillionPreviewActivity::class.java)
                    (args?.get("mapStyle") as? String)?.let { intent.putExtra("preview_map_style_key", it) }
                    intent.putExtra("directions_route_key", route)
                    activity.startActivity(intent)
                }
                else -> return result.notImplemented()
            }
        } catch (_: Exception) {
            return result.error("NAVIGATION_START_FAILED", "Unable to start navigation", null)
        }
        result.success(true)
    }

    private var mResultListener =
        NavigationResultListener { shouldRefreshRoute, restWayPointsCount ->
            val arguments: MutableMap<String, Any> = HashMap(2)
            arguments["shouldRefreshRoute"] = shouldRefreshRoute
            arguments["remainingWaypoints"] = restWayPointsCount
            this.methodChannel?.invokeMethod(NAVIGATION_ON_NAVIGATION_EXIT, arguments)
        }

    override fun deInit() {
        super.deInit()
        NavigationResultEventDispatcher.getInstance().removeNavigationResultListeners(mResultListener)
    }
}
