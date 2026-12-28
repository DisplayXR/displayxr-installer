package com.displayxr.installer

import android.app.AppOpsManager
import android.app.Application
import android.app.KeyguardManager
import android.content.Intent
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import java.io.File
import java.io.IOException

class InstallerViewModel(app: Application) : AndroidViewModel(app) {

    private val ctx get() = getApplication<Application>()

    /**
     * Whether this is a 3D tablet whose OEM image ships the vendor display services
     * (device-service installed as a SYSTEM app). Decided once, locally, before any
     * network: on anything else the service rows are never shown and nothing about
     * the services is fetched or installed.
     */
    private val targetDevice: Boolean =
        DisplayServices.isTargetDevice(ApkInstaller.deviceServiceIsSystem(app))

    private val assetCache = app.getSharedPreferences("release_assets", Application.MODE_PRIVATE).let { p ->
        AssetCache(
            read = { p.getString(it, null) },
            write = { k, v -> p.edit().apply { if (v == null) remove(k) else putString(k, v) }.apply() },
        )
    }

    /** versions.json `cnsdk_services`, once read. */
    @Volatile
    private var servicesPin: String? = null

    /** The host's manifest for [servicesPin], or null when it could not be read. */
    @Volatile
    private var manifest: ServiceManifest? = null

    private val _state = MutableStateFlow(
        UiState(
            rows = Catalog.components(targetDevice).map { RowState(it) },
            targetDevice = targetDevice,
            // Both survive a relaunch — see Prefs and RebootTracker for what went wrong
            // on the NP02J when they did not. An opt-in box the owner never touched
            // starts from Catalog.optInDefault: the browser ticked, the others if installed.
            optedIn = Catalog.OPT_IN.filter {
                Catalog.optInDefault(it, Prefs.optIn(app, it.id), ApkInstaller.installed(app, it))
            }.map { it.id }.toSet(),
            rebootRequired = RebootTracker.isPending(app),
        )
    )
    val state: StateFlow<UiState> = _state.asStateFlow()

    /** Licence notices published beside the service APKs. Blocking: call off the main thread. */
    fun readLicense(l: LicenseFile): String =
        runCatching { Net.getText(l.url) }.getOrElse { "Could not read ${l.name}: ${it.message}" }

    // ---------------------------------------------------------------- resolve

    fun refresh() {
        if (_state.value.phase == Phase.RUNNING) return
        checkRuntimeStatus()
        _state.update { s ->
            s.copy(
                phase = Phase.RESOLVING,
                globalError = null,
                servicesWarning = null,
                summary = "Reading the pinned versions…",
                rows = s.rows.map { it.copy(status = RowStatus.RESOLVING, detail = "", progressPercent = -1) },
            )
        }

        viewModelScope.launch(Dispatchers.IO) {
            val read = try {
                GitHubReleases.readPins()
            } catch (e: InstallerFailure) {
                // Without the pin matrix there is nothing to show and nothing to
                // install, so this is the one failure that owns the whole screen.
                // It is never a spinner: the message says what could not be read.
                _state.update { s ->
                    s.copy(
                        phase = Phase.IDLE,
                        summary = "",
                        globalError = "Could not read the pinned versions.\n\n${e.message}",
                        rows = s.rows.map { it.copy(status = RowStatus.PENDING) },
                    )
                }
                return@launch
            }
            val pins = read.pins

            val sPin = pins["cnsdk_services"]?.takeIf { it.isNotBlank() }
            servicesPin = sPin
            manifest = null
            var manifestError: String? = null
            if (targetDevice) {
                if (sPin == null) {
                    manifestError = "versions.json has no \"cnsdk_services\" pin, so there is no " +
                        "display-services release to fetch"
                } else {
                    val url = DisplayServices.manifestUrl(sPin)
                    try {
                        manifest = DisplayServices.parseManifest(Net.getText(url), url, sPin)
                    } catch (e: IOException) {
                        manifestError = e.message ?: "could not read $url"
                    }
                }
            }

            _state.update {
                it.copy(
                    serviceLicenses = manifest?.licenses.orEmpty(),
                    pinSource = buildString {
                        append("pins: bundle ${read.bundleTag} (${Catalog.PINS_REPO})   runtime ${pins["runtime"]}")
                        if (targetDevice) {
                            append("\ndisplay services: CNSDK ${sPin ?: "(not pinned)"}")
                            manifest?.let { m -> append(" (${m.build}) from ${DisplayServices.HOST}") }
                        }
                    }
                )
            }

            for (c in _state.value.rows.map { it.component }) {
                val installed = ApkInstaller.installed(ctx, c)

                // A display service has no GitHub release to resolve: its file and
                // digests come from the services manifest, fetched above.
                if (Catalog.isService(c)) {
                    resolveServiceRow(c, installed, sPin, manifestError)
                    continue
                }

                val pin = pins[c.pinField]?.takeIf { it.isNotBlank() }
                if (pin == null) {
                    setRow(c) {
                        it.copy(
                            status = RowStatus.NOT_PINNED,
                            installed = installed,
                            detail = "versions.json has no \"${c.pinField}\" pin, so there is nothing to resolve.",
                        )
                    }
                    continue
                }
                setRow(c) { it.copy(pin = pin, installed = installed, status = RowStatus.RESOLVING) }
                try {
                    val asset = assetCache.resolve(c, pin) { GitHubReleases.resolve(c, pin) }
                    setRow(c) {
                        it.copy(asset = asset, status = plannedStatus(installed, pin), detail = detailFor(c, installed))
                    }
                } catch (e: InstallerFailure) {
                    // Per-component, NOT global: one demo whose release has no
                    // Android asset must not look like a broken installer.
                    val status =
                        if (e is InstallerFailure.NoAndroidAsset) RowStatus.MISSING else RowStatus.UNRESOLVED
                    setRow(c) { it.copy(status = status, detail = e.message ?: "could not resolve this release") }
                }
            }

            applyOptInGates()
            _state.update { it.copy(phase = Phase.READY, summary = plannedSummary()) }
            // Not for every old service: DisplayServices.warnBeforeRun has the rule.
            val rows = _state.value.rows.filter { Catalog.isService(it.component) }
            val fixable = rows.all { it.status in PLANNED_STATUSES || it.status == RowStatus.UP_TO_DATE }
            _state.update { it.copy(servicesWarning = servicesWarning { stale -> DisplayServices.warnBeforeRun(stale, fixable) }) }
        }
    }

