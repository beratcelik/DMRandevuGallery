package com.dmrandevu.gallery

import android.content.Intent
import android.os.Bundle
import android.util.Log
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.annotation.OptIn
import androidx.media3.common.util.UnstableApi
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.graphics.Color
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.dmrandevu.gallery.data.AccountState
import com.dmrandevu.gallery.data.DeepLinks
import com.dmrandevu.gallery.ui.CheckingScreen
import com.dmrandevu.gallery.ui.GalleryScreen
import com.dmrandevu.gallery.ui.LoginScreen
import com.dmrandevu.gallery.ui.PaywallScreen
import com.dmrandevu.gallery.ui.UnreachableScreen
import kotlinx.coroutines.launch

/**
 * Tek etkinlik; hangi ekranın çizileceğine [AccountState] karar veriyor: giriş → ödeme → galeri.
 * Bir gezinme kütüphanesi bu kadar hedef için yalnızca dolaylılık eklerdi.
 *
 * TEK GÖREV (singleTask, manifest): Instagram girişi ve kanal bağlama tarayıcı sekmesinde bitiyor
 * ve sunucu `ai.cheto.gallery://…` ile buraya dönüyor. Etkinlik yeniden kurulmuyor, [onNewIntent]
 * alıyor ve üstündeki sekme kapanıyor.
 */
@OptIn(UnstableApi::class)
class MainActivity : ComponentActivity() {

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        ServiceLocator.init(applicationContext)
        applyDebugServer(intent)
        handleLink(intent)

        val account = ServiceLocator.account
        setContent {
            MaterialTheme(colorScheme = darkColorScheme(background = Color.Black, surface = Color(0xFF15151A))) {
                Surface(color = Color.Black) {
                    val scope = rememberCoroutineScope()
                    val state by account.state.collectAsStateWithLifecycle()
                    when (val s = state) {
                        AccountState.Checking -> CheckingScreen()
                        AccountState.Unreachable -> UnreachableScreen(
                            onRetry = account::refresh,
                            onSignOut = { scope.launch { account.logout() } }
                        )
                        is AccountState.SignedOut -> LoginScreen(s, account)
                        is AccountState.Paywall -> PaywallScreen(s, account)
                        is AccountState.Ready -> GalleryScreen(igId = s.igId, onSessionLost = account::sessionLost)
                    }
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleLink(intent)
    }

    private fun handleLink(intent: Intent?) {
        DeepLinks.parse(intent?.dataString)?.let(ServiceLocator.account::handle)
    }

    /**
     * Yalnızca hata ayıklama yapısı: yerel bir deneme sunucusuna bağlanmak için
     * `adb shell am start -n ai.cheto.gallery/com.dmrandevu.gallery.MainActivity --es server http://127.0.0.1:3111`
     * (boş değer cheto.ai'ye döndürür). Anahtar bir sunucuya ait; sunucu değişince atılıyor.
     */
    private fun applyDebugServer(intent: Intent?) {
        if (!ServiceLocator.debuggable || intent?.hasExtra(EXTRA_SERVER) != true) return
        val server = intent.getStringExtra(EXTRA_SERVER)
        if (server.orEmpty().trimEnd('/') == ServiceLocator.settings.serverOverride.orEmpty()) return
        Log.i("MainActivity", "debug server → ${server?.ifBlank { null } ?: "cheto.ai"}")
        ServiceLocator.settings.serverOverride = server
        ServiceLocator.account.signOutLocally()
    }

    private companion object {
        const val EXTRA_SERVER = "server"
    }
}
