package ai.nextbillion.navigation.nb_navigation_flutter

import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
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
class OfflineDetachTest {
    private class Messenger : BinaryMessenger {
        override fun send(channel: String, message: ByteBuffer?) {}
        override fun send(channel: String, message: ByteBuffer?, callback: BinaryMessenger.BinaryReply?) {}
        override fun setMessageHandler(channel: String, handler: BinaryMessenger.BinaryMessageHandler?) {}
    }
    @Test fun queuedReplyCannotBeatEngineDetach() {
        val handler = OfflineNavigationHandler(Messenger(), RuntimeEnvironment.getApplication())
        val replies = mutableListOf<String>()
        handler.onMethodCall(MethodCall("unknown", null), object : MethodChannel.Result {
            override fun success(result: Any?) { replies.add("success") }
            override fun error(code: String, message: String?, details: Any?) { replies.add(code) }
            override fun notImplemented() { replies.add("notImplemented") }
        })
        handler.dispose()
        shadowOf(Looper.getMainLooper()).idle()
        assertEquals(listOf("DETACHED"), replies)
    }
    @Test fun routeReplyQueuedBeforeDetachIsIgnored() {
        val handler = RouteFetcherHandler(MethodChannel(Messenger(), "review/routes"))
        val replies = mutableListOf<String>()
        handler.handleMethodCallResult(null, MethodCall("route/fetchRoute", ""), object : MethodChannel.Result {
            override fun success(result: Any?) { replies.add("success") }
            override fun error(code: String, message: String?, details: Any?) { replies.add(code) }
            override fun notImplemented() { replies.add("notImplemented") }
        })
        handler.deInit()
        shadowOf(Looper.getMainLooper()).idle()
        assertTrue(replies.isEmpty())
    }
}
