package com.displayxr.installer

import android.content.Context

/**
 * Asks the runtime's status provider for `status` (cheap: it never loads the display
 * plug-in, opens a camera or starts the runtime service). Blocking: call off the main
 * thread. Called when the app is opened and on "Check my setup" — never on a timer.
 *
 * The provider admits this app only when it is signed with the release key (or, on a debug
 * runtime build, any key). A refusal is reported as such, not as "3D is off".
 */
object RuntimeStatusClient {

    const val AUTHORITY = "com.displayxr.runtime.status"
    private const val METHOD_STATUS = "status"

    fun probe(context: Context): StatusProbe {
        if (ApkInstaller.installed(context, Catalog.runtime) == Installed.Absent) return StatusProbe.NotInstalled
        // Null while the runtime is still in the stopped state after install (never opened),
        // or for a runtime older than the provider. Nothing is called in that case.
        val client = context.contentResolver.acquireUnstableContentProviderClient(AUTHORITY)
            ?: return StatusProbe.NeverOpened
        return try {
            val reply = client.call(METHOD_STATUS, null, null)
                ?: return StatusProbe.Failed("the runtime returned no status")
            val json = reply.getString("json") ?: return StatusProbe.Failed("the status reply has no json")
            StatusProbe.Ok(RuntimeStatusParser.parse(json))
        } catch (e: SecurityException) {
            StatusProbe.Refused
        } catch (e: Exception) {
            // DeadObjectException (the runtime process died mid-call), a malformed reply...
            StatusProbe.Failed(e.message ?: e.javaClass.simpleName)
        } finally {
            client.close()
        }
    }
}
