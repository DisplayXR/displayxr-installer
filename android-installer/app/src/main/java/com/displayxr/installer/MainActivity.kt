package com.displayxr.installer

import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.res.ColorStateList
import android.graphics.drawable.GradientDrawable
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.View
import android.view.WindowManager
import android.widget.TextView
import androidx.activity.viewModels
import androidx.appcompat.app.AlertDialog
import androidx.appcompat.app.AppCompatActivity
import androidx.core.content.ContextCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.lifecycleScope
import androidx.lifecycle.repeatOnLifecycle
import com.displayxr.installer.databinding.ActivityMainBinding
import com.displayxr.installer.databinding.RowComponentBinding
import com.displayxr.installer.databinding.RowFactBinding
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

class MainActivity : AppCompatActivity() {

    private lateinit var ui: ActivityMainBinding
    private val vm: InstallerViewModel by viewModels()

    /** component id -> its row views, created once and updated in place. */
    private val rowViews = LinkedHashMap<String, RowComponentBinding>()

    /** The listing-only "Leia display plug-in" row (it ships inside the runtime APK, ADR-038). */
    private var pluginRow: RowComponentBinding? = null

    private enum class Tab { HOME, COMPONENTS }

    private var tab = Tab.HOME
    private var filter = Filter.ALL

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        ui = ActivityMainBinding.inflate(layoutInflater)
        setContentView(ui.root)
        Foreground.appContext = applicationContext

        savedInstanceState?.getString(K_TAB)?.let { name -> Tab.values().firstOrNull { it.name == name }?.let { tab = it } }
        savedInstanceState?.getString(K_FILTER)?.let { name -> Filter.values().firstOrNull { it.name == name }?.let { filter = it } }

        ui.errorRetry.setOnClickListener { vm.refresh() }
        ui.servicesRetry.setOnClickListener { vm.refresh() }
        ui.unknownSourcesBtn.setOnClickListener { openUnknownSourcesSettings() }
        ui.overlayBtn.setOnClickListener { openRuntimeOverlaySettings() }
        ui.runtimeLaunchBtn.setOnClickListener { vm.launchRuntimeOnce() }
        ui.licensesBtn.setOnClickListener { showLicenses() }
        // "Check my setup": the same re-read as Check again (pins, installed versions,
        // display services) plus the runtime's status. Nothing runs on a timer.
        ui.checkSetupBtn.setOnClickListener {
            if (vm.state.value.phase == Phase.RUNNING) vm.checkRuntimeStatus() else vm.refresh()
        }

        ui.tabHome.setOnClickListener { showTab(Tab.HOME) }
        ui.tabComponents.setOnClickListener { showTab(Tab.COMPONENTS) }
        ui.filterAll.setOnClickListener { setFilter(Filter.ALL) }
        ui.filterInstalled.setOnClickListener { setFilter(Filter.INSTALLED) }
        ui.filterUpdates.setOnClickListener { setFilter(Filter.UPDATES) }

        ui.factRecognised.label.setText(R.string.fact_recognised)
        ui.fact3dOn.label.setText(R.string.fact_3d_on)
        ui.factSeesYou.label.setText(R.string.fact_sees_you)

        ui.installBtn.setOnClickListener {
            val s = vm.state.value
            when {
                s.phase == Phase.RESOLVING || s.phase == Phase.RUNNING -> Unit
                // "Check again" must not start a run. With nothing to install the
                // run would still fire the launch-once step, which yanks the
                // screen over to the runtime's dashboard for no reason.
                s.phase == Phase.READY && s.rows.any { it.status in PLANNED_STATUSES } -> vm.install()
                else -> vm.refresh()
            }
        }

        showTab(tab)

        lifecycleScope.launch {
            repeatOnLifecycle(Lifecycle.State.STARTED) {
                vm.state.collect { render(it) }
            }
        }

