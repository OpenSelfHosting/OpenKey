package com.openselfhosting.openkey.autofill

import android.content.Context
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * MethodChannel handlers needed while Autofill unlocks the vault without
 * [com.openselfhosting.openkey.MainActivity] in the foreground.
 */
object AutofillNativeChannel {
    const val CHANNEL = "openkey/autofill"

    fun attach(engine: FlutterEngine, context: Context) {
        val appContext = context.applicationContext
        MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "syncCredentials" -> {
                        AutofillCredentialCache.sync(appContext, parseCredentials(call.arguments))
                        result.success(true)
                    }
                    "clearCredentials", "lockCredentials" -> {
                        AutofillCredentialCache.clear(appContext)
                        result.success(true)
                    }
                    "setRequireBiometric" -> {
                        val enabled = call.arguments as? Boolean ?: false
                        AutofillCredentialCache.setRequireBiometric(appContext, enabled)
                        result.success(true)
                    }
                    "setVaultBiometricUnlockEnabled" -> {
                        val enabled = call.arguments as? Boolean ?: false
                        AutofillCredentialCache.setVaultBiometricUnlockEnabled(appContext, enabled)
                        result.success(true)
                    }
                    "setAutofillPresentation" -> {
                        val args = call.arguments as? Map<*, *>
                        val inline = args?.get("inline") as? Boolean ?: true
                        val popup = args?.get("popup") as? Boolean ?: true
                        AutofillCredentialCache.setPresentation(appContext, inline, popup)
                        result.success(true)
                    }
                    "takePendingPasskeySaves" -> {
                        result.success(AutofillCredentialCache.takePendingPasskeySaves(appContext))
                    }
                    "takePendingSignCountUpdates" -> {
                        result.success(AutofillCredentialCache.takePendingSignCountUpdates(appContext))
                    }
                    "getAppIcon" -> {
                        val packageName = call.arguments?.toString().orEmpty()
                        result.success(AppIconHelper.pngBase64(appContext, packageName))
                    }
                    else -> result.notImplemented()
                }
            }
    }

    fun parseCredentials(arguments: Any?): List<AutofillCredential> {
        @Suppress("UNCHECKED_CAST")
        val raw = arguments as? List<Map<String, Any?>> ?: emptyList()
        return raw.map { map ->
            @Suppress("UNCHECKED_CAST")
            val urls = (map["urls"] as? List<*>)?.map { it.toString() } ?: emptyList()
            @Suppress("UNCHECKED_CAST")
            val tags = (map["tags"] as? List<*>)?.map { it.toString() } ?: emptyList()
            @Suppress("UNCHECKED_CAST")
            val passkeyMap = map["passkey"] as? Map<String, Any?>
            val passkey = passkeyMap?.let { pk ->
                PasskeyAuthenticator.PasskeyPayload(
                    rpId = pk["rpId"]?.toString().orEmpty(),
                    credentialId = pk["credentialId"]?.toString().orEmpty(),
                    userHandle = pk["userHandle"]?.toString(),
                    privateKeyCipher = pk["privateKeyCipher"]?.toString(),
                    publicKey = pk["publicKey"]?.toString(),
                    alg = (pk["alg"] as? Number)?.toInt() ?: PasskeyAuthenticator.ES256_ALG,
                    signCount = (pk["signCount"] as? Number)?.toInt() ?: 0,
                    userName = pk["userName"]?.toString(),
                    displayName = pk["displayName"]?.toString(),
                ).takeIf { it.rpId.isNotEmpty() && it.credentialId.isNotEmpty() }
            }
            AutofillCredential(
                uuid = map["uuid"]?.toString().orEmpty(),
                title = map["title"]?.toString().orEmpty(),
                username = map["username"]?.toString().orEmpty(),
                password = map["password"]?.toString().orEmpty(),
                urls = urls,
                notes = map["notes"]?.toString().orEmpty(),
                tags = tags,
                passkey = passkey,
                iconPng = map["iconPng"]?.toString()?.takeIf { it.isNotBlank() },
            )
        }
    }
}
