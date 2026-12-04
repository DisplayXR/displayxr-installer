package com.displayxr.installer

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * The pins come from the newest PUBLISHED bundle release, never from `main` (P0, ADR-064 §9
 * Amendment): `main` is bumped by every component release before any bundle that contains
 * it has been cut or tested.
 */
class PinsSourceTest {

    @Test
    fun `pins are read at the published bundle tag, never main`() {
        val tag = GitHubReleases.latestBundleTag("""{"tag_name":"v2.9.49","prerelease":false}""")
        assertEquals("v2.9.49", tag)
        val url = Catalog.pinsUrlForTag(tag)
        assertEquals("https://raw.githubusercontent.com/DisplayXR/displayxr-installer/v2.9.49/versions.json", url)
        assertFalse(url.contains("/main/"))
        assertTrue(Catalog.PINS_RELEASE_API.endsWith("/releases/latest"))
    }

    @Test
    fun `a tag that is not a bundle release is refused`() {
        for (bad in listOf("android-bundle-latest", "main", "v2.9", "v2.9.49-rc1", "", "v2.9.49/../main")) {
            try {
                GitHubReleases.latestBundleTag("""{"tag_name":"$bad"}""")
                throw AssertionError("accepted '$bad'")
            } catch (e: InstallerFailure.Malformed) {
                // expected
            }
        }
        try {
            GitHubReleases.latestBundleTag("not json")
            throw AssertionError("accepted unparseable JSON")
        } catch (e: InstallerFailure.Malformed) {
            // expected
        }
    }

    @Test
    fun `versions json pins are parsed and the runtime pin is required`() {
        val pins = GitHubReleases.parsePins("""{"${'$'}schema":"x","runtime":"v2.73.0","browser":"v1.13.1","n":3}""")
        assertEquals(mapOf("runtime" to "v2.73.0", "browser" to "v1.13.1"), pins)
        try {
            GitHubReleases.parsePins("""{"browser":"v1.13.1"}""")
            throw AssertionError("accepted versions.json without a runtime pin")
        } catch (e: InstallerFailure.Malformed) {
            // expected
        }
    }
}
