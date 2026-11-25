package com.dmrandevu.gallery.ui

import android.app.Activity
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.dmrandevu.gallery.R
import com.dmrandevu.gallery.billing.PlayBilling
import com.dmrandevu.gallery.billing.SubscriptionOffers
import com.dmrandevu.gallery.data.AccountSession
import com.dmrandevu.gallery.data.AccountState
import kotlinx.coroutines.launch

/**
 * Ödeme ekranı: girişli ama aboneliği olmayan (ya da biten) hesap.
 *
 * MAĞAZA KURALLARI: fiyat, dönem, deneme süresi ve otomatik yenileme satın alma düğmesinin yanında
 * yazılı olmalı; "geri yükle", kullanım koşulları ve gizlilik politikası buradan açılabilmeli.
 * Deneme yazısı ancak Play denemeli bir teklif döndürdüyse çıkıyor ([SubscriptionOffers.pick]).
 *
 * Abonelik Instagram hesabına bağlı ve sunucuda doğrulanıyor: iPhone'da alınmışsa bu ekran hiç
 * görünmüyor. Çıkış buradan da yapılabiliyor; yanlış hesapla girildiyse ödeme yapmadan dönülebilmeli.
 */
@Composable
fun PaywallScreen(state: AccountState.Paywall, account: AccountSession) {
    val context = LocalContext.current
    val uriHandler = LocalUriHandler.current
    val scope = rememberCoroutineScope()
    val toaster = remember(context) { Toaster(context.resources) }
    val verifying by account.verifying.collectAsStateWithLifecycle()

    var offer by remember { mutableStateOf<PlayBilling.Loaded?>(null) }
    var loading by remember { mutableStateOf(true) }
    var attempt by remember { mutableIntStateOf(0) }
    LaunchedEffect(attempt) {
        loading = true
        offer = account.loadOffer()
        loading = false
    }

    LaunchedEffect(account) {
        account.notices.collect { notice ->
            when (notice) {
                is AccountSession.Notice.Res -> toaster.show(notice.id, long = true)
                is AccountSession.Notice.Text -> toaster.show(notice.text, long = true)
            }
        }
    }

    Box(Modifier.fillMaxSize()) {
        Column(
            modifier = Modifier
                .fillMaxSize()
                .safeDrawingPadding()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 24.dp, vertical = 20.dp),
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            Text(
                text = stringResource(R.string.paywall_title),
                style = MaterialTheme.typography.headlineMedium,
                color = Color.White,
                textAlign = TextAlign.Center,
                modifier = Modifier.padding(top = 32.dp)
            )
            state.me.account.igUsername?.let {
                Text(
                    text = stringResource(R.string.paywall_signed_in_as, it),
                    color = Color.White.copy(alpha = 0.6f),
                    modifier = Modifier.padding(top = 6.dp)
                )
            }
            if (state.me.subscription.status in LAPSED) {
                Text(
                    text = stringResource(R.string.paywall_lapsed),
                    color = MaterialTheme.colorScheme.error,
                    textAlign = TextAlign.Center,
                    modifier = Modifier.padding(top = 12.dp)
                )
            }

            Column(Modifier.padding(top = 28.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                Feature(stringResource(R.string.paywall_feature_channels))
                Feature(stringResource(R.string.paywall_feature_filters))
                Feature(stringResource(R.string.paywall_feature_share))
            }

            val loaded = offer
            when {
                loading -> {
                    CircularProgressIndicator(Modifier.padding(top = 36.dp))
                    Text(
                        stringResource(R.string.paywall_loading),
                        color = Color.White.copy(alpha = 0.6f),
                        modifier = Modifier.padding(top = 8.dp)
                    )
                }

                loaded == null -> {
                    Text(
                        text = stringResource(R.string.paywall_unavailable),
                        color = Color.White.copy(alpha = 0.8f),
                        textAlign = TextAlign.Center,
                        modifier = Modifier.padding(top = 36.dp)
                    )
                    TextButton(onClick = { attempt++ }) { Text(stringResource(R.string.retry)) }
                }

                else -> {
                    Text(
                        text = priceText(loaded.shown),
                        style = MaterialTheme.typography.titleMedium,
                        color = Color.White,
                        textAlign = TextAlign.Center,
                        modifier = Modifier.padding(top = 36.dp)
                    )
                    Button(
                        onClick = { (context as? Activity)?.let { account.purchase(it, loaded) } },
                        enabled = !verifying,
                        colors = ButtonDefaults.buttonColors(containerColor = Color.White, contentColor = Color.Black),
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(top = 14.dp)
                            .height(52.dp)
                    ) {
                        if (verifying) {
                            CircularProgressIndicator(
                                color = Color.Black,
                                strokeWidth = 2.dp,
                                modifier = Modifier
                                    .padding(end = 12.dp)
                                    .size(18.dp)
                            )
                        }
                        Text(
                            stringResource(
                                if (loaded.shown.trial != null) R.string.paywall_start_trial else R.string.paywall_subscribe
                            ),
                            style = MaterialTheme.typography.titleMedium
                        )
                    }
                }
            }

            TextButton(
                onClick = { scope.launch { account.restore() } },
                enabled = !verifying,
                modifier = Modifier.padding(top = 8.dp)
            ) { Text(stringResource(R.string.paywall_restore)) }

            Text(
                text = stringResource(R.string.paywall_renewal_notice),
                style = MaterialTheme.typography.bodySmall,
                color = Color.White.copy(alpha = 0.5f),
                textAlign = TextAlign.Center,
                modifier = Modifier.padding(top = 16.dp)
            )
            Row(horizontalArrangement = Arrangement.Center, modifier = Modifier.padding(top = 4.dp)) {
                TextButton(onClick = { uriHandler.openUri(TERMS_OF_USE_URL) }) {
                    Text(stringResource(R.string.terms_of_use))
                }
                TextButton(onClick = { uriHandler.openUri(PRIVACY_POLICY_URL) }) {
                    Text(stringResource(R.string.settings_privacy))
                }
            }
            TextButton(onClick = { scope.launch { account.logout() } }) {
                Text(stringResource(R.string.paywall_switch_account), color = Color.White.copy(alpha = 0.7f))
            }
        }
        ToastHost(toaster)
    }
}