    /**
     * One display-service row, from the manifest when there is one.
     *
     * Without the manifest the row does not disappear and does not pretend: if the
     * installed build already matches the pin it is up to date (nothing to fetch);
     * otherwise it says an update is NEEDED and could not be downloaded, and why.
     */
    private fun resolveServiceRow(c: Component, installed: Installed, pin: String?, manifestError: String?) {
        val apk = manifest?.services?.firstOrNull { it.packageName == c.packageName }
        val comp = Catalog.serviceComponent(c.packageName, apk)
        if (apk != null) {
            setRow(c) {
                it.copy(
                    component = comp,
                    pin = apk.versionName,
                    installed = installed,
                    status = servicePlannedStatus(installed, apk),
                    detail = "",
                )
            }
            return
        }
        val current = pin != null && installed is Installed.Exact && Versions.same(installed.version, pin)
        setRow(c) {
            it.copy(
                component = comp,
                pin = pin?.let(Versions::strip),
                installed = installed,
                status = if (current) RowStatus.UP_TO_DATE else RowStatus.UNRESOLVED,
                detail = if (current) "" else
                    "Display services update needed — could not download it " +
                        "(${manifestError ?: "no manifest"}). Check the tablet's connection, then " +
                        "tap Check again.",
            )
        }
    }

    /**
     * The "3D will not work correctly" sentence, or null when the services on this
     * tablet are at (or past) the pin. Reads the INSTALLED versions fresh, so after a
     * run it reflects what actually happened, not what was planned. [worthIt] can hold the
     * sentence back for a given set of stale services.
     */
    private fun servicesWarning(worthIt: (List<String>) -> Boolean = { true }): String? {
        if (!targetDevice) return null
        val pin = servicesPin ?: return null
        val installed = DisplayServices.SERVICE_ORDER.associateWith {
            ApkInstaller.installed(ctx, Catalog.serviceComponent(it, null))
        }
        val stale = DisplayServices.staleServices(installed, pin, manifest)
        if (stale.isEmpty() || !worthIt(stale)) return null
        val names = stale.mapNotNull { p -> ApkInstaller.androidName(ctx, p)?.let { p to it } }.toMap()
        return DisplayServices.staleWarning(stale, installed, pin, names)
    }

    /**
     * The one row note that has to survive: when a component's installed version
     * cannot be read, say so and say what the number on screen actually is.
     */
    private fun detailFor(c: Component, installed: Installed): String = when (installed) {
        is Installed.Opaque ->
            "The installed build's DisplayXR version is not readable — ${installed.shown} is the " +
                "${c.opaqueVersionLabel ?: "package"} version, which several DisplayXR releases " +
                "share. Installing the pinned build is safe; it is an upgrade or a reinstall, " +
                "never a downgrade Android would refuse."
        else -> ""
    }

