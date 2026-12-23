package com.displayxr.installer

/**
 * The Components tab's pure decisions: which chip a row wears, which action it offers,
 * which group and filter it belongs to. JVM-tested; the screen only draws them.
 *
 * Nothing here changes what the engine does. Every action goes to [InstallerViewModel],
 * whose order (display services, runtime, apps) and gates (the browser pair, the
 * service pair) apply unchanged.
 */

enum class Chip { INSTALLED, UPDATE, AVAILABLE, PART_OF_RUNTIME, CHECKING, WORKING, WAITING, FAILED, REFUSED, UNAVAILABLE }

enum class RowAction { NONE, INSTALL, UPDATE, OPEN, RETRY, RETRY_CONFIRM }

enum class Filter { ALL, INSTALLED, UPDATES }

object ComponentsModel {

    /** "DisplayXR" group: the display services and the runtime. Everything else is an app. */
    fun isPlatform(c: Component): Boolean = Catalog.isService(c) || c.id == Catalog.runtime.id

    fun chip(row: RowState): Chip = when (row.status) {
        RowStatus.PENDING, RowStatus.RESOLVING -> Chip.CHECKING
        RowStatus.UP_TO_DATE, RowStatus.DONE, RowStatus.NEWER_INSTALLED -> Chip.INSTALLED
        RowStatus.UPDATE, RowStatus.UPDATE_UNVERIFIABLE -> Chip.UPDATE
        RowStatus.INSTALL -> Chip.AVAILABLE
        // Opt-in and not ticked: installed (the owner stopped updating it) or simply on offer.
        RowStatus.SKIPPED -> if (row.installed is Installed.Absent) Chip.AVAILABLE else Chip.INSTALLED
        RowStatus.DOWNLOADING, RowStatus.INSTALLING -> Chip.WORKING
        RowStatus.CONFIRM_STALLED -> Chip.WAITING
        RowStatus.FAILED -> Chip.FAILED
        RowStatus.BLOCKED -> Chip.REFUSED
        RowStatus.NOT_PINNED, RowStatus.MISSING, RowStatus.UNRESOLVED -> Chip.UNAVAILABLE
    }

    /**
     * @param idle the engine is neither resolving nor running (READY or FINISHED).
     * @param canRetry [InstallerViewModel.canRetry] for this row.
     * @param launchable the package has a launcher activity.
     */
    fun action(row: RowState, idle: Boolean, canRetry: Boolean, launchable: Boolean): RowAction = when {
        row.status == RowStatus.CONFIRM_STALLED -> RowAction.RETRY_CONFIRM
        canRetry -> RowAction.RETRY
        !idle -> RowAction.NONE
        row.status == RowStatus.UPDATE || row.status == RowStatus.UPDATE_UNVERIFIABLE -> RowAction.UPDATE
        row.status == RowStatus.INSTALL -> RowAction.INSTALL
        // An opt-in that is not ticked: Install ticks it and installs it. Only when there is
        // something resolved to install.
        row.status == RowStatus.SKIPPED && row.asset != null &&
            (row.installed is Installed.Absent || row.pin != null && plannedStatus(row.installed, row.pin) in PLANNED_STATUSES) ->
            if (row.installed is Installed.Absent) RowAction.INSTALL else RowAction.UPDATE
        row.installed !is Installed.Absent && launchable && !Catalog.isService(row.component) -> RowAction.OPEN
        else -> RowAction.NONE
    }

    /** What "Update all" would act on: every row the engine has planned. Also the tab badge. */
    fun updateCount(rows: List<RowState>): Int = rows.count { it.status in PLANNED_STATUSES }

    /** What "Update all" would download, in MB (at least 1), or null when a size is not known. */
    fun plannedDownloadMb(rows: List<RowState>): Long? {
        val sizes = rows.filter { it.status in PLANNED_STATUSES }.map { it.component.service?.size ?: it.asset?.size ?: 0L }
        if (sizes.isEmpty() || sizes.any { it <= 0L }) return null
        return ((sizes.sum() + 500_000L) / 1_000_000L).coerceAtLeast(1L)
    }

