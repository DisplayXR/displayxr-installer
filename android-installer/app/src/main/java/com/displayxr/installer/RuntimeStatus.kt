package com.displayxr.installer

import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject

/**
 * Home's three facts, read from the runtime's read-only status provider
 * (`content://com.displayxr.runtime.status`, spec: displayxr-runtime
 * `docs/specs/runtime/android-runtime-status-provider.md`).
 *
 * Everything here is pure and JVM-tested. The one rule it encodes: missing data is
 * "not known yet", never "No". An older runtime without `sessions`, a runtime that was
 * never opened, nothing running — none of those may read as "3D is off".
 */

/** One entry of the status JSON's `sessions` array (schema 1, additive). Unknown = null. */
data class SessionEntry(
    val packageName: String?,
    val display3d: Boolean?,
    val tracking: Boolean?,
    val visible: Boolean?,
    /** XR_SESSION_STATE_FOCUSED (runtime #2947). Null on a runtime that predates the key. */
    val focused: Boolean? = null,
    val modeIndex: Int?,
    val ageMs: Long?,
)

/** The parts of the `status` reply Home reads. Every field may be missing. */
data class RuntimeStatus(
    val schema: Int?,
    val runtimeVersion: String?,
    /** null = the key is ABSENT (a runtime from before the session registry). */
    val sessions: List<SessionEntry>?,
    /** `last_selftest.verdict`, or null when no self-test has run since the runtime started. */
    val selftestVerdict: String?,
)

/** What asking the provider produced. */
sealed class StatusProbe {
    /** Not asked yet in this screen's life. */
    object NotChecked : StatusProbe()

    /** The runtime package is not installed. */
    object NotInstalled : StatusProbe()

    /**
     * Installed, but the provider does not resolve: the runtime is still in the stopped
     * state after install (never opened), or it predates the provider.
     */
    object NeverOpened : StatusProbe()

    /** The provider refused this app (a SecurityException: e.g. a debug-signed dashboard). */
    object Refused : StatusProbe()

    data class Failed(val why: String) : StatusProbe()

    data class Ok(val status: RuntimeStatus) : StatusProbe()
}

enum class Fact { YES, NO, UNKNOWN, AFTER_RESTART }

enum class Verdict {
    WORKING,
    OFF,
    RESTART_NEEDED,
    /** Everything is installed and nothing needs attention; only a 3D app is missing. */
    READY,
    UNKNOWN,
}

/** Why a fact is "not known yet", so Home can say what to do about it. */
enum class StatusHint {
    NONE,
    RUNTIME_NOT_INSTALLED,
    OPEN_RUNTIME_ONCE,
    REFUSED,
    UNREADABLE,
    /** The runtime replies but has no `sessions` (older than the session registry). */
    UPDATE_RUNTIME,
    /** Nothing visible is running. */
    OPEN_A_3D_APP,
}

data class HomeFacts(
    val verdict: Verdict,
    val recognised: Fact,
    val threeDOn: Fact,
    val seesYou: Fact,
    val picked: SessionEntry?,
    val hint: StatusHint,
)

object RuntimeStatusParser {

    /** Parse the `json` string of a `status` reply. Unknown fields are ignored. */
    fun parse(json: String): RuntimeStatus {
        val root = try {
            JSONObject(json)
        } catch (e: JSONException) {
            throw IllegalArgumentException("status is not a JSON object: ${e.message}")
        }
        val runtime = root.optJSONObject("runtime")
        val selftest = root.optJSONObject("last_selftest")
        return RuntimeStatus(
            schema = optInt(root, "schema"),
            runtimeVersion = runtime?.let { optString(it, "version") },
            sessions = if (!root.has("sessions") || root.isNull("sessions")) null
            else parseSessions(root.optJSONArray("sessions")),
            selftestVerdict = selftest?.let { optString(it, "verdict") },
        )
    }

    /** A `sessions` value that is not an array is treated as empty, never as absent. */
    private fun parseSessions(arr: JSONArray?): List<SessionEntry> {
        if (arr == null) return emptyList()
        val out = ArrayList<SessionEntry>(arr.length())
        for (i in 0 until arr.length()) {
            val o = arr.optJSONObject(i) ?: continue
            out += SessionEntry(
                packageName = optString(o, "package"),
                display3d = optBool(o, "display_3d"),
                tracking = optBool(o, "tracking"),
                visible = optBool(o, "visible"),
                focused = optBool(o, "focused"),
                modeIndex = optInt(o, "mode_index"),
                ageMs = optLong(o, "age_ms"),
            )
        }
        return out
    }

    // org.json's opt* coerce ("true" -> true, missing -> false/0); these keep "missing"
    // and "explicit null" as null, because a missing field is "not known yet".
    private fun optBool(o: JSONObject, k: String): Boolean? =
        if (!o.has(k) || o.isNull(k)) null else (o.opt(k) as? Boolean)

    private fun optInt(o: JSONObject, k: String): Int? =
        if (!o.has(k) || o.isNull(k)) null else (o.opt(k) as? Number)?.toInt()

    private fun optLong(o: JSONObject, k: String): Long? =
        if (!o.has(k) || o.isNull(k)) null else (o.opt(k) as? Number)?.toLong()

    private fun optString(o: JSONObject, k: String): String? =
        if (!o.has(k) || o.isNull(k)) null else (o.opt(k) as? String)
}

object HomeStatus {

