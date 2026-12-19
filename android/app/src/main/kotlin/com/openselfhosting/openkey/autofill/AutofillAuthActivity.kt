package com.openselfhosting.openkey.autofill

import android.app.assist.AssistStructure
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.view.autofill.AutofillManager
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity
import com.openselfhosting.openkey.MainActivity
import com.openselfhosting.openkey.R

/**
 * Unlocks the vault for Autofill.
 *
 * When biometric unlock is available, only the system prompt is shown. After
 * success the vault is opened in the background and Autofill suggestions return
 * to the login screen. The full app opens only when a master password is required.
 */
class AutofillAuthActivity : FragmentActivity() {
    private var launchedUnlock = false
    private var ignoreNextResume = true
    private var unlocking = false
    private var completed = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (AutofillCredentialCache.isUnlocked(this)) {
            completeUnlock()
            return
        }
        AutofillAuthCoordinator.begin(this)
        if (AutofillCredentialCache.vaultBiometricUnlockEnabled(this) &&
            canUseBiometricUnlock()
        ) {
            promptBiometric()
        } else {
            launchAppUnlock()
        }
    }

    override fun onResume() {
        super.onResume()
        if (!launchedUnlock) return
        if (ignoreNextResume) {
            ignoreNextResume = false
            return
        }
        if (AutofillCredentialCache.isUnlocked(this)) {
            AutofillAuthCoordinator.notifyUnlocked()
        } else {
            AutofillAuthCoordinator.cancel()
        }
    }

    override fun onDestroy() {
        if (isFinishing) {
            FlutterAutofillHost.releaseHeadless()
        }
        super.onDestroy()
    }

    fun completeUnlock() {
        if (completed || isFinishing) return
        completed = true
        val structure = assistStructure()
        val response = structure?.let { AutofillFillResponses.buildUnlocked(this, it) }
        if (response != null) {
            val reply = Intent().putExtra(
                AutofillManager.EXTRA_AUTHENTICATION_RESULT,
                response,
            )
            setResult(RESULT_OK, reply)
        } else {
            setResult(RESULT_OK)
        }
        finish()
    }

    private fun assistStructure(): AssistStructure? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(
                AutofillManager.EXTRA_ASSIST_STRUCTURE,
                AssistStructure::class.java,
            )
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra(AutofillManager.EXTRA_ASSIST_STRUCTURE)
        }
    }

    private fun canUseBiometricUnlock(): Boolean {
        val authenticators =
            BiometricManager.Authenticators.BIOMETRIC_STRONG or
                BiometricManager.Authenticators.BIOMETRIC_WEAK
        return BiometricManager.from(this).canAuthenticate(authenticators) ==
            BiometricManager.BIOMETRIC_SUCCESS
    }

    private fun promptBiometric() {
        val executor = ContextCompat.getMainExecutor(this)
        val prompt = BiometricPrompt(
            this,
            executor,
            object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(
                    result: BiometricPrompt.AuthenticationResult,
                ) {
                    unlockInBackground()
                }

                override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                    if (errorCode == BiometricPrompt.ERROR_NEGATIVE_BUTTON ||
                        errorCode == BiometricPrompt.ERROR_USER_CANCELED ||
                        errorCode == BiometricPrompt.ERROR_CANCELED
                    ) {
                        AutofillAuthCoordinator.cancel()
                        return
                    }
                    // Hardware or lockout: fall back to the in-app password screen.
                    launchAppUnlock()
                }

                override fun onAuthenticationFailed() {
                    // Keep the prompt open for another attempt.
                }
            },
        )
        val info = BiometricPrompt.PromptInfo.Builder()
            .setTitle(getString(R.string.autofill_unlock_biometric_title))
            .setSubtitle(getString(R.string.autofill_unlock_biometric_subtitle))
            .setNegativeButtonText(getString(R.string.autofill_biometric_cancel))
            .setAllowedAuthenticators(
                BiometricManager.Authenticators.BIOMETRIC_STRONG or
                    BiometricManager.Authenticators.BIOMETRIC_WEAK,
            )
            .build()
        prompt.authenticate(info)
    }

    private fun unlockInBackground() {
        if (unlocking) return
        unlocking = true
        FlutterAutofillHost.unlock(this) { ok ->
            runOnUiThread {
                unlocking = false
                if (ok && AutofillCredentialCache.isUnlocked(this)) {
                    AutofillAuthCoordinator.notifyUnlocked()
                    if (!completed) completeUnlock()
                } else {
                    // Biometric unlock is off or the stored key could not open the vault.
                    FlutterAutofillHost.releaseHeadless()
                    launchAppUnlock()
                }
            }
        }
    }

    private fun launchAppUnlock() {
        startActivity(
            Intent(this, MainActivity::class.java).apply {
                action = MainActivity.ACTION_AUTOFILL_UNLOCK
                addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            },
        )
        launchedUnlock = true
        ignoreNextResume = true
    }
}