    fun setOptIn(id: String, optIn: Boolean) {
        if (optIn == id in _state.value.optedIn) return
        Prefs.setOptIn(ctx, id, optIn)
        _state.update { it.copy(optedIn = if (optIn) it.optedIn + id else it.optedIn - id) }
        applyOptInGates()
        if (_state.value.phase == Phase.READY) {
            _state.update { it.copy(summary = plannedSummary()) }
        }
    }

    /**
     * Every opt-in row: SKIPPED when its box is not ticked, else planned (the
     * browser additionally through its pair gate below).
     */
    private fun applyOptInGates() {
        for (c in Catalog.OPT_IN) {
            if (c.id == "browser") {
                applyBrowserGate()
                continue
            }
            val row = _state.value.rows.firstOrNull { it.component.id == c.id } ?: continue
            if (row.status in TERMINAL_STATUSES || row.status in UNRESOLVABLE_STATUSES) continue
            if (c.id !in _state.value.optedIn) {
                setRow(c) {
                    it.copy(status = RowStatus.SKIPPED, detail = "Optional. Tap Install, or tick \"Include in Update all\".")
                }
            } else if (row.status == RowStatus.SKIPPED && row.asset != null) {
                setRow(c) { it.copy(status = plannedStatus(it.installed, it.pin ?: ""), detail = detailFor(c, it.installed)) }
            }
        }
    }

    // ----------------------------------------------------------- browser gate

    /**
     * Why the browser is refused, or null if it may be installed.
     *
     * versions.json is a MATCHED SET, not seven independent numbers. The browser
     * is the one component where pairing it with a runtime other than its pinned
     * one has a silent failure mode: every 3D tile renders BLACK, with no error
     * on screen and no error in the app, while the demos keep weaving perfectly —
     * so it reads as broken content, and people reinstall the wrong thing
     * (displayxr-runtime#1302, displayxr-browser#188).
     *
     * The comparison is made on the RUNTIME's version, which is readable and is
     * genuinely the DisplayXR release version — not on the browser's, which is
     * not (see [Installed]). Exact: a locally built runtime reporting
     * `2.20.1-14-gabc1234` is not the pinned runtime, and is the case that has
     * to be caught rather than tolerated.
     */
    private fun browserRefusal(runtimePin: String?): String? {
        if (runtimePin == null) return "There is no runtime pin, so there is no pair to match."
        return when (val rt = ApkInstaller.installed(ctx, Catalog.runtime)) {
            Installed.Absent ->
                "The runtime is not installed on this tablet. The browser is only ever installed " +
                    "as half of the pinned pair — install the runtime above first."

            is Installed.Opaque ->
                "The installed runtime's version could not be read, so the pair cannot be " +
                    "verified. The browser is not installed on an unverified pair."

            is Installed.Exact ->
                if (Versions.same(rt.version, runtimePin)) {
                    null
                } else {
                    "Refused: this tablet has runtime ${rt.version}, but the pinned pair is " +
                        "runtime ${Versions.strip(runtimePin)}. Installing the pinned browser " +
                        "against a runtime that is not its match renders ALL 3D content in the " +
                        "browser BLACK, with no error on screen, while every other app keeps " +
                        "weaving. Install the pinned runtime first, then run this again."
                }
        }
    }

    private fun notIncludedDetail(runtimeRow: RowState): String =
        "Not included: it needs runtime ${runtimeRow.pin?.let(Versions::strip) ?: "(not pinned)"}, and this " +
            "tablet has ${Versions.strip(runtimeRow.installed.label())}."

    private fun applyBrowserGate() {
        val browser = Catalog.COMPONENTS.first { it.id == "browser" }
        val snapshot = _state.value
        val runtimeRow = snapshot.rows.first { it.component.id == "runtime" }
        val row = snapshot.rows.first { it.component.id == browser.id }

        if (row.status in TERMINAL_STATUSES) return
        if (browser.id !in snapshot.optedIn) {
            setRow(browser) {
                it.copy(status = RowStatus.SKIPPED, detail = "Optional. Tap Install, or tick \"Include in Update all\".")
            }
            return
        }
        if (row.status in UNRESOLVABLE_STATUSES) return

        val refusal = browserRefusal(runtimeRow.pin)
        // The runtime leg of THIS run will make the pair whole, so the gate is deferred
        // rather than shown as a refusal the owner cannot act on.
        val runtimePlanned = runtimeRow.status in PLANNED_STATUSES
        if (offerInsteadOfRefuse(row.installed, Prefs.optIn(ctx, browser.id), runtimeRow.status)) {
            setRow(browser) { it.copy(status = RowStatus.SKIPPED, detail = notIncludedDetail(runtimeRow)) }
            return
        }
        setRow(browser) {
            val status = browserGateStatus(it.installed, it.pin ?: "", refusal, runtimePlanned)
            it.copy(
                status = status,
                detail = when {
                    status == RowStatus.BLOCKED -> refusal.orEmpty()
                    // Only a browser that is going to be installed waits for the runtime.
                    status in PLANNED_STATUSES && refusal != null ->
                        "Queued after the runtime; the pair is checked again at that point."
                    else -> detailFor(browser, it.installed)
                },
            )
        }
    }

