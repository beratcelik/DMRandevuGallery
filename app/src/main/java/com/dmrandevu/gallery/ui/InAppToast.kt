package com.dmrandevu.gallery.ui

import android.content.res.Resources
import androidx.annotation.StringRes
import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay

/**
 * Videonun üstünde beliren ve kendiliğinden kaybolan kısa bildirim. iOS ikizi: `ToastView`
 * (GalleryView.swift); görünüşü ondan alındı.
 *
 * NEDEN SİSTEMİN TOAST'I DEĞİL: Android 12'den beri sistem her Toast'ın yanına uygulamanın
 * simgesini koyuyor ve bunu kapatmanın bir yolu yok. Filtre düğmelerine her basışta logo da
 * çıkıyordu; tanıtım videosunda istenmedi. Bu bildirim uygulamanın kendi penceresinde çiziliyor.
 *
 * BEDELİ: uygulama arka plandayken görünmüyor. Instagram'a devrederken söylenen cümle ("Reels
 * açılıyor — caption panoda") artık Instagram'ın üstünde durmuyor. iPhone'da da hiç durmuyordu.
 */
@Stable
class Toaster(private val resources: Resources) {

    /** Kimliğiyle ayırt ediliyor: aynı cümle art arda gelirse süre baştan başlıyor. */
    class Message internal constructor(val text: CharSequence, val long: Boolean)

    var current by mutableStateOf<Message?>(null)
        private set

    fun show(text: CharSequence, long: Boolean = false) {
        current = Message(text, long)
    }

    fun show(@StringRes res: Int, long: Boolean = false) = show(resources.getText(res), long)

    /** Yalnızca hâlâ gösterilen buysa: arada gelen yeni bir cümleyi erken silmesin. */
    internal fun dismiss(message: Message) {
        if (current === message) current = null
    }
}

/**
 * [toaster]'ın o anki cümlesini alt ortada gösterir. Dokunuşları tutmuyor; arkasındaki düğmeler
 * çalışmaya devam ediyor.
 *
 * NEDEN BİRDEN FAZLA YERDE: alttan açılan sayfalar (caption) kendi pencerelerinde duruyor ve
 * galerinin bildirimini örtüyor. Sayfa kendi içine bir tane daha koyuyor; ikisi aynı [Toaster]'ı
 * okuduğu için sayfa kapanınca cümle galeride kalmaya devam ediyor.
 */
@Composable
fun ToastHost(toaster: Toaster, modifier: Modifier = Modifier) {
    val message = toaster.current
    LaunchedEffect(message) {
        val shown = message ?: return@LaunchedEffect
        delay(if (shown.long) LONG_MS else SHORT_MS)
        toaster.dismiss(shown)
    }
    Box(modifier.fillMaxSize(), contentAlignment = Alignment.BottomCenter) {
        Crossfade(targetState = message, animationSpec = tween(200), label = "toast") { shown ->
            if (shown != null) {
                Text(
                    text = shown.text.toString(),
                    color = Color.White,
                    style = MaterialTheme.typography.bodyMedium,
                    textAlign = TextAlign.Center,
                    modifier = Modifier
                        .padding(horizontal = 32.dp)
                        .padding(bottom = 120.dp)
                        .background(Color.Black.copy(alpha = 0.82f), RoundedCornerShape(12.dp))
                        .padding(horizontal = 16.dp, vertical = 12.dp)
                )
            }
        }
    }
}

// Sistemin Toast.LENGTH_SHORT / LENGTH_LONG süreleri: kullanıcılar bunlara alışık.
private const val SHORT_MS = 2_000L
private const val LONG_MS = 3_500L