    /**
     * The session the user is in, when the runtime says so: the one reporting
     * `focused: true` (runtime #2947). Null when no entry carries the key (older runtime)
     * or no session is focused (for example, this dashboard is in front); Home then falls
     * back to [pickSession]'s visible-session heuristic.
     *
     * Several sessions can carry `focused: true` at once (a runtime that marks every visible
     * session focused, for one). The pick must not then depend on the array's order: the
     * most recently reported one (smallest `age_ms`) wins, the same tiebreak as the
     * visible-session fallback.
     */
    fun focusedSession(sessions: List<SessionEntry>): SessionEntry? =
        sessions.filter { it.focused == true }.minByOrNull { it.ageMs ?: Long.MAX_VALUE }

    /**
     * The session Home describes: visible and with the panel in 3D for it.
     *
     * When the runtime reports a focused session ([focusedSession]), that session decides
     * alone: its 3D, or nothing (a focused 2D app means "3D off", even if another app is
     * still visible in 3D behind it). Otherwise, the heuristic below:
     *
     * The spec asks to prefer the foreground app's session, so a background app cannot
     * hold "3D on". Android does not tell an ordinary app which app is in front without
     * the usage-stats permission, which this app does not request; so the most recently
     * reported one (smallest `age_ms`) stands in for it. Reports are sent on change, so
     * the app that most recently became visible or changed mode wins.
     */
    fun pickSession(sessions: List<SessionEntry>): SessionEntry? {
        focusedSession(sessions)?.let { return if (it.display3d == true) it else null }
        return sessions.filter { it.visible == true && it.display3d == true }
            .minByOrNull { it.ageMs ?: Long.MAX_VALUE }
    }

    /**
     * @param rebootPending [RebootTracker]: display services were updated and the tablet has
     *   not restarted since. The glass can stay 2D until it does, whatever the apps report.
     * @param displayServicesPresent this is a 3D tablet whose OEM image ships the display
     *   services ([DisplayServices.isTargetDevice]) — the fallback for "recognised".
     */
    /**
     * Whether Home offers "Open the runtime once": only while the runtime is installed but has
     * never been opened (the same signal as [StatusHint.OPEN_RUNTIME_ONCE]), or while a run is
     * waiting for an unlock to open it. Re-read on every refresh and resume, so the button goes
     * away once the runtime has been opened, whoever opened it.
     */
    fun showOpenRuntimeButton(probe: StatusProbe, awaitingUnlock: Boolean): Boolean =
        awaitingUnlock || probe == StatusProbe.NeverOpened

    /**
     * Whether the "Display over other apps" card belongs under Needs attention. Granted is the
     * only answer that clears it; "not allowed" and "cannot be read" both leave the owner
     * something to check. Before the runtime is installed the setting's list has no DisplayXR
     * entry to switch on, so there is nothing to ask for yet.
     */
    fun overlayNeedsAttention(granted: Boolean?, runtimeInstalled: Boolean): Boolean =
        runtimeInstalled && granted != true

    fun facts(probe: StatusProbe, rebootPending: Boolean, displayServicesPresent: Boolean): HomeFacts {
        val status = (probe as? StatusProbe.Ok)?.status
        val sessions = status?.sessions
        val picked = sessions?.let { pickSession(it) }

        val recognised = when {
            status?.selftestVerdict.equals("PASS", ignoreCase = true) -> Fact.YES
            displayServicesPresent -> Fact.YES
            else -> Fact.UNKNOWN
        }

        val measured3d = when {
            picked != null -> Fact.YES
            sessions != null && sessions.any { it.visible == true && it.display3d == false } -> Fact.NO
            else -> Fact.UNKNOWN
        }
        val threeDOn = if (rebootPending) Fact.AFTER_RESTART else measured3d

        val seesYou = when (picked?.tracking) {
            true -> Fact.YES
            false -> Fact.NO
            null -> Fact.UNKNOWN
        }

        val verdict = when {
            rebootPending -> Verdict.RESTART_NEEDED
            measured3d == Fact.YES -> Verdict.WORKING
            measured3d == Fact.NO -> Verdict.OFF
            else -> Verdict.UNKNOWN
        }

        val hint = when (probe) {
            StatusProbe.NotChecked -> StatusHint.NONE
            StatusProbe.NotInstalled -> StatusHint.RUNTIME_NOT_INSTALLED
            StatusProbe.NeverOpened -> StatusHint.OPEN_RUNTIME_ONCE
            StatusProbe.Refused -> StatusHint.REFUSED
            is StatusProbe.Failed -> StatusHint.UNREADABLE
            is StatusProbe.Ok -> when {
                sessions == null -> StatusHint.UPDATE_RUNTIME
                sessions.none { it.visible == true } -> StatusHint.OPEN_A_3D_APP
                else -> StatusHint.NONE
            }
        }

        return HomeFacts(verdict, recognised, threeDOn, seesYou, picked, hint)
    }

    /**
     * "Not known yet" becomes READY when the only thing missing is a running 3D app: the
     * runtime answered and reports nothing visible, the 3D display is recognised, everything
     * is installed ([ComponentsModel.allInstalled]) and nothing needs attention. The owner of
     * a correctly set up tablet read "Not known yet" as a fault (2026-12-22). Every other
     * reason for "not known" keeps saying so, and no 3D is claimed: the facts stay unknown.
     */
    fun withReadiness(facts: HomeFacts, allInstalled: Boolean, anyAttention: Boolean): HomeFacts =
        if (facts.verdict == Verdict.UNKNOWN && facts.hint == StatusHint.OPEN_A_3D_APP &&
            facts.recognised == Fact.YES && allInstalled && !anyAttention
        ) facts.copy(verdict = Verdict.READY, hint = StatusHint.NONE) else facts
}
