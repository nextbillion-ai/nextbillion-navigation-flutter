package ai.nextbillion.navigation.nb_navigation_flutter

import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleOwner
import androidx.lifecycle.LifecycleRegistry
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

@RunWith(RobolectricTestRunner::class)
@Config(manifest = Config.NONE, sdk = [28])
class OfflineLifecycleTest {
    private class Host : LifecycleOwner {
        val registry = LifecycleRegistry(this)
        override val lifecycle: Lifecycle get() = registry
    }

    @Test fun closingBeforeHostCreationIsSafeAndIdempotent() {
        val type = Class.forName("ai.nextbillion.navigation.nb_navigation_flutter.OfflineNavigationHandler\$PageOwner")
        val constructor = type.getDeclaredConstructor(Lifecycle::class.java).apply { isAccessible = true }
        val close = type.getDeclaredMethod("close").apply { isAccessible = true }
        val owner = constructor.newInstance(Host().lifecycle)
        close.invoke(owner)
        close.invoke(owner)
    }
}
