package com.displayxr.installer

/**
 * The component table.
 *
 * This is the Android-app transcription of the `COMPONENTS` array and the
 * `--links` asset resolution in `displayxr-runtime/scripts/install-android-bundle.sh`.
 * It is deliberately the SAME mapping — pin field -> repo -> release asset — and
 * not a second naming scheme: the whole reason `--links` generates its list
 * instead of letting anyone hand-write one is that two schemes drift, and a
 * runtime/browser pair that drifted apart blacks out all 3D in the browser while
 * every other app keeps working (displayxr-runtime#1302).
 *
 * If the shell script's mapping changes, change this with it.
 */
data class Component(
    /** Stable id, used for logging only. */
    val id: String,
    val displayName: String,
    /** GitHub repo that publishes the release asset. */
    val repo: String,
    /** Key in versions.json. */
    val pinField: String,
    /**
     * Expected application id. Only used to read the INSTALLED version before
     * anything is downloaded — see [ApkInstaller.packageOfArchive] for why the
     * authoritative name is read back out of the downloaded APK instead of
     * trusted from here.
     */
    val packageName: String,
    /**
     * Components with a box ("Include in Update all") are not installed unless it
     * is ticked. The box starts ticked when the component is already on the tablet
     * (so an install keeps being updated) or is [onByDefault], and otherwise
     * unticked; once the owner touches it, that choice is remembered ([Prefs]).
     * Same set as the opt-in flags of `install-android-bundle.sh`
     * (`--with-browser`, `--with-avatar`, `--with-earthview`).
     */
    val optIn: Boolean = false,
    /**
     * The box of an [optIn] component starts ticked even when it is not installed.
     * The browser only (David, 2026-12-22): people installed DisplayXR to see 3D web
     * pages and then did not find it. It keeps its box because it is a large download.
     */
    val onByDefault: Boolean = false,
    /**
     * Manifest `<meta-data>` key carrying this component's DisplayXR version,
     * for packages whose `versionName` is something else. Null means
     * `versionName` IS the DisplayXR version, which is true of everything
     * except the browser.
     */
    val versionStampKey: String? = null,
    /** What `versionName` actually is, when it is not the DisplayXR version. */
    val opaqueVersionLabel: String? = null,
    /** Picks this component's asset out of the release's asset list. */
    val assetMatch: (String) -> Boolean,
    /**
     * Non-null for a vendor display service. Those come from the services host
     * (updates.displayxr.org), not from a GitHub release, so [repo] and [assetMatch]
     * are unused for them; see [DisplayServices].
     */
    val service: ServiceApk? = null,
)

object Catalog {

    const val RUNTIME_PACKAGE = "org.freedesktop.monado.openxr_runtime.out_of_process"
    const val PINS_REPO = "DisplayXR/displayxr-installer"

    /**
     * The newest PUBLISHED bundle release. Its tag points at the bundle's release-marker
     * commit, whose versions.json is the matched set that bundle shipped and was tested
     * as. `main` is not: every component release bumps it within seconds, before any
     * bundle containing that component has been cut, so reading `main` installed pins no
     * bundle had ever been released with.
     */
    const val PINS_RELEASE_API = "https://api.github.com/repos/$PINS_REPO/releases/latest"

    /**
     * The same release on the website: it redirects to `…/releases/tag/<tag>`. Read first,
     * because the website does not count against the API's 60 requests an hour.
     */
    const val PINS_RELEASE_PAGE = "https://github.com/$PINS_REPO/releases/latest"

    private val BUNDLE_TAG = Regex("^v[0-9]+\\.[0-9]+\\.[0-9]+$")

    /** versions.json at a published bundle tag; refuses anything that is not `vX.Y.Z`. */
    fun pinsUrlForTag(tag: String): String {
        require(BUNDLE_TAG.matches(tag)) { "not a bundle release tag: '$tag'" }
        return "https://raw.githubusercontent.com/$PINS_REPO/$tag/versions.json"
    }

    private const val RUNTIME_REPO = "DisplayXR/displayxr-runtime"

    /**
     * Manifest meta-data key the browser APK will carry from
     * displayxr-browser-pvt#159. Until a build that has it is installed, the
     * browser row reports its version as unknown — which is the truth.
     */
    const val BROWSER_VERSION_STAMP = "com.displayxr.BROWSER_VERSION"