    // ---------------------------------------------------------------- install

    /**
     * RETRY on a failed row, after a run or between runs. Found on the NP02J: a
     * browser download that died left no way back except relaunching the app.
     * Runs the same path as a full run, restricted to that one component.
     */
    fun retryRow(id: String) {
        val row = _state.value.rows.firstOrNull { it.component.id == id } ?: return
        if (!canRetry(row)) return
        val svc = row.component.service
        setRow(row.component) {
            it.copy(
                status = if (svc != null) servicePlannedStatus(it.installed, svc)
                else plannedStatus(it.installed, it.pin ?: ""),
                detail = "",
                progressPercent = -1,
            )
        }
        install(only = setOf(id))
    }

    /**
     * The Components tab's per-row Install / Update. The same run as Update all, restricted
     * to this component plus what it cannot go without, so the engine's order and gates are
     * the ones that apply:
     *  - a display service brings its pair: the two are one vendor release, and the engine
     *    refuses head tracking over a core whose update failed;
     *  - an app brings the runtime when the runtime is not installed (an app installed
     *    without a runtime only fails later, at startup);
     *  - the browser brings the runtime whenever the runtime is planned, because its pair
     *    gate is checked against the runtime that is on the device after that leg.
     * An opt-in component is ticked first (remembered, exactly as the old box did).
     */
    fun installComponent(id: String) {
        val phase = _state.value.phase
        if (phase != Phase.READY && phase != Phase.FINISHED) return
        val row = _state.value.rows.firstOrNull { it.component.id == id } ?: return
        val c = row.component
        if (c.optIn && id !in _state.value.optedIn) setOptIn(id, true)
        val rows = _state.value.rows
        val ids = linkedSetOf(id)
        if (Catalog.isService(c)) {
            ids += rows.filter { Catalog.isService(it.component) && it.status in PLANNED_STATUSES }
                .map { it.component.id }
        } else if (id != Catalog.runtime.id) {
            val rt = rows.firstOrNull { it.component.id == Catalog.runtime.id }
            if (rt != null && rt.status in PLANNED_STATUSES &&
                (rt.installed == Installed.Absent || id == "browser")
            ) ids += rt.component.id
        }
        if (_state.value.rows.none { it.component.id in ids && it.status in PLANNED_STATUSES }) return
        install(only = ids)
    }

    /** Ask the runtime's status provider again. Off the main thread; never on a timer. */
    fun checkRuntimeStatus() {
        viewModelScope.launch(Dispatchers.IO) {
            val probe = RuntimeStatusClient.probe(ctx)
            _state.update { it.copy(runtimeStatus = probe, rebootRequired = it.rebootRequired || RebootTracker.isPending(ctx)) }
        }
    }

    /** Whether a row offers RETRY: it failed, and there is something to fetch again. */
    fun canRetry(row: RowState): Boolean {
        val phase = _state.value.phase
        return row.status == RowStatus.FAILED &&
            (row.asset != null || row.component.service != null) &&
            (phase == Phase.READY || phase == Phase.FINISHED)
    }

