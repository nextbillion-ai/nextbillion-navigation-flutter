package ai.nextbillion.navigation.nb_navigation_flutter

import android.os.Handler

/** Bounds diagnostic reads; completing a probe does not acknowledge an operation. */
internal class FailureProbeGate(private val handler: Handler, private val onReady: () -> Unit) {
    private var progress = false
    private var installed = false
    private var closed = false
    private val deadline = Runnable { finish() }
    fun start() { handler.postDelayed(deadline, 1_500) }
    fun progressComplete() { progress = true; if (installed) finish() }
    fun installedComplete() { installed = true; if (progress) finish() }
    private fun finish() {
        if (closed) return
        close()
        onReady()
    }
    fun close() { closed = true; handler.removeCallbacks(deadline) }
}
