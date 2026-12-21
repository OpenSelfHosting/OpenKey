package com.openselfhosting.openkey.autofill

import android.app.PendingIntent
import android.app.assist.AssistStructure
import android.content.Context
import android.content.Intent
import android.os.Build
import android.service.autofill.Dataset
import android.service.autofill.FillResponse
import android.view.autofill.AutofillId
import com.openselfhosting.openkey.R

/**
 * Builds the unlocked Autofill [FillResponse] returned after vault authentication.
 */
object AutofillFillResponses {
    private const val MAX_CREDENTIALS = 10
    private const val REQUEST_MANAGE = 1002
    private const val REQUEST_BIOMETRIC_BASE = 2000

    fun buildUnlocked(context: Context, structure: AssistStructure): FillResponse? {
        val parsed = AssistStructureParser(structure).result
        if (parsed.usernameIds.isEmpty() && parsed.passwordIds.isEmpty()) return null

        val fillIds = (parsed.usernameIds + parsed.passwordIds).distinct()
        val matches = UriMatcher.match(
            credentials = AutofillCredentialCache.credentials(context),
            packageName = parsed.packageName,
            webDomain = parsed.webDomain,
        )
        val iconSizePx = (32 * context.resources.displayMetrics.density).toInt().coerceAtLeast(32)
        val showPopup = AutofillCredentialCache.showPopup(context)
        val openKeyIcon = AppIconHelper.bitmap(context, context.packageName, iconSizePx)
        val siteIcon = loadSiteIcon(context, parsed.packageName, iconSizePx, openKeyIcon)
        val response = FillResponse.Builder()

        for (credential in matches.take(MAX_CREDENTIALS)) {
            val username = credential.username.ifBlank { credential.title }
                .ifBlank { context.getString(R.string.autofill_login) }
            val entryIcon = credential.decodedIcon(iconSizePx) ?: siteIcon
            val menu = AutofillPresentations.credential(context, username, entryIcon)
            val dialog = if (showPopup) menu else null
            val dataset = Dataset.Builder()
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                dataset.setId("cred:${credential.uuid}")
            }
            if (AutofillCredentialCache.requireBiometric(context)) {
                AutofillPresentations.authenticate(dataset, fillIds, menu, dialog, null)
                dataset.setAuthentication(
                    biometricPending(context, credential, parsed.usernameIds, parsed.passwordIds)
                        .intentSender,
                )
            } else {
                AutofillPresentations.fill(
                    dataset = dataset,
                    usernameIds = parsed.usernameIds,
                    passwordIds = parsed.passwordIds,
                    username = credential.username,
                    password = credential.password,
                    menu = menu,
                    dialog = dialog,
                    inline = null,
                )
            }
            response.addDataset(dataset.build())
        }

        val suggestPassword = parsed.passwordIds.isNotEmpty() &&
            (matches.isEmpty() || parsed.hasNewPassword)
        if (suggestPassword) {
            val generated = AutofillPasswordGenerator.generate()
            val label = context.getString(R.string.autofill_suggest_password)
            val menu = AutofillPresentations.action(
                context = context,
                label = label,
                icon = openKeyIcon,
            )
            val dataset = Dataset.Builder()
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                dataset.setId("suggest")
            }
            AutofillPresentations.fill(
                dataset = dataset,
                usernameIds = emptyList(),
                passwordIds = parsed.passwordIds,
                username = null,
                password = generated,
                menu = menu,
                dialog = if (showPopup) menu else null,
                inline = null,
            )
            response.addDataset(dataset.build())
        }

        val manageLabel = context.getString(R.string.autofill_manage_passwords)
        val manageMenu = AutofillPresentations.action(
            context = context,
            label = manageLabel,
            icon = openKeyIcon,
            showTrailing = false,
        )
        val manage = Dataset.Builder()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            manage.setId("manage")
        }
        AutofillPresentations.authenticate(
            manage,
            fillIds,
            manageMenu,
            if (showPopup) manageMenu else null,
            null,
        )
        manage.setAuthentication(
            activityPending(
                context,
                REQUEST_MANAGE,
                Intent(context, AutofillManageActivity::class.java),
            ).intentSender,
        )
        response.addDataset(manage.build())
        return response.build()
    }

    private fun loadSiteIcon(
        context: Context,
        packageName: String?,
        iconSizePx: Int,
        fallback: android.graphics.Bitmap?,
    ): android.graphics.Bitmap? {
        val pkg = packageName.orEmpty()
        if (pkg.isBlank()) return fallback
        return AppIconHelper.bitmap(context, pkg, iconSizePx) ?: fallback
    }

    private fun biometricPending(
        context: Context,
        credential: AutofillCredential,
        usernameIds: List<AutofillId>,
        passwordIds: List<AutofillId>,
    ): PendingIntent {
        val authIntent = Intent(context, AutofillBiometricActivity::class.java).apply {
            putExtra(AutofillBiometricActivity.EXTRA_CREDENTIAL_UUID, credential.uuid)
            putParcelableArrayListExtra(
                AutofillBiometricActivity.EXTRA_USERNAME_IDS,
                ArrayList(usernameIds),
            )
            putParcelableArrayListExtra(
                AutofillBiometricActivity.EXTRA_PASSWORD_IDS,
                ArrayList(passwordIds),
            )
        }
        val requestCode = REQUEST_BIOMETRIC_BASE + (credential.uuid.hashCode() and 0xFFFF)
        return activityPending(context, requestCode, authIntent)
    }

    private fun activityPending(context: Context, requestCode: Int, intent: Intent): PendingIntent {
        var flags = PendingIntent.FLAG_CANCEL_CURRENT
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            flags = flags or PendingIntent.FLAG_MUTABLE
        }
        return PendingIntent.getActivity(context, requestCode, intent, flags)
    }
}
