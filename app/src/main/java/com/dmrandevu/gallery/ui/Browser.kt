package com.dmrandevu.gallery.ui

import android.content.ActivityNotFoundException
import android.content.Context
import android.util.Log
import androidx.browser.customtabs.CustomTabsIntent
import androidx.core.net.toUri

/**
 * [url]'yi uygulamanın içinde, tarayıcı sekmesinde (Custom Tab) açar; açacak tarayıcı yoksa false.
 *
 * NEDEN WEBVIEW DEĞİL: Instagram (Meta) girişini gömülü bir web görünümünde yasaklıyor ve orada
 * kişinin tarayıcıdaki Instagram oturumu da yok; her seferinde şifre yazması gerekirdi. Sekme
 * tarayıcının çerezlerini kullanıyor. Sunucu işi bitince `ai.cheto.gallery://…` ile uygulamaya
 * dönüyor ve tek görevli (singleTask) etkinlik sekmeyi kapatıp öne geliyor.
 *
 * [context] bir etkinlik olmalı: uygulama bağlamıyla sekme ayrı bir görevde açılır ve dönüşte
 * arkada açık kalır.
 */
fun openInBrowser(context: Context, url: String): Boolean = try {
    CustomTabsIntent.Builder()
        .setShowTitle(true)
        .build()
        .launchUrl(context, url.toUri())
    true
} catch (e: ActivityNotFoundException) {
    Log.w("Browser", "no browser for $url")
    false
}