        if (vm.state.value.phase == Phase.IDLE) vm.refresh()
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putString(K_TAB, tab.name)
        outState.putString(K_FILTER, filter.name)
    }

    private fun showTab(t: Tab) {
        tab = t
        ui.homePane.visibility = if (t == Tab.HOME) View.VISIBLE else View.GONE
        ui.componentsPane.visibility = if (t == Tab.COMPONENTS) View.VISIBLE else View.GONE
        ui.tabHome.isSelected = t == Tab.HOME
        ui.tabComponents.isSelected = t == Tab.COMPONENTS
    }

    private fun setFilter(f: Filter) {
        filter = f
        render(vm.state.value)
    }

    override fun onResume() {
        super.onResume()
        // Two reasons this matters beyond bookkeeping:
        //  - ApkInstaller starts the confirmation intent FROM the resumed
        //    activity when there is one. A background activity start can be
        //    dropped silently, which is a candidate cause of the K68's stall.
        //  - A confirmation already reported stalled is re-raised here, so
        //    coming back to the app is itself a recovery.
        Foreground.activity = this
        vm.onForeground()

        // The two things the owner can change while this app is in the
        // background are the unknown-sources allowance and the runtime's overlay
        // app-op, so both are re-read here rather than cached from onCreate.
        renderPermissionCards()
        vm.refreshInstalledVersions()
        // Opening the app (or coming back to it) is one of the two moments Home is checked;
        // the other is "Check my setup". The status call is local and cheap.
        vm.checkRuntimeStatus()
    }

    override fun onPause() {
        if (Foreground.activity === this) Foreground.activity = null
        // A rotation pauses this activity too, and nothing covers it then.
        if (!isChangingConfigurations) vm.onBackground()
        super.onPause()
    }

    // ------------------------------------------------------------------- UI

    private fun render(s: UiState) {
        ui.errorCard.visibility = if (s.globalError == null) View.GONE else View.VISIBLE
        ui.errorText.text = s.globalError.orEmpty()
        ui.rebootCard.visibility = if (s.restartDue) View.VISIBLE else View.GONE
        // The same card where the run ends: a restart is easy to miss on the other tab.
        ui.componentsRebootCard.visibility = if (s.restartDue) View.VISIBLE else View.GONE
        ui.licensesBtn.visibility = if (s.serviceLicenses.isNotEmpty()) View.VISIBLE else View.GONE

        // The services card: DisplayXR is (or will be) installed, but on display services
        // older than the pin 3D does not work correctly. Never allowed to be missed.
        ui.servicesCard.visibility = if (s.servicesWarning == null) View.GONE else View.VISIBLE
        ui.servicesText.text = s.servicesWarning.orEmpty()
        ui.servicesRetry.isEnabled = s.phase != Phase.RUNNING && s.phase != Phase.RESOLVING

        renderComponents(s)

        // A run can take many minutes on a large download, and this app must stay
        // foreground across it: that is both how the confirmation intents get a
        // legal activity start, and the simplest defence against the OEM's
        // CpuFreezerManagerServiceV2, which targets apps that are not.
        if (s.phase == Phase.RUNNING || s.awaitingUnlock) {
            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        } else {
            window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        }

        // Only while the runtime has never been opened (Home's own signal) or a run is waiting
        // to open it: once it has run, the step is done, whoever did it.
        ui.runtimeLaunchBtn.visibility =
            if (HomeStatus.showOpenRuntimeButton(s.runtimeStatus, s.awaitingUnlock)) View.VISIBLE else View.GONE

        val planned = ComponentsModel.updateCount(s.rows)
        ui.installBtn.isEnabled = when (s.phase) {
            Phase.RESOLVING, Phase.RUNNING -> false
            else -> true
        }
        ui.installBtn.text = when (s.phase) {
            Phase.RESOLVING -> "Checking versions…"
            Phase.RUNNING -> "Installing…"
            Phase.FINISHED -> getString(R.string.btn_check_again)
            Phase.IDLE -> if (s.globalError != null) getString(R.string.btn_retry) else "Check versions"
            Phase.READY ->
                if (planned == 0) getString(R.string.btn_check_again)
                // "Update all" runs the engine's one flow over every planned row, in its own
                // order (display services, runtime, apps). On a tablet that is missing part of
                // the stack that flow also installs it, and the label says so.
                // The total size is there because the browser, a large download, is included
                // unless the owner unticks it, and its row can be scrolled out of sight.
                else {
                    val label =
                        if (ComponentsModel.includesNewInstalls(s.rows)) getString(R.string.btn_install_update_all, planned)
                        else getString(R.string.btn_update_all, planned)
                    ComponentsModel.plannedDownloadMb(s.rows)
                        ?.let { getString(R.string.btn_with_download_size, label, it) } ?: label
                }
        }

        ui.componentsBadge.visibility = if (planned > 0) View.VISIBLE else View.GONE
        ui.componentsBadge.text = planned.toString()

        ui.pinSource.text = buildString {
            append(s.pinSource)
            if (s.summary.isNotBlank()) {
                if (isNotEmpty()) append("\n")
                append(s.summary)
            }
        }

        renderPermissionCards()
        // After the cards: whether anything needs attention is read from them.
        val attention = anyAttention(s)
        ui.attentionNone.visibility = if (attention) View.GONE else View.VISIBLE
        renderHome(s, attention)
    }

    // ----------------------------------------------------------------- Home

    /** What Android calls the display services in its install prompt. Does not change while we run. */
    private val serviceNames: Map<String, String> by lazy {
        DisplayServices.SERVICE_ORDER.mapNotNull { p -> ApkInstaller.androidName(this, p)?.let { p to it } }.toMap()
    }

    private fun renderHome(s: UiState, anyAttention: Boolean) {
        val facts = HomeStatus.withReadiness(
            HomeStatus.facts(s.runtimeStatus, s.restartDue, s.targetDevice),
            allInstalled = ComponentsModel.allInstalled(s.rows),
            // A restart that is not asked for yet (a run is going on) still rules out "Ready".
            anyAttention = anyAttention || s.rebootRequired,
        )

        val (title, color) = when (facts.verdict) {
            Verdict.WORKING -> R.string.verdict_working to R.color.dxr_ok
            Verdict.OFF -> R.string.verdict_off to R.color.dxr_warn
            Verdict.RESTART_NEEDED -> R.string.verdict_restart to R.color.dxr_error
            Verdict.READY -> R.string.verdict_ready to R.color.dxr_ok
            Verdict.UNKNOWN -> R.string.verdict_unknown to R.color.dxr_muted
        }
        ui.verdictTitle.setText(title)
        ui.verdictTitle.setTextColor(ContextCompat.getColor(this, color))

        val model = Build.MODEL ?: "This device"
        val services = s.rows.filter { Catalog.isService(it.component) }
            .associate { it.component.packageName to it.installed }
        val line = DisplayServices.installedLine(services, serviceNames)
        ui.verdictSubtitle.text = when {
            line != null -> getString(R.string.subtitle_services, model, line)
            s.targetDevice -> getString(R.string.subtitle_services, model, "display services not read yet")
            else -> getString(R.string.subtitle_no_services, model)
        }

        renderFact(ui.factRecognised, facts.recognised)
        val ready = facts.verdict == Verdict.READY
        renderFact(ui.fact3dOn, facts.threeDOn, ready)
        renderFact(ui.factSeesYou, facts.seesYou, ready)

        val hint = when (facts.hint) {
            StatusHint.NONE -> null
            StatusHint.RUNTIME_NOT_INSTALLED -> getString(R.string.hint_runtime_not_installed)
            StatusHint.OPEN_RUNTIME_ONCE -> getString(R.string.hint_open_runtime_once)
            StatusHint.REFUSED -> getString(R.string.hint_refused)
            StatusHint.UNREADABLE ->
                getString(R.string.hint_unreadable, (s.runtimeStatus as? StatusProbe.Failed)?.why ?: "no reply")
            StatusHint.UPDATE_RUNTIME -> getString(R.string.hint_update_runtime)
            StatusHint.OPEN_A_3D_APP -> getString(R.string.hint_open_a_3d_app)
        }
        ui.statusHint.visibility = if (hint == null) View.GONE else View.VISIBLE
        ui.statusHint.text = hint.orEmpty()

        renderAttentionRows(s)
    }

    private fun renderFact(b: RowFactBinding, f: Fact, ready: Boolean = false) {
        val (text, color) = when (f) {
            Fact.YES -> R.string.fact_yes to R.color.dxr_ok
            Fact.NO -> R.string.fact_no to R.color.dxr_warn
            Fact.UNKNOWN -> (if (ready) R.string.fact_in_a_3d_app else R.string.fact_unknown) to R.color.dxr_muted
            Fact.AFTER_RESTART -> R.string.fact_after_restart to R.color.dxr_warn
        }
        b.value.setText(text)
        b.value.setTextColor(ContextCompat.getColor(this, color))
    }

    /**
     * One line per row the owner has to act on ([ComponentsModel.needsAttention]): refused,
     * unresolvable, failed or stalled. A build newer than the pin is not one; its row says so.
     */
    private fun attentionRows(s: UiState): List<RowState> =
        s.rows.filter { ComponentsModel.needsAttention(it) }

    private fun anyAttention(s: UiState): Boolean =
        s.globalError != null || s.restartDue || s.servicesWarning != null ||
            !packageManager.canRequestPackageInstalls() || attentionRows(s).isNotEmpty() ||
            ui.runtimeLaunchBtn.visibility == View.VISIBLE || ui.overlayCard.visibility == View.VISIBLE

    private fun renderAttentionRows(s: UiState) {
        val rows = attentionRows(s)
        val box = ui.attentionRows
        box.removeAllViews()
        for (row in rows) {
            val (label, color) = statusLabel(row)
            val tv = TextView(this).apply {
                text = buildString {
                    append(row.component.displayName).append(" — ").append(label)
                    if (row.detail.isNotBlank()) append("\n").append(row.detail)
                }
                textSize = 13f
                setTextColor(ContextCompat.getColor(this@MainActivity, color))
                setBackgroundResource(R.drawable.card_bg)
                val pad = dp(14)
                setPadding(pad, pad, pad, pad)
                setOnClickListener { showTab(Tab.COMPONENTS) }
            }
            box.addView(tv)
            (tv.layoutParams as? android.widget.LinearLayout.LayoutParams)?.bottomMargin = dp(12)
        }
    }

    // ----------------------------------------------------------- Components

    private fun renderComponents(s: UiState) {
        val planned = ComponentsModel.updateCount(s.rows)
        ui.filterUpdates.text = getString(R.string.filter_updates, planned)
        ui.filterAll.isSelected = filter == Filter.ALL
        ui.filterInstalled.isSelected = filter == Filter.INSTALLED
        ui.filterUpdates.isSelected = filter == Filter.UPDATES

        var platformShown = 0
        var appsShown = 0
        for (row in s.rows) {
            val shown = ComponentsModel.matches(row, filter)
            val b = renderRow(row, s)
            b.root.visibility = if (shown) View.VISIBLE else View.GONE
            if (shown) {
                if (ComponentsModel.isPlatform(row.component)) platformShown++ else appsShown++
            }
            // The plug-in row sits right under the runtime, and follows its visibility under
            // "Installed" (it is installed exactly when the runtime is).
            if (row.component.id == Catalog.runtime.id) {
                val p = pluginRow()
                val pShown = filter == Filter.ALL || (filter == Filter.INSTALLED && row.installed !is Installed.Absent)
                p.root.visibility = if (pShown) View.VISIBLE else View.GONE
                if (pShown) platformShown++
            }
        }
        ui.groupDisplayxrTitle.visibility = if (platformShown > 0) View.VISIBLE else View.GONE
        ui.groupAppsTitle.visibility = if (appsShown > 0) View.VISIBLE else View.GONE
    }

    /** The Leia display plug-in: listed so the owner sees it exists, with no action. */
    private fun pluginRow(): RowComponentBinding = pluginRow ?: run {
        val runtimeIdx = rowViews[Catalog.runtime.id]?.let { ui.groupDisplayxr.indexOfChild(it.root) } ?: -1
        val b = RowComponentBinding.inflate(layoutInflater, ui.groupDisplayxr, false)
        ui.groupDisplayxr.addView(b.root, if (runtimeIdx >= 0) runtimeIdx + 1 else ui.groupDisplayxr.childCount)
        b.name.setText(R.string.leia_plugin_name)
        b.versions.setText(R.string.part_of_runtime)
        setChip(b.chip, getString(R.string.part_of_runtime), R.color.dxr_info)
        b.actions.visibility = View.GONE
        pluginRow = b
        b
    }

    private fun renderRow(row: RowState, s: UiState): RowComponentBinding {
        val b = rowViews.getOrPut(row.component.id) {
            val parent = if (ComponentsModel.isPlatform(row.component)) ui.groupDisplayxr else ui.groupApps
            RowComponentBinding.inflate(layoutInflater, parent, true)
        }

        b.name.text = row.component.displayName
        b.versions.text = ComponentsModel.versionLine(row)

        // The app's own icon, when it is installed and has one. Nothing is fetched.
        val icon = if (row.installed is Installed.Absent || Catalog.isService(row.component)) null
        else runCatching { packageManager.getApplicationIcon(row.component.packageName) }.getOrNull()
        b.icon.visibility = if (icon != null) View.VISIBLE else View.GONE
        b.icon.setImageDrawable(icon)

        val (chipText, chipColor) = chipLabel(ComponentsModel.chip(row))
        setChip(b.chip, chipText, chipColor)

        // The engine's detail for this row (progress, a refusal and its reason, a failure,
        // an unreadable version) keeps showing: it is the explanation behind the chip.
        val (label, color) = statusLabel(row)
        val detail = buildString {
            if (row.status in DETAIL_LABEL_STATUSES) append(label)
            if (row.detail.isNotBlank()) {
                if (isNotEmpty()) append("\n")
                append(row.detail)
            }
            if (ComponentsModel.showsBrowserSizeNote(row)) {
                if (isNotEmpty()) append("\n")
                append(getString(R.string.browser_size_note))
            }
        }
        b.status.visibility = if (detail.isBlank()) View.GONE else View.VISIBLE
        b.status.text = detail
        b.status.setTextColor(ContextCompat.getColor(this, color))

        when {
            row.status == RowStatus.DOWNLOADING && row.progressPercent >= 0 -> {
                b.progress.visibility = View.VISIBLE
                b.progress.isIndeterminate = false
                b.progress.progress = row.progressPercent
            }

            row.status == RowStatus.INSTALLING || row.status == RowStatus.RESOLVING -> {
                b.progress.visibility = View.VISIBLE
                b.progress.isIndeterminate = true
            }

            else -> b.progress.visibility = View.GONE
        }

        // Opt-in rows keep the old box's meaning: ticked = included in Update all. Unticking
        // an installed one stops updating it; nothing is ever uninstalled from here.
        val idle = s.phase == Phase.READY || s.phase == Phase.FINISHED
        if (row.component.optIn) {
            b.optIn.visibility = View.VISIBLE
            b.optIn.setOnCheckedChangeListener(null)
            b.optIn.isChecked = row.component.id in s.optedIn
            b.optIn.isEnabled = s.phase != Phase.RUNNING
            b.optIn.setOnCheckedChangeListener { _, checked -> vm.setOptIn(row.component.id, checked) }
        } else {
            b.optIn.visibility = View.INVISIBLE
            b.optIn.setOnCheckedChangeListener(null)
        }

        // There is deliberately NO uninstall action: it was once offered on the strength of a
        // version comparison the code could not make, and on this OEM build the uninstall
        // dialog opens and closes again in the same second without doing anything.
        val launchable = row.installed !is Installed.Absent &&
            packageManager.getLaunchIntentForPackage(row.component.packageName) != null
        val action = ComponentsModel.action(row, idle, vm.canRetry(row), launchable)
        val (actionText, onClick) = when (action) {
            RowAction.NONE -> null to null
            RowAction.RETRY_CONFIRM -> getString(R.string.btn_retry_confirm) to { vm.retryConfirmation() }
            RowAction.RETRY -> getString(R.string.btn_retry_download) to { vm.retryRow(row.component.id) }
            RowAction.UPDATE -> getString(R.string.btn_update) to { vm.installComponent(row.component.id) }
            RowAction.INSTALL -> getString(R.string.btn_install_one) to { vm.installComponent(row.component.id) }
            RowAction.OPEN -> getString(R.string.btn_open) to { openApp(row.component) }
        }
        if (actionText == null || onClick == null) {
            b.action.visibility = View.GONE
            b.action.setOnClickListener(null)
        } else {
            b.action.visibility = View.VISIBLE
            b.action.text = actionText
            b.action.setOnClickListener { onClick() }
        }
        b.actions.visibility =
            if (row.component.optIn || action != RowAction.NONE) View.VISIBLE else View.GONE
        return b
    }

    private fun chipLabel(c: Chip): Pair<String, Int> = when (c) {
        Chip.INSTALLED -> "Installed" to R.color.dxr_ok
        Chip.UPDATE -> "Update available" to R.color.dxr_accent
        Chip.AVAILABLE -> "Available" to R.color.dxr_info
        Chip.PART_OF_RUNTIME -> getString(R.string.part_of_runtime) to R.color.dxr_info
        Chip.CHECKING -> "Checking…" to R.color.dxr_muted
        Chip.WORKING -> "Installing…" to R.color.dxr_accent
        Chip.WAITING -> "Waiting" to R.color.dxr_warn
        Chip.FAILED -> "Failed" to R.color.dxr_error
        Chip.REFUSED -> "Refused" to R.color.dxr_error
        Chip.UNAVAILABLE -> "Unavailable" to R.color.dxr_warn
    }

    private fun setChip(tv: TextView, text: String, colorRes: Int) {
        val c = ContextCompat.getColor(this, colorRes)
        tv.text = text
        tv.setTextColor(c)
        tv.background = GradientDrawable().apply {
            cornerRadius = dp(999).toFloat()
            setColor((c and 0x00FFFFFF) or 0x26000000)
            setStroke(dp(1), ColorStateList.valueOf(c))
        }
    }

    private fun openApp(c: Component) {
        val intent = packageManager.getLaunchIntentForPackage(c.packageName) ?: return
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        runCatching { startActivity(intent) }
    }

    private fun dp(v: Int): Int = (v * resources.displayMetrics.density).toInt()

    private fun statusLabel(row: RowState): Pair<String, Int> = when (row.status) {
        RowStatus.PENDING -> "—" to R.color.dxr_muted
        RowStatus.RESOLVING -> "Checking the release…" to R.color.dxr_muted
        RowStatus.NOT_PINNED -> "Not pinned" to R.color.dxr_warn
        RowStatus.MISSING -> "No Android APK on the pinned release" to R.color.dxr_warn
        RowStatus.UNRESOLVED -> "Could not be resolved" to R.color.dxr_error
        RowStatus.INSTALL -> "Will be installed" to R.color.dxr_accent
        RowStatus.UPDATE -> "Update available" to R.color.dxr_accent
        RowStatus.UPDATE_UNVERIFIABLE -> "Will install the pinned build" to R.color.dxr_accent
        RowStatus.UP_TO_DATE -> "Up to date" to R.color.dxr_ok
        // Informational, not a warning: nothing to do, and not listed under Needs attention.
        RowStatus.NEWER_INSTALLED ->
            (if (row.component.service != null)
                "Installed build is newer than the pinned display services; kept as it is."
            else
                "Installed build is newer than the pin; kept as it is.") to R.color.dxr_muted
        RowStatus.BLOCKED -> "Refused" to R.color.dxr_error
        RowStatus.SKIPPED -> "Not selected" to R.color.dxr_muted
        RowStatus.DOWNLOADING ->
            "Downloading…" to R.color.dxr_accent
        RowStatus.INSTALLING -> "Installing — confirm on screen" to R.color.dxr_accent
        RowStatus.CONFIRM_STALLED -> "Waiting for Android" to R.color.dxr_warn
        RowStatus.DONE -> "Installed" to R.color.dxr_ok
        RowStatus.FAILED -> "Failed" to R.color.dxr_error
    }

    private fun renderPermissionCards() {
        val canInstall = packageManager.canRequestPackageInstalls()
        ui.unknownSourcesCard.visibility = if (canInstall) View.GONE else View.VISIBLE

        val granted = vm.runtimeOverlayGranted()
        val runtimeInstalled = ApkInstaller.installed(this, Catalog.runtime) != Installed.Absent
        // Granted = nothing left to do, so the card leaves Needs attention altogether.
        ui.overlayCard.visibility = if (HomeStatus.overlayNeedsAttention(granted, runtimeInstalled)) View.VISIBLE else View.GONE
        ui.overlayState.text = when (granted) {
            true -> getString(R.string.overlay_granted)
            false -> "Not allowed yet."
            // Reading another package's app-op needs a privileged permission this
            // app does not have and should not ask for, so on most devices the
            // honest answer is "look at the switch yourself".
            null -> "This app cannot see whether it is already on. Open the setting and look."
        }
    }

    /**
     * Pick a licence file, then show it. The display services are redistributed vendor
     * binaries (libzmq under a modified LGPLv3, Eigen MPL-2.0, Apache-2.0 components), and
     * their notices are published next to them on the services host; this reads them from
     * there. Plain dialogs: nothing here needs more.
     */
    private fun showLicenses() {
        val files = vm.state.value.serviceLicenses
        if (files.isEmpty()) return
        AlertDialog.Builder(this)
            .setTitle(R.string.btn_licenses)
            .setItems(files.map { it.name }.toTypedArray()) { _, i ->
                lifecycleScope.launch {
                    val text = withContext(Dispatchers.IO) { vm.readLicense(files[i]) }
                    AlertDialog.Builder(this@MainActivity)
                        .setTitle(files[i].name)
                        .setMessage(text)
                        .setPositiveButton(android.R.string.ok, null)
                        .show()
                }
            }
            .setNegativeButton(android.R.string.cancel, null)
            .show()
    }

    // -------------------------------------------------------------- settings

    private fun openUnknownSourcesSettings() {
        val intent = Intent(
            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
            Uri.parse("package:$packageName"),
        )
        try {
            startActivity(intent)
        } catch (e: ActivityNotFoundException) {
            runCatching { startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES)) }
        }
    }

    /**
     * Deep-link to the runtime's "Display over other apps" switch.
     *
     * A navigation aid and nothing more: SYSTEM_ALERT_WINDOW is an app-op, and no
     * ordinary app can grant it to another package. Some OEM builds also ignore
     * the package-scoped form, hence the two fallbacks — dropping the owner on
     * the full list beats an ActivityNotFoundException.
     */
    private fun openRuntimeOverlaySettings() {
        val targeted = Intent(
            Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
            Uri.parse("package:${Catalog.RUNTIME_PACKAGE}"),
        )
        val list = Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION)
        val details = Intent(
            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
            Uri.parse("package:${Catalog.RUNTIME_PACKAGE}"),
        )
        for (i in listOf(targeted, list, details)) {
            if (runCatching { startActivity(i) }.isSuccess) return
        }
    }

    private companion object {
        const val K_TAB = "tab"
        const val K_FILTER = "filter"

        /** Statuses whose sentence adds something the chip does not already say. */
        val DETAIL_LABEL_STATUSES = setOf(
            RowStatus.NOT_PINNED, RowStatus.MISSING, RowStatus.UNRESOLVED, RowStatus.NEWER_INSTALLED,
            RowStatus.UPDATE_UNVERIFIABLE, RowStatus.DOWNLOADING, RowStatus.INSTALLING,
            RowStatus.CONFIRM_STALLED,
        )
    }
}