    fun install(only: Set<String>? = null) {
        val phase = _state.value.phase
        if (phase == Phase.RUNNING || phase == Phase.RESOLVING) return

        // A run ends by opening the runtime, and it ends unattended after a long
        // download. Launching an app behind the keyguard is the documented crash
        // path for Model Viewer and Gaussian Splat (displayxr-runtime#1358), so
        // the run does not start into a locked screen either.
        if (keyguardLocked()) {
            _state.update {
                it.copy(
                    globalError = "Unlock the tablet before starting. This run ends by opening the " +
                        "runtime, and launching an app while the screen is locked crashes some " +
                        "demos (displayxr-runtime#1358)."
                )
            }
            return
        }

        // The services card is about the state before this run; every end of a run reads it again.
        _state.update { it.copy(phase = Phase.RUNNING, globalError = null, servicesWarning = null, summary = "Working…") }

        viewModelScope.launch(Dispatchers.IO) {
            var installedCount = 0
            var failedCount = 0
            // The two services are ONE vendor release. If device-service — the
            // package that carries the CNSDK core — failed, head tracking is not
            // installed over the old core: that update "changes nothing about 3D
            // prediction" while making the tablet look updated.
            var coreServiceFailed = false
            var runtimeInstalledNow = false

            for (c in _state.value.rows.map { it.component }) {
                if (only != null && c.id !in only) continue
                if (Catalog.isService(c) && c.packageName != DisplayServices.DEVICE_SERVICE && coreServiceFailed) {
                    val r = _state.value.rows.first { it.component.id == c.id }
                    if (r.status in PLANNED_STATUSES) {
                        setRow(c) {
                            it.copy(
                                status = RowStatus.FAILED,
                                detail = "Not installed, because the display service above did not. " +
                                    "The two are one vendor release and are installed as a pair.",
                            )
                        }
                        failedCount++
                    }
                    continue
                }

                if (c.optIn && c.id !in _state.value.optedIn) {
                    setRow(c) { it.copy(status = RowStatus.SKIPPED) }
                    continue
                }
                if (c.id == "browser") {
                    // Re-evaluated here, not only at planning time: the runtime
                    // leg may just have changed the answer, in either direction.
                    // A browser already at its pin is not installed, so it is never refused.
                    val runtimePin = _state.value.rows.first { it.component.id == "runtime" }.pin
                    val refusal = browserRefusal(runtimePin)
                    val b = _state.value.rows.first { it.component.id == c.id }
                    val runtimeRow = _state.value.rows.first { it.component.id == "runtime" }
                    if (offerInsteadOfRefuse(b.installed, Prefs.optIn(ctx, c.id), runtimeRow.status)) {
                        setRow(c) { it.copy(status = RowStatus.SKIPPED, detail = notIncludedDetail(runtimeRow)) }
                        continue
                    }
                    val status = browserGateStatus(b.installed, b.pin ?: "", refusal, runtimePlanned = false)
                    if (status == RowStatus.BLOCKED) {
                        setRow(c) { it.copy(status = RowStatus.BLOCKED, detail = refusal.orEmpty()) }
                        failedCount++
                        continue
                    }
                    setRow(c) { it.copy(status = status) }
                }

                val row = _state.value.rows.first { it.component.id == c.id }
                val asset = row.asset
                val svc = c.service
                if ((asset == null && svc == null) || row.status !in PLANNED_STATUSES) continue

                val fileName = svc?.fileName ?: asset!!.name
                val url = svc?.url ?: asset!!.url
                val expected = svc?.size ?: asset!!.size
                val apk = File(ctx.cacheDir, fileName)
                apk.delete()

                try {
                    setRow(c) { it.copy(status = RowStatus.DOWNLOADING, progressPercent = 0, detail = fileName) }
                    Net.download(
                        url = url,
                        name = fileName,
                        dest = apk,
                        // The release API's (or services manifest's) size is what the file must
                        // end up; it also gives progress a denominator when the server omits one.
                        expectedSize = expected,
                        onRetry = { attempt, f, have ->
                            setRow(c) {
                                it.copy(
                                    detail = "$fileName\nConnection dropped at ${have / (1024 * 1024)} MB " +
                                        "(${f.message?.substringBefore('.')}). Resuming — attempt ${attempt + 1}.",
                                )
                            }
                        },
                    ) { got, total ->
                        val pct = if (total > 0) ((got * 100) / total).toInt() else -1
                        setRow(c) { it.copy(progressPercent = pct) }
                    }

                    // A display service is an update to a BUILT-IN app, from a host that is
                    // not a trust boundary: the bytes must be the manifest's (size + sha256)
                    // and the archive must be the pinned package, versionCode and vendor key.
                    if (svc != null) {
                        setRow(c) {
                            it.copy(
                                progressPercent = -1,
                                detail = "Checking $fileName — size, sha256 and signing certificate…",
                            )
                        }
                        DisplayServices.verifyFile(apk, svc)
                        val id = ApkInstaller.archiveIdentity(ctx, apk)
                        DisplayServices.archiveProblem(svc, id.packageName, id.versionCode, id.signers, id.signerProblem)?.let { why ->
                            apk.delete()
                            throw ServiceVerificationException(why)
                        }
                    }
                } catch (e: IOException) {
                    apk.delete()
                    // The remembered file may have been replaced: look it up again next time.
                    if (svc == null) row.pin?.let { tag -> assetCache.forget(c, tag) }
                    setRow(c) {
                        it.copy(
                            status = RowStatus.FAILED,
                            progressPercent = -1,
                            detail = e.message ?: "the download failed",
                        )
                    }
                    failedCount++
                    if (svc != null && c.packageName == DisplayServices.DEVICE_SERVICE) coreServiceFailed = true
                    if (c.id == "runtime") {
                        stopRun(
                            "The runtime could not be downloaded, so nothing after it was " +
                                "attempted — every app on this list needs it."
                        )
                        return@launch
                    }
                    continue
                }

                // Authoritative application id, read out of the archive rather
                // than trusted from the table.
                val pkg = ApkInstaller.packageOfArchive(ctx, apk) ?: c.packageName

                setRow(c) {
                    it.copy(
                        status = RowStatus.INSTALLING,
                        progressPercent = -1,
                        detail = "Confirm the install on screen…",
                    )
                }
                val outcome = ApkInstaller.install(ctx, apk, pkg, deleteAfterStaging = true) { confirm ->
                    // The whole point of the watchdog: stop claiming there is
                    // something on screen to confirm once there demonstrably is not.
                    when (confirm) {
                        ConfirmationWatchdog.State.STALLED -> setRow(c) {
                            it.copy(
                                status = RowStatus.CONFIRM_STALLED,
                                detail = "Android has not answered. If one of its dialogs is " +
                                    "open, answer it. Otherwise tap RETRY below to ask again.",
                            )
                        }

                        ConfirmationWatchdog.State.RAISED -> setRow(c) {
                            it.copy(status = RowStatus.INSTALLING, detail = "Confirm the install on screen…")
                        }

                        ConfirmationWatchdog.State.CHECKING -> setRow(c) {
                            it.copy(
                                status = RowStatus.INSTALLING,
                                detail = "Android is checking and installing it. This can take a minute…",
                            )
                        }

                        else -> Unit
                    }
                }
                apk.delete()

                // See rebootRequired on UiState. A service replaced under a running system
                // can leave the lens-controller HAL wedged: every app weaves and tracks, the
                // runtime and the SDK both report 3D on, and the glass stays flat 2D until a
                // reboot power-cycles the HAL (android-bundle/INSTALL.md, "Reboot. It is not
                // optional"). On success only: a service that did not change needs no reboot.
                // Stored BEFORE the wait below, which has no time limit: an owner who closes
                // this app on Android's "App installed" screen still gets the reminder. Asked
                // for only once the run has ended (UiState.restartDue).
                if (svc != null && outcome is InstallOutcome.Success) {
                    RebootTracker.markPending(ctx)
                    _state.update { it.copy(rebootRequired = true) }
                }

                // Serialise on the screen, not only on the session. On the NP02J a
                // built-in-app update ends on Android's "App installed — DONE / OPEN"
                // screen, which stays on top of this app; raising the next confirmation
                // under it is how a confirmation goes missing. So get back on top, and
                // do not open the next session until this app is really in front.
                ApkInstaller.bringToFront(ctx)
                awaitForeground(c)

                when (outcome) {
                    is InstallOutcome.Success -> {
                        installedCount++
                        setRow(c) {
                            it.copy(
                                status = RowStatus.DONE,
                                installed = ApkInstaller.installed(ctx, c),
                                detail = if (svc != null) "Installed. Reboot when the run finishes." else "Installed.",
                            )
                        }
                        if (c.id == "runtime") runtimeInstalledNow = true
                    }

                    is InstallOutcome.Failure -> {
                        failedCount++
                        if (svc != null && c.packageName == DisplayServices.DEVICE_SERVICE) coreServiceFailed = true
                        setRow(c) { it.copy(status = RowStatus.FAILED, detail = failureText(c, outcome)) }
                        if (c.id == "runtime") {
                            stopRun(
                                "The runtime did not install, so nothing after it was attempted — " +
                                    "an app installed without a runtime only fails later, at startup."
                            )
                            return@launch
                        }
                    }
                }
            }

            val runtimePresent = ApkInstaller.installed(ctx, Catalog.runtime) != Installed.Absent
            // Read back from the device, not from this run's bookkeeping: a run that
            // installed everything else but left a factory core must not read as done.
            val warning = servicesWarning()
            _state.update { s ->
                s.copy(
                    phase = Phase.FINISHED,
                    servicesWarning = warning,
                    summary = RunEnd.summary(
                        installedCount = installedCount,
                        failedCount = failedCount,
                        servicesWarning = warning != null,
                        runtimePresent = runtimePresent,
                        runtimeInstalledNow = runtimeInstalledNow,
                        rebootRequired = s.rebootRequired,
                    ),
                )
            }
            // Only a run that installed or updated the RUNTIME opens it (footer_launch_once):
            // an app update leaves the runtime as it was, and the summary says exactly that.
            // A runtime that is still unopened for some other reason is Home's "Open the
            // runtime once" button, driven by the status provider.
            if (runtimePresent && RunEnd.opensRuntime(runtimeInstalledNow)) launchRuntimeOnceWhenUnlocked()
            checkRuntimeStatus()
        }
    }

