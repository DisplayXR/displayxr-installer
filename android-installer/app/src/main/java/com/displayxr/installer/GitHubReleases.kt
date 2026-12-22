package com.displayxr.installer

import org.json.JSONException
import org.json.JSONObject
import java.io.IOException

data class Asset(val name: String, val url: String, val size: Long)

object GitHubReleases {

    /**
     * Resolve a pin (`v2.16.36`) to the one release asset this component installs.
     *
     * The asset name cannot be constructed from the tag — it embeds the bare
     * version, sometimes a variant token, and the extension differs per
     * component — so the release has to be read. This is the same reason
     * `install-android-bundle.sh --links` calls `gh release view` instead of
     * printing a templated URL.
     *
     * No fallback to an older release. The shell script has one, added when the
     * browser's Android asset went missing from consecutive pins; it is wrong
     * here, because quietly installing a browser other than the pinned one is
     * the exact configuration this installer refuses to produce.
     */
    fun resolve(component: Component, tag: String): Asset {
        val url = "https://api.github.com/repos/${component.repo}/releases/tags/$tag"
        val body = try {
            Net.getText(url, accept = "application/vnd.github+json")
        } catch (e: InstallerFailure.Http) {
            if (e.code == 404) throw InstallerFailure.NoSuchRelease(tag, component.repo) else throw e
        }

        val assets = try {
            JSONObject(body).getJSONArray("assets")
        } catch (e: JSONException) {
            throw InstallerFailure.Malformed("the release JSON for $tag", e.message ?: "unparseable")
        }

        for (i in 0 until assets.length()) {
            val a = assets.getJSONObject(i)
            val name = a.optString("name")
            if (name.isNotEmpty() && component.assetMatch(name)) {
                return Asset(
                    name = name,
                    url = a.optString("browser_download_url"),
                    size = a.optLong("size", -1L),
                )
            }
        }
        throw InstallerFailure.NoAndroidAsset(tag, component.repo)
    }

    /**
     * Read versions.json as the newest PUBLISHED bundle release shipped it (see
     * [Catalog.PINS_RELEASE_API]). GitHub's `releases/latest` never returns a draft or a
     * pre-release, so the `android-bundle-latest` pre-release is never picked.
     */
    fun readPins(): Pins {
        val fromPage = try {
            bundleTagOfRedirect(Net.redirectTarget(Catalog.PINS_RELEASE_PAGE))
        } catch (e: IOException) {
            null // the API below reports what is wrong, in words
        }
        val tag = fromPage ?: latestBundleTag(
            Net.getText(Catalog.PINS_RELEASE_API, accept = "application/vnd.github+json"))
        return Pins(tag, parsePins(Net.getText(Catalog.pinsUrlForTag(tag))))
    }

    /** The pin matrix and the published bundle release it was read from. */
    data class Pins(val bundleTag: String, val pins: Map<String, String>)

    /** The bundle tag in the address `releases/latest` redirects to, or null if there is none. */
    fun bundleTagOfRedirect(location: String?): String? {
        val prefix = "https://github.com/${Catalog.PINS_REPO}/releases/tag/"
        if (location == null || !location.startsWith(prefix)) return null
        val tag = location.removePrefix(prefix)
        return try {
            Catalog.pinsUrlForTag(tag)
            tag
        } catch (e: IllegalArgumentException) {
            null
        }
    }

    /** The `tag_name` of a `releases/latest` response, if it is a bundle tag (`vX.Y.Z`). */
    fun latestBundleTag(releaseJson: String): String {
        val tag = try {
            JSONObject(releaseJson).optString("tag_name")
        } catch (e: JSONException) {
            throw InstallerFailure.Malformed("the latest bundle release", e.message ?: "unparseable")
        }
        return try {
            Catalog.pinsUrlForTag(tag)
            tag
        } catch (e: IllegalArgumentException) {
            throw InstallerFailure.Malformed("the latest bundle release", "its tag '$tag' is not vX.Y.Z")
        }
    }

    /** versions.json -> its string pins. */
    fun parsePins(body: String): Map<String, String> {
        val json = try {
            JSONObject(body)
        } catch (e: JSONException) {
            throw InstallerFailure.Malformed("versions.json", e.message ?: "unparseable")
        }
        val out = LinkedHashMap<String, String>()
        for (key in json.keys()) {
            val v = json.opt(key)
            if (v is String && !key.startsWith("$")) out[key] = v
        }
        if (out["runtime"].isNullOrBlank()) {
            throw InstallerFailure.Malformed("versions.json", "no \"runtime\" pin in it")
        }
        return out
    }
}