/** Sunucunun "biten" saydığı durumlar: daha önce abone olmuş, şimdi değil. */
private val LAPSED = setOf("expired", "canceled", "revoked", "on_hold", "paused")

@Composable
private fun Feature(text: String) {
    Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.fillMaxWidth()) {
        Icon(
            imageVector = Icons.Filled.CheckCircle,
            contentDescription = null,
            tint = Color(0xFF7C8CFF),
            modifier = Modifier.size(22.dp)
        )
        Text(text, color = Color.White, modifier = Modifier.padding(start = 12.dp))
    }
}

@Composable
private fun priceText(shown: SubscriptionOffers.Shown): String {
    val unit = shown.period?.let { periodUnit(it) } ?: stringResource(R.string.period_unit_month)
    val trial = shown.trial
    return if (trial != null) {
        stringResource(R.string.paywall_price_trial, periodLength(trial), shown.price, unit)
    } else {
        stringResource(R.string.paywall_price, shown.price, unit)
    }
}

/** "7 gün", "1 hafta": deneme süresi. */
@Composable
private fun periodLength(period: SubscriptionOffers.Period): String = stringResource(
    when (period.unit) {
        SubscriptionOffers.Period.Unit.DAY -> R.string.period_day
        SubscriptionOffers.Period.Unit.WEEK -> R.string.period_week
        SubscriptionOffers.Period.Unit.MONTH -> R.string.period_month
        SubscriptionOffers.Period.Unit.YEAR -> R.string.period_year
    },
    period.count
)

/** "ay" ya da "3 ay": fiyatın yanındaki dönem. */
@Composable
private fun periodUnit(period: SubscriptionOffers.Period): String =
    if (period.count == 1) {
        stringResource(
            when (period.unit) {
                SubscriptionOffers.Period.Unit.DAY -> R.string.period_unit_day
                SubscriptionOffers.Period.Unit.WEEK -> R.string.period_unit_week
                SubscriptionOffers.Period.Unit.MONTH -> R.string.period_unit_month
                SubscriptionOffers.Period.Unit.YEAR -> R.string.period_unit_year
            }
        )
    } else {
        periodLength(period)
    }
