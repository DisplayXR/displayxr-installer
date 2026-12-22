package com.displayxr.installer

import org.json.JSONException
import org.json.JSONObject

/**
 * Remembers which file a pinned release publishes for a component, so that opening the
 * Dashboard does not ask GitHub's API about every app every time.
 *
 * GitHub answers 60 API requests an hour without a login, counted per internet address, and
 * a refresh needs one per component. Six refreshes in an hour used them up, and Home then
 * showed "Could not read the pinned versions" on a tablet with nothing wrong (2026-12-22).
 *
 * An entry is keyed by the exact tag, so a new pin is always looked up. It still expires
 * after [FRESH_MS], because a release's file can be replaced (re-signed) under the same tag,
 * and it is dropped when its download fails. While GitHub refuses to answer, an expired
 * entry is better than none: a replaced file is caught by the size check of the download.
 */
class AssetCache(
    private val read: (String) -> String?,
    private val write: (String, String?) -> Unit,
    private val now: () -> Long = System::currentTimeMillis,
) {

    fun resolve(component: Component, tag: String, lookUp: () -> Asset): Asset {
        val key = key(component, tag)
        val entry = parse(read(key))
        // A clock that was set back must not make an entry fresh for ever.
        if (entry != null && now() - entry.savedAt in 0 until FRESH_MS) return entry.asset
        val asset = try {
            lookUp()
        } catch (e: InstallerFailure.RateLimited) {
            return entry?.asset ?: throw e
        }
        write(
            key,
            JSONObject()
                .put("name", asset.name).put("url", asset.url).put("size", asset.size)
                .put("savedAt", now()).toString(),
        )
        return asset
    }

    fun forget(component: Component, tag: String) = write(key(component, tag), null)

    private class Entry(val asset: Asset, val savedAt: Long)

    private fun key(component: Component, tag: String) = "${component.repo}|$tag|${component.id}"

    private fun parse(text: String?): Entry? {
        if (text == null) return null
        return try {
            val j = JSONObject(text)
            Entry(Asset(j.getString("name"), j.getString("url"), j.getLong("size")), j.getLong("savedAt"))
        } catch (e: JSONException) {
            null
        }
    }

    companion object {
        const val FRESH_MS = 6L * 60 * 60 * 1000
    }
}
