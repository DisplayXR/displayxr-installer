package com.displayxr.installer

/**
 * The pending-user-action state machine.
 *
 * ## Why this exists
 *
 * On the K68, the first run installed the runtime cleanly and then sat on
 * "Installing — confirm on screen" for an hour with **no dialog on screen**.
 * `usagestats` showed the runtime's own `PackageInstallerActivity` open and
 * close normally, and then no second one, ever. Force-stopping the app and
 * re-tapping INSTALL drove the remaining five packages straight through, so it
 * was neither a bad session nor a bad asset. Two candidates in the log: the
 * OEM's `CpuFreezerManagerServiceV2` freezing this app (`mFreezeType=3`, a
 * freeze check every ~30 s), and a `STATUS_PENDING_USER_ACTION` intent started
 * while the app was not foreground and silently dropped.
 *
 * The cause is not settled, and this does not depend on settling it. What was
 * indefensible is the UI contract: it claimed there was something on screen to
 * confirm when there was not, and offered no way out. So the rule here is that
 * "waiting for the owner" is a state with a **deadline**, not a resting place.
 *
 * Deliberately free of Android types and of any clock of its own — the caller
 * passes the time — so the whole thing is driven by JVM tests.
 */
class ConfirmationWatchdog(
    /** After this long with no answer, tell the owner and offer a retry. */
    private val softTimeoutMs: Long = 20_000,
    /**
     * After this long in total — retries included — give up, abandon the
     * session and let the run continue to the next package. An hour on one row
     * is what this number exists to make impossible.
     */
    private val hardTimeoutMs: Long = 300_000,
    /**
     * How long Android may work on a package after its dialog was answered (Play Protect
     * scan, a large install) before the owner is offered a retry.
     */
    private val checkingTimeoutMs: Long = 120_000,
) {

    enum class State {
        /** Nothing raised yet. */
        IDLE,

        /** The confirmation intent was started; waiting for the owner. */
        RAISED,

        /**
         * The dialog was on screen and has closed again; Android has not reported yet.
         * Asking a second time here is harmful: the owner accepts the same session twice,
         * and Android 12 fails it with "Session relinquished" (Lume Pad 2, 2026-12-24).
         */
        CHECKING,

        /** No answer within the soft timeout. The owner is told and offered a retry. */
        STALLED,

        /** Past the hard timeout. The caller abandons the session and moves on. */
        GAVE_UP,

        /** Android reported success or failure. Terminal. */
        ANSWERED,
    }

    var state: State = State.IDLE
        private set

    /** This app is behind the dialog that [onRaised] started. */
    private var covered = false

    /** That dialog has been on screen at least once, so it was not dropped. */
    private var seen = false

    private var raisedAtMs = 0L
    private var firstRaisedAtMs = 0L

    /** The confirmation intent has just been started (or re-started). */
    fun onRaised(nowMs: Long) {
        if (state == State.ANSWERED || state == State.GAVE_UP) return
        if (state == State.IDLE) firstRaisedAtMs = nowMs
        raisedAtMs = nowMs
        state = State.RAISED
    }

    /**
     * This app lost the foreground. Right after a raise that is the dialog opening. Once
     * STALLED it is not: there the owner is leaving an app that shows no dialog.
     */
    fun onCovered() {
        if (state != State.RAISED && state != State.CHECKING) return
        covered = true
        seen = true
    }

    /** This app is in front again. If the dialog had covered it, the owner has answered. */
    fun onUncovered(nowMs: Long) {
        if (!covered) return
        covered = false
        if (state != State.RAISED && state != State.CHECKING) return
        raisedAtMs = nowMs
        state = State.CHECKING
    }

    /**
     * The owner asked to try again. The soft deadline restarts; the hard one
     * does not, so retrying cannot keep a run alive forever.
     */
    fun onRetry(nowMs: Long) {
        if (state != State.STALLED) return
        raisedAtMs = nowMs
        state = State.RAISED
    }

    /** Android delivered a terminal status. */
    fun onAnswered() {
        state = State.ANSWERED
    }

    /** Advance time. Returns the current state. */
    fun onTick(nowMs: Long): State {
        if (state == State.IDLE || state == State.ANSWERED || state == State.GAVE_UP) return state
        if (state == State.CHECKING) {
            // No hard deadline here: Android is working on an accepted install.
            if (!covered && nowMs - raisedAtMs >= checkingTimeoutMs) state = State.STALLED
            return state
        }
        if (nowMs - firstRaisedAtMs >= hardTimeoutMs) {
            state = State.GAVE_UP
            return state
        }
        // A dialog that is on screen is not missing, however long the owner reads it.
        if (state == State.RAISED && !covered && nowMs - raisedAtMs >= softTimeoutMs) {
            state = State.STALLED
        }
        return state
    }

    /**
     * Whether re-raising the intent unprompted is appropriate — i.e. on regaining
     * the foreground.
     *
     * Only when STALLED, and only when the dialog was never on screen. Re-raising from
     * [State.RAISED] would fire every time the confirmation dialog itself pauses and
     * resumes this activity, which is a loop, not a recovery; and re-raising a dialog the
     * owner has already answered makes them accept the same session twice.
     */
    fun shouldReraiseOnForeground(): Boolean = state == State.STALLED && !seen
}
