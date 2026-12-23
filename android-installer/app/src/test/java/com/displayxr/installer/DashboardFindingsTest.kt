package com.displayxr.installer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The NP02J Dashboard findings (0.5.2): the browser pair gate, Needs attention, the browser's
 * size note and how a run ends.
 */
class DashboardFindingsTest {

    private val browser = Catalog.COMPONENTS.first { it.id == "browser" }
    private val runtime = Catalog.runtime
    private val avatar = Catalog.COMPONENTS.first { it.id == "avatar" }
    private val asset = Asset("x.apk", "https://example.invalid/x.apk", 1L)
    private val refusal = "Refused: this tablet has runtime 2.73.1, but the pinned pair is runtime 2.73.0."

    private fun row(c: Component, status: RowStatus, installed: Installed = Installed.Absent, pin: String? = "v1.13.1") =
        RowState(component = c, pin = pin, asset = asset, installed = installed, status = status)

    // ---------------------------------------------------------------- bug 1

    @Test
    fun `a browser already at its pin is never refused, whatever the runtime`() {
        assertEquals(RowStatus.UP_TO_DATE, browserGateStatus(Installed.Exact("1.13.1"), "v1.13.1", refusal, runtimePlanned = false))
        assertEquals(RowStatus.NEWER_INSTALLED, browserGateStatus(Installed.Exact("1.14.0"), "v1.13.1", refusal, runtimePlanned = false))
    }

    @Test
    fun `a browser that would be installed is still refused on a mismatched pair`() {
        assertEquals(RowStatus.BLOCKED, browserGateStatus(Installed.Absent, "v1.13.1", refusal, runtimePlanned = false))
        assertEquals(RowStatus.BLOCKED, browserGateStatus(Installed.Exact("1.12.0"), "v1.13.1", refusal, runtimePlanned = false))
        assertEquals(RowStatus.BLOCKED, browserGateStatus(Installed.Opaque("Chromium 154"), "v1.13.1", refusal, runtimePlanned = false))
        // Deferred when this run installs the pinned runtime first; allowed on a matched pair.
        assertEquals(RowStatus.UPDATE, browserGateStatus(Installed.Exact("1.12.0"), "v1.13.1", refusal, runtimePlanned = true))
        assertEquals(RowStatus.INSTALL, browserGateStatus(Installed.Absent, "v1.13.1", null, runtimePlanned = false))
    }

    @Test
    fun `the browser size note shows whenever it would be downloaded, Refused included`() {
        assertTrue(ComponentsModel.showsBrowserSizeNote(row(browser, RowStatus.SKIPPED)))
        assertTrue(ComponentsModel.showsBrowserSizeNote(row(browser, RowStatus.BLOCKED)))
        assertTrue(ComponentsModel.showsBrowserSizeNote(row(browser, RowStatus.INSTALL)))
        assertTrue(ComponentsModel.showsBrowserSizeNote(row(browser, RowStatus.BLOCKED, Installed.Exact("1.12.0"))))
        assertFalse(ComponentsModel.showsBrowserSizeNote(row(browser, RowStatus.UP_TO_DATE, Installed.Exact("1.13.1"))))
        assertFalse(ComponentsModel.showsBrowserSizeNote(row(browser, RowStatus.DOWNLOADING)))
        assertFalse(ComponentsModel.showsBrowserSizeNote(row(avatar, RowStatus.SKIPPED)))
    }

    // ---------------------------------------------------------------- bug 2

    @Test
    fun `newer than the pin is not Needs attention, genuine problems are`() {
        assertFalse(ComponentsModel.needsAttention(row(runtime, RowStatus.NEWER_INSTALLED, Installed.Exact("2.73.1"), "v2.73.0")))
        assertFalse(ComponentsModel.needsAttentionBeforeRun(row(runtime, RowStatus.NEWER_INSTALLED, Installed.Exact("2.73.1"), "v2.73.0")))
        for (st in listOf(RowStatus.BLOCKED, RowStatus.FAILED, RowStatus.UNRESOLVED, RowStatus.MISSING, RowStatus.CONFIRM_STALLED)) {
            assertTrue(st.name, ComponentsModel.needsAttention(row(runtime, st)))
        }
        for (st in listOf(RowStatus.UP_TO_DATE, RowStatus.UPDATE, RowStatus.INSTALL, RowStatus.SKIPPED, RowStatus.DONE)) {
            assertFalse(st.name, ComponentsModel.needsAttention(row(runtime, st)))
        }
    }

    // ---------------------------------------------------------------- bug 5

    @Test
    fun `an app-only run neither opens the runtime nor claims to`() {
        assertFalse(RunEnd.opensRuntime(runtimeInstalledNow = false))
        val s = RunEnd.summary(1, 0, servicesWarning = false, runtimePresent = true, runtimeInstalledNow = false, rebootRequired = false)
        assertEquals("1 installed.", s)
        assertFalse(s.contains("Opening the runtime"))
    }

    @Test
    fun `a run that installed the runtime opens it and says so`() {
        assertTrue(RunEnd.opensRuntime(runtimeInstalledNow = true))
        val s = RunEnd.summary(2, 1, servicesWarning = false, runtimePresent = true, runtimeInstalledNow = true, rebootRequired = true)
        assertTrue(s, s.contains("Opening the runtime once"))
        assertTrue(s, s.contains("1 not installed"))
        assertTrue(s, s.contains("REBOOT"))
        assertTrue(RunEnd.summary(0, 1, false, runtimePresent = false, runtimeInstalledNow = false, rebootRequired = false)
            .contains("No runtime is installed"))
    }

    @Test
    fun `a default browser is offered, not refused, when the runtime is newer than the pin`() {
        assertEquals(true, offerInsteadOfRefuse(Installed.Absent, null, RowStatus.NEWER_INSTALLED))
        // The owner asked for it, or has it: the refusal and its reason are shown.
        assertEquals(false, offerInsteadOfRefuse(Installed.Absent, true, RowStatus.NEWER_INSTALLED))
        assertEquals(false, offerInsteadOfRefuse(Installed.Exact("1.12.0"), null, RowStatus.NEWER_INSTALLED))
        // A runtime that failed or could not be checked is a real problem.
        for (st in listOf(RowStatus.FAILED, RowStatus.UNRESOLVED, RowStatus.UPDATE, RowStatus.UP_TO_DATE))
            assertEquals(false, offerInsteadOfRefuse(Installed.Absent, null, st))
    }
}
