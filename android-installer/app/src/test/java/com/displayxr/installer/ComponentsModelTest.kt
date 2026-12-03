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