    /**
     * Wait until this app's activity is resumed again. Returns at once in the normal
     * case; otherwise the row tells the owner exactly what to tap, because Android's
     * "App installed" screen offers OPEN as well, and OPEN leaves this app behind.
     * Deliberately unbounded: the run is paused on a visible, named action, not a
     * spinner, and proceeding under that screen is the failure being avoided.
     */
    private suspend fun awaitForeground(c: Component) {
        if (Foreground.activity != null) return
        // Give the bring-to-front a moment before asking a person to do it.
        repeat(6) {
            delay(500)
            if (Foreground.activity != null) return
        }
        val before = _state.value.rows.first { it.component.id == c.id }.detail
        setRow(c) {
            it.copy(
                detail = "Android is showing its \"App installed\" screen on top of this app. " +
                    "Tap DONE (not OPEN) to continue — the next package waits for it.",
            )
        }
        while (Foreground.activity == null) delay(500)
        setRow(c) { it.copy(detail = before) }
    }

    private fun failureText(c: Component, f: InstallOutcome.Failure): String = when {
        f.signatureMismatch ->
            "${f.message}\n\n${c.displayName} is already installed from a build signed with a " +
                "different key, and Android never upgrades across that. The fix drops that app's " +
                "data, so it is yours to make, not this installer's: Settings → Apps → " +
                "${c.displayName} → Uninstall, then run this again. (The uninstall is not offered " +
                "as a button here: on this tablet's OEM build the uninstall dialog opens and " +
                "closes again immediately without doing anything, so a button would be a lie.)"

        f.neverConfirmed -> f.message
        f.aborted -> "Cancelled at the Android confirmation dialog. Nothing was changed; run it again to retry."
        f.storageFull -> "${f.message}\n\nFree some space and retry."
        else -> "Android could not finish this install. Tap Retry.\n\nDetails for support: ${f.message}"
    }

