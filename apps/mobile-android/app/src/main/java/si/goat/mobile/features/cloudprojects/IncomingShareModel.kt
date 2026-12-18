package si.goat.mobile.features.cloudprojects

data class IncomingShareAttachment(
    val uri: String,
    val name: String,
    val mimeType: String?,
    val sizeBytes: Long,
)

data class IncomingShareDraft(
    val id: String,
    val createdAtMs: Long,
    val text: String,
    val attachments: List<IncomingShareAttachment>,
    val warnings: List<String>,
)

/**
 * Incoming share inbox only. apps/mobile/src/features/sharing/incoming-share-model.ts:59-121
 * and incoming-share-inbox.ts:32-48. Outgoing share links and redacted export are not part of this feature.
 */
object IncomingShareModel {
    private val sharedCopy = Regex("^shared-[0-9a-f-]{36}/[^/]+$", RegexOption.IGNORE_CASE)

    fun isAcceptedFileUri(uri: String): Boolean = filePath(uri) != null

    fun canDeleteSharedFile(uri: String, cacheUri: String): Boolean {
        val path = canonicalAndroidPath(filePath(uri)) ?: return false
        val cache = canonicalAndroidPath(filePath(cacheUri))?.trimEnd('/')?.plus("/") ?: return false
        if (!path.startsWith(cache)) return false
        return sharedCopy.matches(path.substring(cache.length))
    }

    fun sortAndDedupe(shares: List<IncomingShareDraft>): List<IncomingShareDraft> {
        val seen = HashSet<String>()
        return shares.sortedByDescending { it.createdAtMs }.filter { seen.add(it.id) }
    }

    private fun filePath(uri: String): String? {
        val trimmed = uri.trim()
        val colon = trimmed.indexOf(':')
        if (colon <= 0) return null
        if (!trimmed.regionMatches(0, "file", 0, colon, ignoreCase = true)) return null
        var rest = trimmed.substring(colon + 1)
        if (!rest.startsWith("//")) return null
        rest = rest.substring(2)
        val slash = rest.indexOf('/')
        if (slash < 0) return null
        var rawPath = rest.substring(slash)
        val cut = rawPath.indexOfAny(charArrayOf('?', '#'))
        if (cut >= 0) rawPath = rawPath.substring(0, cut)
        val path = try {
            PercentEncoding.decode(rawPath)
        } catch (error: IllegalArgumentException) {
            return null
        }
        if (path.split('/').contains("..")) return null
        return if (path.startsWith("/private/var/")) path.removePrefix("/private") else path
    }

    private fun canonicalAndroidPath(path: String?): String? {
        if (path == null) return null
        return if (path.startsWith("/data/user/0/")) {
            "/data/data/" + path.removePrefix("/data/user/0/")
        } else {
            path
        }
    }
}
