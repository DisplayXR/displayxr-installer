package com.displayxr.installer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ComponentsModelTest {

    private val runtime = Catalog.runtime
    private val modelviewer = Catalog.COMPONENTS.first { it.id == "modelviewer" }
    private val avatar = Catalog.COMPONENTS.first { it.id == "avatar" }
    private val service = Catalog.serviceComponent(DisplayServices.DEVICE_SERVICE, null)
    private val asset = Asset("x.apk", "https://example.invalid/x.apk", 1L)

    private fun row(c: Component, status: RowStatus, installed: Installed = Installed.Absent, pin: String? = "v1.2.0") =
        RowState(component = c, pin = pin, asset = asset, installed = installed, status = status)

    @Test
    fun `groups - services and runtime are DisplayXR, the rest are apps`() {
        assertTrue(ComponentsModel.isPlatform(runtime))
        assertTrue(ComponentsModel.isPlatform(service))
        assertFalse(ComponentsModel.isPlatform(modelviewer))
    }

    @Test
    fun `chips`() {
        assertEquals(Chip.INSTALLED, ComponentsModel.chip(row(modelviewer, RowStatus.UP_TO_DATE, Installed.Exact("1.2.0"))))
        assertEquals(Chip.UPDATE, ComponentsModel.chip(row(modelviewer, RowStatus.UPDATE, Installed.Exact("1.1.0"))))
        assertEquals(Chip.AVAILABLE, ComponentsModel.chip(row(modelviewer, RowStatus.INSTALL)))
        assertEquals(Chip.AVAILABLE, ComponentsModel.chip(row(avatar, RowStatus.SKIPPED)))
        assertEquals(Chip.INSTALLED, ComponentsModel.chip(row(avatar, RowStatus.SKIPPED, Installed.Exact("1.2.0"))))
        assertEquals(Chip.FAILED, ComponentsModel.chip(row(modelviewer, RowStatus.FAILED)))
    }

    @Test
    fun `actions follow the row and are withheld while the engine works`() {
        assertEquals(RowAction.UPDATE, ComponentsModel.action(row(modelviewer, RowStatus.UPDATE, Installed.Exact("1.1.0")), true, false, true))
        assertEquals(RowAction.NONE, ComponentsModel.action(row(modelviewer, RowStatus.UPDATE, Installed.Exact("1.1.0")), false, false, true))
        assertEquals(RowAction.INSTALL, ComponentsModel.action(row(modelviewer, RowStatus.INSTALL), true, false, false))
        assertEquals(RowAction.INSTALL, ComponentsModel.action(row(avatar, RowStatus.SKIPPED), true, false, false))
        assertEquals(RowAction.OPEN, ComponentsModel.action(row(avatar, RowStatus.SKIPPED, Installed.Exact("1.2.0")), true, false, true))
        assertEquals(RowAction.UPDATE, ComponentsModel.action(row(avatar, RowStatus.SKIPPED, Installed.Exact("1.0.0")), true, false, true))
        assertEquals(RowAction.OPEN, ComponentsModel.action(row(modelviewer, RowStatus.UP_TO_DATE, Installed.Exact("1.2.0")), true, false, true))
        assertEquals(RowAction.NONE, ComponentsModel.action(row(service, RowStatus.UP_TO_DATE, Installed.Exact("1.2.0")), true, false, true))
        assertEquals(RowAction.RETRY, ComponentsModel.action(row(modelviewer, RowStatus.FAILED), true, true, false))
        assertEquals(RowAction.RETRY_CONFIRM, ComponentsModel.action(row(modelviewer, RowStatus.CONFIRM_STALLED), false, false, false))
    }

    @Test
    fun `all installed - an unticked app and an app update do not count against it`() {
        val v = Installed.Exact("1.2.0")
        val old = Installed.Exact("1.1.0")
        val base = listOf(row(service, RowStatus.UP_TO_DATE, v), row(runtime, RowStatus.DONE, v))
        assertTrue(ComponentsModel.allInstalled(base + row(avatar, RowStatus.SKIPPED) + row(modelviewer, RowStatus.UPDATE, old)))
        assertTrue(ComponentsModel.allInstalled(listOf(row(runtime, RowStatus.NEWER_INSTALLED, v))))

        assertFalse(ComponentsModel.allInstalled(base + row(modelviewer, RowStatus.INSTALL)))
        assertFalse(ComponentsModel.allInstalled(listOf(row(runtime, RowStatus.UPDATE, old))))
        assertFalse(ComponentsModel.allInstalled(listOf(row(service, RowStatus.UPDATE, old), row(runtime, RowStatus.UP_TO_DATE, v))))
        for (st in listOf(RowStatus.PENDING, RowStatus.RESOLVING, RowStatus.UNRESOLVED, RowStatus.BLOCKED, RowStatus.FAILED, RowStatus.INSTALLING))
            assertFalse(st.name, ComponentsModel.allInstalled(base + row(modelviewer, st, v)))
        // Uninstalled since the last check: the status is stale, the installed version is not.
        assertFalse(ComponentsModel.allInstalled(base + row(modelviewer, RowStatus.UP_TO_DATE)))
        assertFalse(ComponentsModel.allInstalled(emptyList()))
    }

    @Test
    fun `planned download size counts only planned rows and is withheld when one is unknown`() {
        fun sized(st: RowStatus, bytes: Long) = row(modelviewer, st).copy(asset = asset.copy(size = bytes))
        assertEquals(350L, ComponentsModel.plannedDownloadMb(
            listOf(sized(RowStatus.INSTALL, 330_000_000), sized(RowStatus.UPDATE, 20_000_000), sized(RowStatus.UP_TO_DATE, 90_000_000))))
        assertEquals(1L, ComponentsModel.plannedDownloadMb(listOf(sized(RowStatus.INSTALL, 10))))
        assertEquals(null, ComponentsModel.plannedDownloadMb(listOf(sized(RowStatus.INSTALL, 330_000_000), sized(RowStatus.INSTALL, 0))))
        assertEquals(null, ComponentsModel.plannedDownloadMb(listOf(sized(RowStatus.UP_TO_DATE, 5_000_000))))
    }

    @Test
    fun `update count and filters`() {
        val rows = listOf(
            row(runtime, RowStatus.UPDATE, Installed.Exact("1.1.0")),
            row(modelviewer, RowStatus.INSTALL),
            row(avatar, RowStatus.SKIPPED),
            row(service, RowStatus.UP_TO_DATE, Installed.Exact("1.2.0")),
        )
        assertEquals(2, ComponentsModel.updateCount(rows))
        assertTrue(ComponentsModel.includesNewInstalls(rows))
        assertEquals(2, rows.count { ComponentsModel.matches(it, Filter.INSTALLED) })
        assertEquals(2, rows.count { ComponentsModel.matches(it, Filter.UPDATES) })
        assertEquals(4, rows.count { ComponentsModel.matches(it, Filter.ALL) })
    }

    @Test
    fun `version line`() {
        assertEquals("1.1.0 → 1.2.0", ComponentsModel.versionLine(row(modelviewer, RowStatus.UPDATE, Installed.Exact("1.1.0"))))
        assertEquals("1.2.0", ComponentsModel.versionLine(row(modelviewer, RowStatus.UP_TO_DATE, Installed.Exact("1.2.0"))))
        assertEquals("Not installed · 1.2.0 available", ComponentsModel.versionLine(row(modelviewer, RowStatus.INSTALL)))
        assertEquals("unknown (Chromium 154) → 1.2.0", ComponentsModel.versionLine(row(modelviewer, RowStatus.UPDATE_UNVERIFIABLE, Installed.Opaque("Chromium 154"))))
    }
}