    private fun stopRun(why: String) {
        val warning = servicesWarning()
        _state.update { it.copy(phase = Phase.FINISHED, globalError = why, servicesWarning = warning, summary = "Stopped.") }
    }

    // ----------------------------------------------- confirmation plumbing

    /** RETRY on a stalled row. */
    fun retryConfirmation() = ApkInstaller.retryConfirmation()

    /**
     * Called when the activity regains the foreground. A confirmation intent
     * started while this app was not foreground can be dropped as a background
     * activity start, so a stalled one is re-raised the moment there is a real
     * foreground activity to start it from.
     */
    fun onForeground() = ApkInstaller.onForeground()

    /** Called when the activity loses the foreground, normally to the confirmation itself. */
    fun onBackground() = ApkInstaller.onBackground()

    // ------------------------------------------------------------- keyguard

    fun keyguardLocked(): Boolean =
        ctx.getSystemService(KeyguardManager::class.java)?.isKeyguardLocked == true

    /**
     * Step 1 of android-bundle/INSTALL.md, and the most common virgin-install
     * failure.
     *
     * Uninstalling the runtime deregisters its `OpenXRRuntimeBroker`
     * ContentProvider, and Android's FLAG_STOPPED keeps it unresolvable until
     * the app has been opened at least once. Skip this and EVERY OpenXR app dies
     * at instance creation with XR_ERROR_RUNTIME_UNAVAILABLE. Nothing clears it
     * at boot.
     *
     * At the END of the pass on purpose: starting another app's activity puts
     * this installer in the background, and the per-package confirmation dialogs
     * for anything still queued would then stack on top of the runtime's
     * dashboard. Position does not matter for FLAG_STOPPED — only that it
     * happens before any OpenXR app is launched.
     *
     * And it WAITS for an unlocked screen. A run that ends after a long download
     * ends unattended; launching behind the keyguard is the documented crash
     * path for Model Viewer and Gaussian Splat (displayxr-runtime#1358). Polling
     * one boolean every 2 s beats a dynamic ACTION_USER_PRESENT receiver here:
     * the receiver dies with the process, and this is only ever armed while the
     * app is alive and in the foreground anyway.
     */
    private fun launchRuntimeOnceWhenUnlocked() {
        if (!keyguardLocked()) {
            launchRuntimeOnce()
            return
        }
        _state.update {
            it.copy(
                awaitingUnlock = true,
                summary = "Waiting for you to unlock the tablet before opening the runtime — " +
                    "launching an app behind the lockscreen crashes some demos.",
            )
        }
        viewModelScope.launch {
            val deadline = System.currentTimeMillis() + UNLOCK_WAIT_MS
            while (System.currentTimeMillis() < deadline) {
                delay(2_000)
                if (!keyguardLocked()) {
                    _state.update { it.copy(awaitingUnlock = false) }
                    launchRuntimeOnce()
                    return@launch
                }
            }
            _state.update {
                it.copy(
                    awaitingUnlock = false,
                    globalError = "The tablet stayed locked, so the runtime was not opened. " +
                        "OPEN THE \"DisplayXR\" APP ONCE before launching anything else, or every " +
                        "app will fail at startup with XR_ERROR_RUNTIME_UNAVAILABLE.",
                )
            }
        }
    }

