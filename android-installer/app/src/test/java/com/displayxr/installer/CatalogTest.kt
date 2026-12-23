package com.displayxr.installer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * Agreement tests against REAL release asset lists.
 *
 * The fixtures below are the actual `assets[].name` of the pinned releases
 * (v2.20.1 / v1.0.4 / v0.8.1 / v1.27.1), so a matcher that starts picking the
 * wrong file — the desktop installer, the .deb, the vendor-neutral runtime —
 * fails here rather than on someone's tablet. This is the half of
 * `install-android-bundle.sh --links` that can be checked without a device.
 */
class CatalogTest {

    private fun pick(id: String, assets: List<String>): List<String> {
        val c = Catalog.COMPONENTS.first { it.id == id }
        return assets.filter { c.assetMatch(it) }
    }

    /** The runtime variant that bundles the vendor display plug-in (ADR-038). */
    private val vendorRuntimeApk = "DisplayXR-Runtime-Leia-2.20.1-android-arm64.apk" // leia_plugin variant

    @Test
    fun `runtime picks the vendor variant and never the neutral one`() {
        val assets = listOf(
            "DisplayXR-Client-2.20.1.aar",
            "DisplayXR-Installer-2.20.1.pkg",
            "DisplayXR-Runtime-2.20.1-android-arm64.apk",   // vendor-neutral: installs, weaves nothing
            vendorRuntimeApk,
            "displayxr-runtime_2.20.1_amd64.deb",
            "DisplayXRSetup-2.20.1.exe",
        )
        assertEquals(listOf(vendorRuntimeApk), pick("runtime", assets))
    }

    @Test
    fun `browser picks its android apk, not the windows setup`() {
        val assets = listOf(
            "DisplayXR-Browser-1.0.4-android-arm64.apk",
            "DisplayXR-Browser-Setup-1.0.4.exe",
        )
        assertEquals(listOf("DisplayXR-Browser-1.0.4-android-arm64.apk"), pick("browser", assets))
    }

    @Test
    fun `demos pick exactly one apk out of four platform artifacts`() {
        val earthview = listOf(
            "displayxr-earthview_0.8.1_amd64.deb",
            "DisplayXREarthView-0.8.1-android.apk",
            "DisplayXREarthView-0.8.1.pkg",
            "DisplayXREarthViewSetup-0.8.1.exe",
        )
        assertEquals(listOf("DisplayXREarthView-0.8.1-android.apk"), pick("earthview", earthview))

        val gauss = listOf(
            "displayxr-gaussiansplat_1.27.1_amd64.deb",
            "DisplayXRGaussianSplat-1.27.1.apk",
            "DisplayXRGaussianSplat-1.27.1.pkg",
            "DisplayXRGaussianSplatSetup-1.27.1.exe",
        )
        assertEquals(listOf("DisplayXRGaussianSplat-1.27.1.apk"), pick("gaussiansplat", gauss))
    }

    @Test
    fun `marble picks its one apk`() {
        // displayxr-demo-marble v0.1.0: the release's only asset.
        val assets = listOf("DisplayXRMarble-0.1.0.apk")
        assertEquals(assets, pick("marble", assets))
    }

    @Test
    fun `the camera app picks its one apk`() {
        // displayxr-camera v0.1.0: the release's only asset.
        val assets = listOf("DisplayXR-Camera-0.1.0-android-arm64.apk")
        assertEquals(assets, pick("camera", assets))
    }

    /** The camera app's versionName is its git tag verbatim, leading v included. */
    @Test
    fun `a versionName that carries the tag prefix still equals its pin`() {
        assertTrue(Versions.same("v0.1.0", "v0.1.0"))
        assertEquals(0, Versions.compare("v0.1.0", "v0.1.0"))
    }

    @Test
    fun `a release with no android asset matches nothing, so it is reported and not guessed at`() {
        val desktopOnly = listOf("DisplayXRMediaPlayer-1.9.10.pkg", "DisplayXRMediaPlayerSetup-1.9.10.exe")
        assertTrue(pick("mediaplayer", desktopOnly).isEmpty())
    }

