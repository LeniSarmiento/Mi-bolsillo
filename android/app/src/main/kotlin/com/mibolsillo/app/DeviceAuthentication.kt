package com.mibolsillo.app

import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.os.Build
import android.provider.Settings
import androidx.activity.result.contract.ActivityResultContracts
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity
import io.flutter.plugin.common.MethodChannel

internal class DeviceAuthentication(private val activity: FragmentActivity) {
    private var pending: MethodChannel.Result? = null
    private var prompt: BiometricPrompt? = null
    private var disposed = false
    private val credentialLauncher = activity.registerForActivityResult(
        ActivityResultContracts.StartActivityForResult()
    ) { result -> finish(result.resultCode == Activity.RESULT_OK) }
    private val keyguard get() = activity.getSystemService(Context.KEYGUARD_SERVICE) as KeyguardManager
    fun handle(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        if (disposed) { result.error("security_unavailable", "Actividad cerrada", null); return }
        try {
            when (call.method) {
                "configured" -> result.success(keyguard.isDeviceSecure)
                "settings" -> { activity.startActivity(Intent(Settings.ACTION_SECURITY_SETTINGS)); result.success(null) }
                "databaseKey" -> result.success(LocalVault.databaseKey(activity))
                "authenticate" -> authenticate((call.arguments as? String)?.take(120) ?: "Confirma tu identidad", result)
                else -> result.notImplemented()
            }
        } catch (_: Exception) {
            if (pending === result) pending = null
            result.error("security_unavailable", "No se pudo verificar la seguridad del dispositivo", null)
        }
    }
    private fun authenticate(reason: String, result: MethodChannel.Result) {
        if (pending != null || !keyguard.isDeviceSecure) { result.success(false); return }
        pending = result
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val current = result
            prompt = BiometricPrompt(activity, ContextCompat.getMainExecutor(activity),
                object : BiometricPrompt.AuthenticationCallback() {
                    override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) {
                        if (pending === current && !disposed) finish(true)
                    }
                    override fun onAuthenticationError(errorCode: Int, errString: CharSequence) {
                        if (pending === current) finish(false)
                    }
                })
            prompt!!.authenticate(BiometricPrompt.PromptInfo.Builder()
                .setTitle("Mi Bolsillo").setSubtitle(reason)
                .setAllowedAuthenticators(BiometricManager.Authenticators.BIOMETRIC_STRONG or BiometricManager.Authenticators.DEVICE_CREDENTIAL)
                .build())
        } else {
            // AndroidX does not support STRONG | DEVICE_CREDENTIAL below API 30.
            // Retain the existing credential-only policy; only the intent factory
            // is legacy, its launch/result dispatch now uses AndroidX.
            @Suppress("DEPRECATION")
            val intent = keyguard.createConfirmDeviceCredentialIntent("Mi Bolsillo", reason)
            if (intent == null) finish(false) else credentialLauncher.launch(intent)
        }
    }
    private fun finish(accepted: Boolean) {
        val result = pending
        pending = null
        prompt = null
        result?.success(accepted)
    }
    fun dispose() {
        disposed = true
        prompt?.cancelAuthentication()
        finish(false)
        credentialLauncher.unregister()
    }
}