    /**
     * The runtime ships two Android variants from one release. The vendor one
     * carries the vendor display plug-in (ADR-038); the vendor-neutral one
     * installs, self-tests and then weaves nothing, which on a 3D panel looks
     * exactly like a bug. So this installer resolves the VENDOR variant only —
     * the `--neutral` case belongs to the scripted install path, where the
     * person choosing it knows why.
     *
     * The pattern is the shell script's `RT_PAT`, unchanged.
     */
    private val RUNTIME_ASSET =
        Regex("""DisplayXR-Runtime-Leia-[0-9].*android-arm64\.apk""") // leia_plugin variant, ADR-038

    /** Every other component publishes exactly one Android asset: `*.apk`. */
    private val ANY_APK: (String) -> Boolean = { it.endsWith(".apk") }

    /**
     * Dependency order, and it is load-bearing: an app installed before the
     * runtime simply finds no runtime. The browser goes last because its gate
     * (see [InstallerViewModel.browserRefusal]) reads the runtime that is
     * actually on the device after the runtime leg has run.
     */
    val COMPONENTS: List<Component> = listOf(
        Component(
            id = "runtime",
            displayName = "DisplayXR runtime",
            repo = RUNTIME_REPO,
            pinField = "runtime",
            packageName = RUNTIME_PACKAGE,
            assetMatch = { RUNTIME_ASSET.containsMatchIn(it) },
        ),
        Component(
            id = "modelviewer",
            displayName = "DXR Model Viewer",
            repo = "DisplayXR/displayxr-demo-modelviewer",
            pinField = "modelviewer_demo",
            packageName = "com.displayxr.model_viewer_vk_android",
            assetMatch = ANY_APK,
        ),
        Component(
            id = "mediaplayer",
            displayName = "DXR Media Player",
            repo = "DisplayXR/displayxr-demo-mediaplayer",
            pinField = "mediaplayer_demo",
            packageName = "com.displayxr.mediaplayer_vk_android",
            assetMatch = ANY_APK,
        ),
        Component(
            id = "gaussiansplat",
            displayName = "DXR Splat Viewer",
            repo = "DisplayXR/displayxr-demo-gaussiansplat",
            // Three s. Matches neither the repo name nor the asset name, which
            // is why nothing here guesses a package name from a file name.
            packageName = "com.displayxr.gausssplat_vk_android",
            pinField = "gauss_demo",
            assetMatch = ANY_APK,
        ),
        // EarthView and Avatar: optional demos (David, 2026-11-30) - available,
        // not installed unless ticked. Still in the adb tablet bundle.
        Component(
            id = "earthview",
            displayName = "DXR EarthView",
            repo = "DisplayXR/displayxr-demo-earthview",
            pinField = "earthview_demo",
            packageName = "com.displayxr.earthview_vk_android",
            optIn = true,
            assetMatch = ANY_APK,
        ),
        Component(
            id = "avatar",
            displayName = "DXR Avatar",
            repo = "DisplayXR/displayxr-demo-avatar",
            pinField = "avatar_demo",
            packageName = "com.displayxr.avatar_vk_android",
            optIn = true,
            assetMatch = ANY_APK,
        ),
        // Marble: part of the default set (David, 2026-12-14). Its package name does
        // not follow the other demos' `<name>_vk_android` shape.
        Component(
            id = "marble",
            displayName = "DXR Marble",
            repo = "DisplayXR/displayxr-demo-marble",
            pinField = "marble_demo",
            packageName = "com.displayxr.demo.marble",
            assetMatch = ANY_APK,
        ),
        // The camera app: part of the default set (David, 2026-12-06). It takes 3D
        // photos and video with the device's stereo camera pair, so it is only
        // useful on a device that has one; it is installed everywhere all the same,
        // because nothing here can tell cheaply which devices do. Its versionName
        // is the git tag verbatim ("v0.1.0"); [Versions.same] strips the prefix on
        // both sides, so the comparison holds either way.
        Component(
            id = "camera",
            displayName = "DXR Camera",
            repo = "DisplayXR/displayxr-camera",
            pinField = "camera_app",
            packageName = "com.displayxr.camera",
            assetMatch = ANY_APK,
        ),
        Component(
            id = "browser",
            displayName = "DXR Browser",
            repo = "DisplayXR/displayxr-browser",
            pinField = "browser",
            packageName = "org.chromium.chrome",
            optIn = true,
            onByDefault = true,
            // `org.chromium.chrome`'s versionName is the CHROMIUM version
            // (154.0.8037.17), not the DisplayXR release, and several DisplayXR
            // releases share one Chromium base — so there is no comparison to
            // make from it. Read the stamp when the APK carries one
            // (displayxr-browser-pvt#159 adds it); otherwise say "unknown"
            // rather than compare the wrong number. See Installed.Opaque.
            versionStampKey = BROWSER_VERSION_STAMP,
            opaqueVersionLabel = "Chromium",
            assetMatch = ANY_APK,
        ),
    )