    /** Whether "Update all" also installs something that is not on the tablet yet. */
    fun includesNewInstalls(rows: List<RowState>): Boolean = rows.any { it.status == RowStatus.INSTALL }

    /**
     * Whether everything that belongs on this tablet is on it. An app the owner left unticked
     * does not count, and an app with an update waiting is installed; but the display services
     * and the runtime have to be current, because 3D depends on their versions. False until
     * the versions have been checked.
     */
    fun allInstalled(rows: List<RowState>): Boolean = rows.isNotEmpty() && rows.all { row ->
        // The status is from the last check; [RowState.installed] is re-read on every resume, so
        // an app removed since then is seen here.
        if (row.status != RowStatus.SKIPPED && row.installed is Installed.Absent) false
        else when (row.status) {
            RowStatus.UP_TO_DATE, RowStatus.NEWER_INSTALLED, RowStatus.DONE -> true
            RowStatus.SKIPPED -> !isPlatform(row.component)
            RowStatus.UPDATE, RowStatus.UPDATE_UNVERIFIABLE -> !isPlatform(row.component)
            else -> false
        }
    }

    fun matches(row: RowState, filter: Filter): Boolean = when (filter) {
        Filter.ALL -> true
        Filter.INSTALLED -> row.installed !is Installed.Absent
        Filter.UPDATES -> row.status in PLANNED_STATUSES
    }

    /**
     * Whether Home lists this row under "Needs attention": something the owner has to act on.
     * [RowStatus.NEWER_INSTALLED] is NOT one: a build newer than the pin is a fact about the
     * tablet (Android does not downgrade, so it is simply kept), shown on the row itself.
     */
    fun needsAttention(row: RowState): Boolean = row.status in ATTENTION_STATUSES

    /** Counted by the planned summary's "N need attention": the subset known before a run. */
    fun needsAttentionBeforeRun(row: RowState): Boolean = row.status in PRE_RUN_ATTENTION_STATUSES

    /**
     * The browser's "Large download" note: shown whenever acting on the row would download the
     * browser — not installed, or installed below its pin — whatever the row's status says
     * (including Refused), and never while it is being worked on or once it is current.
     */
    fun showsBrowserSizeNote(row: RowState): Boolean {
        if (row.component.id != "browser") return false
        if (row.status in NO_DOWNLOAD_STATUSES) return false
        if (row.installed is Installed.Absent) return true
        val pin = row.pin ?: return false
        return plannedStatus(row.installed, pin) in PLANNED_STATUSES
    }

    private val PRE_RUN_ATTENTION_STATUSES = setOf(RowStatus.MISSING, RowStatus.UNRESOLVED, RowStatus.BLOCKED)

    private val ATTENTION_STATUSES = PRE_RUN_ATTENTION_STATUSES + setOf(RowStatus.FAILED, RowStatus.CONFIRM_STALLED)

    /** Being worked on, done, not yet known, or with nothing to download. */
    private val NO_DOWNLOAD_STATUSES = setOf(
        RowStatus.DOWNLOADING, RowStatus.INSTALLING, RowStatus.CONFIRM_STALLED, RowStatus.DONE,
        RowStatus.PENDING, RowStatus.RESOLVING, RowStatus.NOT_PINNED, RowStatus.MISSING,
    )

    /** "installed → available", never a bare number that invites a false comparison. */
    fun versionLine(row: RowState): String {
        val available = row.pin?.let(Versions::strip)
        return when (val i = row.installed) {
            Installed.Absent -> if (available != null) "Not installed · $available available" else "Not installed"
            is Installed.Exact ->
                if (available == null || Versions.same(i.version, available)) Versions.strip(i.version)
                else "${Versions.strip(i.version)} → $available"
            is Installed.Opaque -> if (available != null) "${i.label()} → $available" else i.label()
        }
    }
}
