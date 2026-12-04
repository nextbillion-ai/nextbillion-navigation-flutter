package ai.nextbillion.navigation.nb_navigation_flutter

import ai.nextbillion.navigation.core.offline.OfflineRegionProgress
import ai.nextbillion.navigation.core.offline.OfflineSubtaskProgress
import ai.nextbillion.navigation.core.offline.OfflineTaskState
import ai.nextbillion.navigation.core.offline.OfflineRegionListRow
import ai.nextbillion.navigation.core.offline.OfflineRegionListResult
import ai.nextbillion.navigation.core.offline.MapTileRegionListItem
import ai.nextbillion.maps.regionaloffline.release.client.OfflineInstalledRegion
import ai.nextbillion.maps.regionaloffline.release.client.OfflineDataSource
import ai.nextbillion.navigation.core.offline.region.OfflineRegionDownloadResult
import ai.nextbillion.navigation.core.offline.region.RegionDownloadStatus
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.lang.reflect.InvocationTargetException
import java.nio.ByteBuffer
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(manifest = Config.NONE, sdk = [28])
class OfflineConversionTest {
    @Test fun countryCatalogUsesCodecCompatibleValuesAndPreservesLargeSizes() {
        val country = ai.nextbillion.navigation.core.offline.region.OfflineCountry(
            code = "bel", name = "Belgium", path = "bel/", adminLevel = 0, regionCount = 1,
            nav = ai.nextbillion.navigation.core.offline.region.OfflineCountryDataInfo("r1", 5000000000L, 3))
        val catalog = ai.nextbillion.navigation.core.offline.region.OfflineCountryCatalog("2026-11-19", listOf(country))
        val codec = io.flutter.plugin.common.StandardMessageCodec.INSTANCE
        val buffer = codec.encodeMessage(handler.countryCatalogMap(catalog))!!
        buffer.flip()
        val decoded = codec.decodeMessage(buffer) as Map<*, *>
        val row = (decoded["countries"] as List<*>).single() as Map<*, *>
        assertEquals("bel", row["code"])
        assertEquals(5000000000L, (row["routing"] as Map<*, *>)["sizeBytes"])
        assertNull(row["maps"])
        handler.dispose()
    }

    @Test fun dataSourcesAndCountrySelectionsValidateBeforeNativeInitialization() {
        fun call(args: Map<String, Any?>) = MethodCall("initialize", args)
        assertNull(handler.dataConfiguration(call(emptyMap())))
        val fixed = handler.dataConfiguration(call(mapOf("dataRootUrl" to "https://example.test/release", "ambientVersion" to "1.0.1")))!!
        assertEquals("1.0.1", fixed.offline.ambientVersion)
        assertNull(fixed.offline.latestUrl)
        val latest = handler.dataConfiguration(call(mapOf("latestUrl" to "https://example.test/latest.json")))!!
        assertNull(latest.offline.dataRootUrl)
        for (args in listOf(mapOf("latestUrl" to true), mapOf("latestUrl" to "/relative"),
            mapOf("dataRootUrl" to "https://example.test"), mapOf("ambientVersion" to "1.0.1"),
            mapOf("latestUrl" to "https://example.test/latest.json", "ambientVersion" to "1.0.1"))) {
            try { handler.dataConfiguration(call(args)); fail("Invalid data source accepted") }
            catch (_: IllegalArgumentException) { }
        }
        assertEquals(listOf("bel", "lux"), handler.countries(call(mapOf("countries" to listOf(" bel ", "lux", "bel")))))
        for (selection in listOf(emptyList<Any>(), listOf(true), listOf("bel", ""), "bel")) {
            try { handler.countries(call(mapOf("countries" to selection))); fail("Invalid countries accepted") }
            catch (_: IllegalArgumentException) { }
        }
        handler.dispose()
    }
    private class Messenger : BinaryMessenger {
        override fun send(channel: String, message: ByteBuffer?) {}
        override fun send(channel: String, message: ByteBuffer?, callback: BinaryMessenger.BinaryReply?) {}
        override fun setMessageHandler(channel: String, handler: BinaryMessenger.BinaryMessageHandler?) {}
    }
    private val handler = OfflineNavigationHandler(Messenger(), RuntimeEnvironment.getApplication())

    @Test fun configurationRoundTripsAllFifteenNativeCombinations() {
        fun invoke(name: String, args: Any? = null): Any? {
            var value: Any? = null
            handler.onMethodCall(MethodCall(name, args), object : MethodChannel.Result {
                override fun success(result: Any?) { value = result }
                override fun error(code: String, message: String?, details: Any?) { value = code }
                override fun notImplemented() { fail("Unknown method") }
            })
            shadowOf(Looper.getMainLooper()).idle()
            return value
        }
        for (mode in listOf("onlineOnly", "offlineOnly", "onlinePreferred", "offlinePreferred", "smart")) {
            for (policy in listOf("wifiOnly", "anyNetwork", "unmetered")) {
                val args = mapOf("routeMode" to mode, "networkPolicy" to policy)
                assertNull(invoke("configure", args))
                assertEquals(args, invoke("getConfiguration"))
            }
        }
        assertEquals("INVALID_ARGUMENT", invoke("configure", mapOf("routeMode" to "SMART", "networkPolicy" to "wifiOnly")))
        handler.dispose()
    }

