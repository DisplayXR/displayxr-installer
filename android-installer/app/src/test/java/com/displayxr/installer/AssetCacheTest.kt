package com.displayxr.installer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class AssetCacheTest {

    private val store = HashMap<String, String>()
    private var time = 1_000_000L
    private var lookUps = 0
    private val cache = AssetCache(
        read = { store[it] },
        write = { k, v -> if (v == null) store.remove(k) else store[k] = v },
        now = { time },
    )
    private val app = Catalog.COMPONENTS.first { it.id == "modelviewer" }
    private val limited: () -> Asset = { throw InstallerFailure.RateLimited(600) }

    private fun find(name: String = "a.apk"): () -> Asset =
        { lookUps++; Asset(name, "https://example.org/$name", 42L) }

    @Test
    fun `a release is looked up once, and again for another tag`() {
        repeat(20) { assertEquals(Asset("a.apk", "https://example.org/a.apk", 42L), cache.resolve(app, "v1.0.0", find())) }
        assertEquals(1, lookUps)
        assertEquals("b.apk", cache.resolve(app, "v1.0.1", find("b.apk")).name)
        assertEquals(2, lookUps)
    }

    @Test
    fun `an entry expires, also when the clock was set back`() {
        cache.resolve(app, "v1.0.0", find())
        time += AssetCache.FRESH_MS
        assertEquals("b.apk", cache.resolve(app, "v1.0.0", find("b.apk")).name)
        time -= 2 * AssetCache.FRESH_MS
        assertEquals("c.apk", cache.resolve(app, "v1.0.0", find("c.apk")).name)
    }

    @Test
    fun `an expired entry is used while GitHub refuses, and only then`() {
        cache.resolve(app, "v1.0.0", find())
        time += AssetCache.FRESH_MS
        assertEquals("a.apk", cache.resolve(app, "v1.0.0", limited).name)
        try {
            cache.resolve(app, "v1.0.0") { throw InstallerFailure.NoSuchRelease("v1.0.0", app.repo) }
            throw AssertionError("a missing release was hidden by the cache")
        } catch (e: InstallerFailure.NoSuchRelease) {
            // expected
        }
    }

    @Test
    fun `nothing remembered means the limit is reported`() {
        try {
            cache.resolve(app, "v1.0.0", limited)
            throw AssertionError("expected RateLimited")
        } catch (e: InstallerFailure.RateLimited) {
            // expected
        }
    }

    @Test
    fun `a forgotten or unreadable entry is looked up again`() {
        cache.resolve(app, "v1.0.0", find())
        cache.forget(app, "v1.0.0")
        assertEquals("b.apk", cache.resolve(app, "v1.0.0", find("b.apk")).name)
        store.keys.toList().forEach { store[it] = "not json" }
        assertEquals("c.apk", cache.resolve(app, "v1.0.0", find("c.apk")).name)
    }

    @Test
    fun `the bundle tag is read from the redirect, and nothing else is accepted`() {
        val base = "https://github.com/DisplayXR/displayxr-installer/releases/tag/"
        assertEquals("v2.9.65", GitHubReleases.bundleTagOfRedirect(base + "v2.9.65"))
        for (bad in listOf(null, "", base, base + "android-bundle-latest", base + "v2.9.65/../main",
            "https://example.org/releases/tag/v2.9.65", "https://github.com/login")) {
            assertNull(GitHubReleases.bundleTagOfRedirect(bad))
        }
    }
}
