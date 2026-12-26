package app.kode.messenger

import android.os.Bundle
import android.view.WindowManager
import androidx.activity.compose.setContent
import androidx.biometric.BiometricPrompt
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.Surface
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Modifier
import androidx.core.content.ContextCompat
import androidx.fragment.app.FragmentActivity
import app.kode.messenger.ui.KodeRoot
import app.kode.messenger.ui.kodeScheme

class MainActivity : FragmentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val model = (application as KodeApp).model
        intent?.dataString?.let { if (it.contains("meet")) model.joinMeet(it) }
        setContent {
            val scheme = kodeScheme(model.settings.theme, model.settings.accent)
            androidx.compose.material3.MaterialTheme(colorScheme = scheme) {
                Surface(Modifier.fillMaxSize(), color = scheme.background) {
                    LaunchedEffect(model.activeChat, model.incomingCall, model.activeCall) {
                        val secure = model.activeChat != null || model.activeCall != null || model.incomingCall != null
                        if (secure) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        else window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    }
                    if (model.locked) {
                        LaunchedEffect(Unit) { promptUnlock(model) }
                    }
                    KodeRoot(model) { promptUnlock(model) }
                }
            }
        }
    }

    private fun promptUnlock(model: KodeModel) {
        val prompt = BiometricPrompt(
            this,
            ContextCompat.getMainExecutor(this),
            object : BiometricPrompt.AuthenticationCallback() {
                override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) {
                    model.locked = false
                }
            },
        )
        prompt.authenticate(
            BiometricPrompt.PromptInfo.Builder()
                .setTitle(model.t("lock.title"))
                .setNegativeButtonText("PIN")
                .build(),
        )
    }
}