    /** Open the runtime now. Also wired to a button, for when the wait timed out. */
    fun launchRuntimeOnce() {
        val intent = ctx.packageManager.getLaunchIntentForPackage(Catalog.RUNTIME_PACKAGE)
        if (intent == null) {
            _state.update {
                it.copy(
                    globalError = "Could not open the runtime automatically. OPEN THE \"DisplayXR\" " +
                        "APP ONCE by hand before launching anything else, or every app will fail " +
                        "at startup with XR_ERROR_RUNTIME_UNAVAILABLE."
                )
            }
            return
        }
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        runCatching { ctx.startActivity(intent) }.onFailure { t ->
            _state.update { s ->
                s.copy(
                    globalError = "Could not open the runtime automatically (${t.message}). " +
                        "Open the \"DisplayXR\" app once by hand before launching anything else."
                )
            }
        }
    }

    // ------------------------------------------------------------------ misc

    /**
     * Whether the RUNTIME holds SYSTEM_ALERT_WINDOW, or null when it cannot be read.
     *
     * `Settings.canDrawOverlays()` answers for the CALLER, which is useless here —
     * the app-op that matters belongs to the runtime. Reading another package's
     * app-op needs GET_APP_OPS_STATS (signature/privileged), so on most devices
     * this returns null and the UI says so rather than guessing.
     */
    fun runtimeOverlayGranted(): Boolean? {
        val uid = try {
            @Suppress("DEPRECATION")
            ctx.packageManager.getPackageUid(Catalog.RUNTIME_PACKAGE, 0)
        } catch (e: Exception) {
            return null
        }
        val ops = ctx.getSystemService(AppOpsManager::class.java) ?: return null
        return try {
            ops.unsafeCheckOpNoThrow(
                AppOpsManager.OPSTR_SYSTEM_ALERT_WINDOW,
                uid,
                Catalog.RUNTIME_PACKAGE,
            ) == AppOpsManager.MODE_ALLOWED
        } catch (t: Throwable) {
            null
        }
    }

    fun refreshInstalledVersions() {
        if (_state.value.phase == Phase.RUNNING) return
        _state.update { s ->
            s.copy(rows = s.rows.map { it.copy(installed = ApkInstaller.installed(ctx, it.component)) })
        }
    }

    /** Atomic per-row edit. Every status the UI shows goes through here. */
    private fun setRow(c: Component, f: (RowState) -> RowState) {
        _state.update { s ->
            s.copy(rows = s.rows.map { if (it.component.id == c.id) f(it) else it })
        }
    }

    private fun plannedSummary(): String {
        val s = _state.value
        val todo = s.rows.count { it.status in PLANNED_STATUSES }
        val problems = s.rows.count { ComponentsModel.needsAttentionBeforeRun(it) }
        return buildString {
            append(
                if (todo == 0) "Nothing to install — everything pinned is already current"
                else "$todo to install or update"
            )
            if (problems > 0) append("  •  $problems need attention")
            append(". Android confirms each package separately.")
        }
    }

    private companion object {
        const val UNLOCK_WAIT_MS = 10 * 60 * 1000L

        val UNRESOLVABLE_STATUSES =
            setOf(RowStatus.MISSING, RowStatus.UNRESOLVED, RowStatus.NOT_PINNED)
        val TERMINAL_STATUSES = setOf(
            RowStatus.DONE, RowStatus.FAILED, RowStatus.DOWNLOADING,
            RowStatus.INSTALLING, RowStatus.CONFIRM_STALLED,
        )
    }
}