    val runtime: Component = COMPONENTS.first { it.id == "runtime" }

    /** The components behind an opt-in box, in list order. */
    val OPT_IN: List<Component> = COMPONENTS.filter { it.optIn }

    /**
     * Whether [c]'s box is ticked: the owner's remembered choice when there is one,
     * else ticked when it is on by default or already installed. An installed
     * component keeps being updated until the owner unticks it.
     */
    fun optInDefault(c: Component, remembered: Boolean?, installed: Installed): Boolean =
        remembered ?: (c.onByDefault || installed !is Installed.Absent)

    /** Row id prefix of a display service, so it can never collide with a download. */
    const val SERVICE_ID_PREFIX = "service:"

    /**
     * The full install list for this device: the vendor display services FIRST, in
     * [DisplayServices.SERVICE_ORDER], then the downloaded stack. Services go before the
     * runtime for the same reason Routes A/B/C install them first — the runtime and every
     * app talk to them — and because their update is what needs the reboot at the end.
     *
     * [targetDevice] false (anything that is not a 3D tablet whose OEM image ships
     * device-service): no service rows at all, exactly [COMPONENTS].
     *
     * [manifest] null on a target device (the host could not be read yet): the rows are
     * still there — they are how the owner learns an update is needed and could not be
     * fetched — just without a file to install.
     */
    fun components(targetDevice: Boolean, manifest: ServiceManifest? = null): List<Component> {
        if (!targetDevice) return COMPONENTS
        val services = DisplayServices.SERVICE_ORDER.map { pkg ->
            serviceComponent(pkg, manifest?.services?.firstOrNull { it.packageName == pkg })
        }
        return services + COMPONENTS
    }

    fun serviceComponent(pkg: String, apk: ServiceApk?): Component = Component(
        id = SERVICE_ID_PREFIX + pkg,
        displayName = DisplayServices.displayName(pkg),
        repo = "",
        pinField = "cnsdk_services",
        packageName = pkg,
        assetMatch = { false },
        service = apk,
    )

    fun isService(c: Component): Boolean = c.id.startsWith(SERVICE_ID_PREFIX)
}

/** Version helpers. Pins are tags (`v2.16.36`); versionName is bare (`2.16.36`). */
object Versions {

    fun strip(tagOrName: String): String = tagOrName.removePrefix("v").removePrefix("V")

    /**
     * Exact equality of the version string, tag prefix aside. Deliberately not a
     * "close enough" comparison: a locally built runtime reports something like
     * `2.16.36-14-gabc1234`, and that is precisely the configuration that must
     * NOT be treated as the pinned runtime.
     */
    fun same(installed: String?, pin: String?): Boolean =
        installed != null && pin != null && strip(installed) == strip(pin)

    /** -1 / 0 / +1 on the leading dotted-integer components; unknown -> 0. */
    fun compare(a: String, b: String): Int {
        val pa = numbers(a)
        val pb = numbers(b)
        for (i in 0 until maxOf(pa.size, pb.size)) {
            val x = pa.getOrElse(i) { 0 }
            val y = pb.getOrElse(i) { 0 }
            if (x != y) return if (x < y) -1 else 1
        }
        return 0
    }

    private fun numbers(v: String): List<Int> =
        strip(v).split('.', '-', '+', '_')
            .map { it.takeWhile { c -> c.isDigit() } }
            .takeWhile { it.isNotEmpty() }
            .map { it.toInt() }
}