    @Test fun missingCatalogPartsKeepRowsAndIndependentReadErrors() {
        val row = OfflineRegionListRow(5, null, null, "County", null, null, null, null, null, null)
        val result = OfflineRegionListResult(null, null, "route unavailable", "map unavailable", listOf(row), 1720000000123)
        val method = handler.javaClass.getDeclaredMethod("regionsMap", OfflineRegionListResult::class.java, List::class.java, String::class.java).apply { isAccessible = true }
        val wire = method.invoke(handler, result, emptyList<Any>(), "disk unavailable") as Map<*, *>
        val region = (wire["regions"] as List<*>).single() as Map<*, *>
        assertEquals(false, region["hasRouting"])
        assertEquals(false, region["hasMapTiles"])
        assertEquals(false, region["routingInstalled"])
        assertEquals(false, region["mapUpdateAvailable"])
        assertNull(region["routingTilesDone"])
        assertEquals("disk unavailable", wire["installedMapError"])
        assertEquals("route unavailable", wire["routingError"])
        assertEquals("map unavailable", wire["mapError"])
        handler.dispose()
    }

    @Test fun updateAvailabilityIncludesIncompletePackagesAndNullableVersions() {
        val method = handler.javaClass.getDeclaredMethod("regionsMap", OfflineRegionListResult::class.java, List::class.java, String::class.java).apply { isAccessible = true }
        for ((catalogVersion, localVersion, complete, expected) in listOf(
            listOf("v1", "v1", true, false), listOf("v2", "v1", true, true),
            listOf("v1", "v1", false, true), listOf(null, null, true, false),
            listOf(null, "v1", true, true))) {
            val map = MapTileRegionListItem(5, "County", "US", "VA", "County", catalogVersion as String?, 5000000000, 2, null)
            val row = OfflineRegionListRow(5, null, map, "County", null, null, null, null, null, 5000000000)
            val result = OfflineRegionListResult(null, null, regionRows = listOf(row))
            val local = OfflineInstalledRegion(5, "County", 2, 5000000000, localVersion as String?, complete as Boolean, OfflineDataSource.TOMTOM, "")
            val wire = method.invoke(handler, result, listOf(local), null) as Map<*, *>
            val region = (wire["regions"] as List<*>).single() as Map<*, *>
            assertEquals(expected, region["mapUpdateAvailable"])
        }
        handler.dispose()
    }

    @Test fun nativeRegionIdsAcceptIntegralNumbersOnly() {
        val method = handler.javaClass.getDeclaredMethod("regionId", MethodCall::class.java).apply { isAccessible = true }
        for (id in listOf(5, 5L, 5.0, Int.MAX_VALUE)) {
            assertEquals((id as Number).toLong(), method.invoke(handler, MethodCall("getRegionBoundary", mapOf("regionId" to id))))
        }
        for (id in listOf(5.5, 0, -1, 2147483648L, "5", true, Double.NaN)) {
            try {
                method.invoke(handler, MethodCall("getRegionBoundary", mapOf("regionId" to id)))
                fail("Invalid ID accepted: $id")
            } catch (error: InvocationTargetException) { assertTrue(error.cause is IllegalArgumentException) }
        }
        handler.dispose()
    }
    @Test fun nativeProgressPreservesNullsInt64CountsAndClampsPercent() {
        val method = handler.javaClass.getDeclaredMethod("progressMap", OfflineRegionProgress::class.java).apply { isAccessible = true }
        for (state in OfflineTaskState.values()) {
            val task = OfflineSubtaskProgress(state, 150, 5000000000L, null, null, null)
            val progress = OfflineRegionProgress(Int.MAX_VALUE.toLong(), task, null, state, 150, 1720000000123)
            val wire = method.invoke(handler, progress) as Map<*, *>
            val routing = wire["routing"] as Map<*, *>
            assertEquals(state.name, routing["state"])
            assertEquals(100, routing["percent"])
            assertEquals(5000000000L, routing["downloaded"])
            assertNull(routing["total"])
            assertNull(wire["mapTiles"])
            assertEquals(Int.MAX_VALUE.toLong(), wire["regionId"])
        }
        handler.dispose()
    }
    @Test fun managementDownloadFieldsRetainPerKindErrorAndRetryDetails() {
        val value = OfflineRegionDownloadResult(5, 1720000000, 8, 6, 1, 9, 6,
            RegionDownloadStatus.PARTIAL, interrupted = true, interruptReason = "paused", errorCode = 9, autoRetryAttempts = 2)
        val method = handler.javaClass.getDeclaredMethod("downloadMap", OfflineRegionDownloadResult::class.java).apply { isAccessible = true }
        val wire = method.invoke(handler, value) as Map<*, *>
        assertEquals("PARTIAL", wire["state"])
        assertEquals(9, wire["errorCode"])
        assertEquals(6L, wire["tilesDone"])
        assertEquals(9L, wire["tilesTotal"])
        assertEquals(true, wire["interrupted"])
        assertEquals("paused", wire["message"])
        assertEquals(2, wire["autoRetryAttempts"])
        handler.dispose()
    }
}
