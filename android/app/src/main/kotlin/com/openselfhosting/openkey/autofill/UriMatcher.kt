package com.openselfhosting.openkey.autofill

object UriMatcher {
    private const val ANDROID_APP_PREFIX = "androidapp://"
    private val GENERIC_SITE_TOKENS = setOf(
        "www", "app", "mail", "login", "account", "accounts", "home", "user",
        "auth", "secure", "portal", "admin", "web", "online", "signin", "signup",
        "live", "cloud",
    )
    private val HOST_TOKEN_RE = Regex(
        """(?:https?://)?(?:www\.)?([a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?)+)(?::(\d{2,5}))?""",
        RegexOption.IGNORE_CASE,
    )

    fun match(
        credentials: List<AutofillCredential>,
        packageName: String?,
        webDomain: String?,
    ): List<AutofillCredential> {
        val exact = LinkedHashSet<AutofillCredential>()
        val fuzzy = LinkedHashSet<AutofillCredential>()
        val vault = LinkedHashSet<AutofillCredential>()

        val domain = normalizeHost(webDomain)
        val pkg = packageName?.trim().orEmpty()

        for (credential in credentials) {
            if (credential.username.isEmpty() && credential.password.isEmpty()) continue
            var matchedUrl = false
            for (raw in credential.urls) {
                val url = raw.trim()
                if (url.isEmpty()) continue

                if (pkg.isNotEmpty() && url.startsWith(ANDROID_APP_PREFIX, ignoreCase = true)) {
                    val appId = url.substring(ANDROID_APP_PREFIX.length).trim()
                    if (appId.equals(pkg, ignoreCase = true)) {
                        exact.add(credential)
                        matchedUrl = true
                        break
                    }
                }

                if (domain != null) {
                    val host = hostFromUrl(url) ?: continue
                    if (host.equals(domain, ignoreCase = true)) {
                        exact.add(credential)
                        matchedUrl = true
                        break
                    }
                    if (host.endsWith(".$domain", ignoreCase = true) ||
                        domain.endsWith(".$host", ignoreCase = true)
                    ) {
                        fuzzy.add(credential)
                        matchedUrl = true
                        break
                    }
                }
            }
            if (!matchedUrl && vaultFieldMatch(credential, domain, pkg)) {
                vault.add(credential)
            }
        }

        // Only return URI/package/vault-field matches. Never dump the whole vault
        // for an unrelated app — that leaks unrelated logins into suggestions.
        val result = LinkedHashSet<AutofillCredential>()
        result.addAll(exact)
        result.addAll(fuzzy)
        result.addAll(vault)
        return result.toList()
    }

    private fun vaultFieldMatch(
        credential: AutofillCredential,
        domain: String?,
        pkg: String,
    ): Boolean {
        val title = credential.title
        val notes = credential.notes
        val tags = credential.tags.joinToString(" ")
        if (domain != null) {
            if (hostMentioned(title, domain) || titleHasSiteToken(title, domain)) return true
            if (hostMentioned(tags, domain) || titleHasSiteToken(tags, domain)) return true
            if (hostMentioned(notes, domain)) return true
        }
        if (pkg.isNotEmpty()) {
            val label = pkg.substringAfterLast('.').lowercase()
            if (label.length >= 4 && label !in GENERIC_SITE_TOKENS) {
                val token = Regex("(^|[^a-z0-9])${Regex.escape(label)}([^a-z0-9]|$)")
                if (token.containsMatchIn(title.lowercase()) ||
                    token.containsMatchIn(tags.lowercase())
                ) {
                    return true
                }
            }
        }
        return false
    }

    private fun hostMentioned(text: String, host: String): Boolean {
        if (text.isBlank() || host.isBlank()) return false
        val hay = text.lowercase()
        val needle = host.lowercase().removePrefix("www.")
        for (match in HOST_TOKEN_RE.findAll(hay)) {
            val found = match.groupValues[1].lowercase().removePrefix("www.")
            if (found == needle || found.endsWith(".$needle") || needle.endsWith(".$found")) {
                return true
            }
        }
        val bounded = Regex("(^|[^a-z0-9.-])${Regex.escape(needle)}([^a-z0-9.-]|$)")
        return bounded.containsMatchIn(hay)
    }

    private fun titleHasSiteToken(title: String, host: String): Boolean {
        val parts = host.lowercase().removePrefix("www.").split('.').filter { it.isNotEmpty() }
        val label = if (parts.size >= 2) parts[parts.size - 2] else parts.firstOrNull().orEmpty()
        if (label.length < 4 || label in GENERIC_SITE_TOKENS) return false
        val re = Regex("(^|[^a-z0-9])${Regex.escape(label)}([^a-z0-9]|$)")
        return re.containsMatchIn(title)
    }

    private fun hostFromUrl(raw: String): String? {
        if (raw.startsWith(ANDROID_APP_PREFIX, ignoreCase = true)) return null
        return try {
            val withScheme = if (raw.contains("://")) raw else "https://$raw"
            normalizeHost(android.net.Uri.parse(withScheme).host)
        } catch (_: Exception) {
            null
        }
    }

    private fun normalizeHost(host: String?): String? {
        val h = host?.trim()?.lowercase()?.trim('.') ?: return null
        if (h.isEmpty()) return null
        return h.removePrefix("www.")
    }
}