    @Test
    fun `every component has a distinct pin field and package name`() {
        val fields = Catalog.COMPONENTS.map { it.pinField }
        val packages = Catalog.COMPONENTS.map { it.packageName }
        assertEquals(fields.size, fields.toSet().size)
        assertEquals(packages.size, packages.toSet().size)
    }

    @Test
    fun `the opt-in components are the two optional demos and the browser, and the runtime is first`() {
        // Same set as install-android-bundle.sh's --with-earthview / --with-avatar / --with-browser.
        assertEquals(listOf("earthview", "avatar", "browser"), Catalog.COMPONENTS.filter { it.optIn }.map { it.id })
        assertEquals(Catalog.COMPONENTS.filter { it.optIn }, Catalog.OPT_IN)
        assertEquals("runtime", Catalog.COMPONENTS.first().id)
        // The other three demos, Marble and the camera app stay in the default set.
        assertEquals(
            listOf("modelviewer", "mediaplayer", "gaussiansplat", "marble", "camera"),
            Catalog.COMPONENTS.filter { !it.optIn && it.id != "runtime" }.map { it.id },
        )
    }

    @Test
    fun `an opt-in box follows the remembered choice, else whether it is installed`() {
        val avatar = Catalog.COMPONENTS.first { it.id == "avatar" }
        // Never touched: ticked only when already on the tablet, so an install keeps updating.
        assertFalse(Catalog.optInDefault(avatar, null, Installed.Absent))
        assertTrue(Catalog.optInDefault(avatar, null, Installed.Exact("0.14.7")))
        // The owner's choice wins either way.
        assertTrue(Catalog.optInDefault(avatar, true, Installed.Absent))
        assertFalse(Catalog.optInDefault(avatar, false, Installed.Exact("0.14.7")))
    }

    @Test
    fun `only the browser starts ticked, and an owner's earlier No holds`() {
        assertEquals(listOf("browser"), Catalog.COMPONENTS.filter { it.onByDefault }.map { it.id })
        val browser = Catalog.COMPONENTS.first { it.id == "browser" }
        assertTrue(Catalog.optInDefault(browser, null, Installed.Absent))
        assertFalse(Catalog.optInDefault(browser, false, Installed.Absent))
        assertFalse(Catalog.optInDefault(browser, false, Installed.Exact("1.15.1")))
    }

    @Test
    fun `the browser keeps its original preference key`() {
        assertEquals("browser_opt_in", Prefs.key("browser"))
        assertEquals("opt_in_avatar", Prefs.key("avatar"))
    }
}

class VersionsTest {

    @Test
    fun `tag and versionName compare equal`() {
        assertTrue(Versions.same("2.20.1", "v2.20.1"))
        assertTrue(Versions.same("v2.20.1", "2.20.1"))
    }

    /**
     * The case the browser gate exists for: a locally built runtime reports a
     * git-describe suffix. It is NOT the pinned runtime and must not be treated
     * as one — that pairing is what renders browser 3D black.
     */
    @Test
    fun `a dev build of the pinned version is not the pinned version`() {
        assertTrue(!Versions.same("2.20.1-14-gabc1234", "v2.20.1"))
        assertTrue(!Versions.same(null, "v2.20.1"))
    }

    @Test
    fun `ordering is numeric, not lexicographic`() {
        assertTrue(Versions.compare("2.9.0", "v2.10.0") < 0)   // lexicographically the other way round
        assertTrue(Versions.compare("v2.20.1", "2.20.1") == 0)
        assertTrue(Versions.compare("2.21.0", "v2.20.1") > 0)
    }

    @Test
    fun `an unparseable versionName never claims to be newer`() {
        assertEquals(0, Versions.compare("weird", "weird"))
        assertTrue(Versions.compare("weird", "v2.20.1") < 0)
    }

    @Test
    fun `strip only removes the tag prefix`() {
        assertEquals("2.20.1", Versions.strip("v2.20.1"))
        assertEquals("2.20.1", Versions.strip("2.20.1"))
        assertNull(null)
    }
}
