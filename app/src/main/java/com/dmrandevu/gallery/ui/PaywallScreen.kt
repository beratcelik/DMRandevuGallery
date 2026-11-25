package com.dmrandevu.gallery.ui

import android.app.Activity
import androidx.compose.foundation.background
import androidx.compose.foundation.border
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
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.rememberModalBottomSheetState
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
import androidx.compose.ui.draw.clip
import androidx.compose.ui.semantics.Role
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
import com.dmrandevu.gallery.data.Me
import com.dmrandevu.gallery.data.PlanTier
import kotlinx.coroutines.launch
import java.text.NumberFormat
import java.util.Currency
import java.util.Locale

/**
 * Ödeme ekranı: girişli ama aboneliği olmayan (ya da biten) hesap. Aynı içerik galeri açıkken
 * plan değiştirmek için alttan da açılıyor ([UpgradeSheet]).
 *
 * ÜÇ PLAN (PlanTier): Instagram, Tüm kanallar, Cheto Profesyonel; her biri aylık ya da yıllık.
 * Fiyatlar Play'den geliyor, yıllığın indirimi ve aylık karşılığı burada hesaplanıyor.
 *
 * MAĞAZA KURALLARI: fiyat, dönem, deneme süresi ve otomatik yenileme satın alma düğmesinin yanında
 * yazılı olmalı; "geri yükle", kullanım koşulları ve gizlilik politikası buradan açılabilmeli.
 * Deneme yazısı ancak Play denemeli bir teklif döndürdüyse çıkıyor ([SubscriptionOffers.pick]).
 *
 * Abonelik Instagram hesabına bağlı ve sunucuda doğrulanıyor: iPhone'da alınmışsa ya da web'deki
 * Cheto üyeliğinden geliyorsa burada ikinci bir abonelik satılmıyor ([PlanTier.canBuyHere]).
 */
@Composable
fun PaywallScreen(state: AccountState.Paywall, account: AccountSession) {
    val context = LocalContext.current
    val toaster = remember(context) { Toaster(context.resources) }
    CollectNotices(account, toaster)
    Box(Modifier.fillMaxSize()) {
        PaywallContent(
            me = state.me,
            account = account,
            initialTier = PlanTier.CHANNELS,
            fullScreen = true,
            modifier = Modifier
                .fillMaxSize()
                .safeDrawingPadding()
        )
        ToastHost(toaster)
    }
}

/**
 * Galeri açıkken plan seçimi: Ayarlar'dan, kilitli bir kanaldan, dolan video hakkından ya da
 * asistandan açılıyor ve [initialTier] seçili geliyor. Plan değişince kendiliğinden kapanıyor.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun UpgradeSheet(me: Me, account: AccountSession, initialTier: PlanTier, toaster: Toaster, onDismiss: () -> Unit) {
    val openedWith = remember { me.subscription.tier }
    LaunchedEffect(me.subscription.tier) {
        if (me.subscription.tier != openedWith) onDismiss()
    }
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    ) {
        Box(Modifier.fillMaxWidth()) {
            PaywallContent(me = me, account = account, initialTier = initialTier, fullScreen = false)
            ToastHost(toaster)
        }
    }
}

/** Hesaptan gelen kısa cümleler (satın alma sonucu) bu ekranın bildiriminde. */
@Composable
fun CollectNotices(account: AccountSession, toaster: Toaster) {
    LaunchedEffect(account) {
        account.notices.collect { notice ->
            when (notice) {
                is AccountSession.Notice.Res -> toaster.show(notice.id, long = true)
                is AccountSession.Notice.Text -> toaster.show(notice.text, long = true)
            }
        }
    }
}

@Composable
private fun PaywallContent(
    me: Me,
    account: AccountSession,
    initialTier: PlanTier,
    fullScreen: Boolean,
    modifier: Modifier = Modifier
) {
    val context = LocalContext.current
    val uriHandler = LocalUriHandler.current
    val scope = rememberCoroutineScope()
    val verifying by account.verifying.collectAsStateWithLifecycle()
    val current = PlanTier.of(me.subscription.tier)
    val canBuy = PlanTier.canBuyHere(me.subscription, platform = "google")

    var offer by remember { mutableStateOf<PlayBilling.Loaded?>(null) }
    var loading by remember { mutableStateOf(true) }
    var attempt by remember { mutableIntStateOf(0) }
    LaunchedEffect(attempt) {
        loading = true
        offer = account.loadOffer()
        loading = false
    }
    var yearly by remember { mutableStateOf(false) }
    var selectedTier by remember { mutableStateOf(initialTier) }

    Column(
        modifier = modifier
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 20.dp, vertical = 16.dp),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Text(
            text = stringResource(if (fullScreen) R.string.paywall_title else R.string.plan_choose_title),
            style = MaterialTheme.typography.headlineSmall,
            color = Color.White,
            textAlign = TextAlign.Center,
            modifier = Modifier.padding(top = if (fullScreen) 24.dp else 0.dp)
        )
        me.account.igUsername?.let {
            Text(
                text = stringResource(R.string.paywall_signed_in_as, it),
                color = Color.White.copy(alpha = 0.6f),
                modifier = Modifier.padding(top = 6.dp)
            )
        }
        if (fullScreen && me.subscription.status in LAPSED) {
            Text(
                text = stringResource(R.string.paywall_lapsed),
                color = MaterialTheme.colorScheme.error,
                textAlign = TextAlign.Center,
                modifier = Modifier.padding(top = 12.dp)
            )
        }

        if (!canBuy) {
            Text(
                text = stringResource(
                    when (PlanTier.elsewhere(me.subscription)) {
                        PlanTier.Elsewhere.CHETO_MEMBERSHIP -> R.string.plan_from_web
                        PlanTier.Elsewhere.WEB_PLAN -> R.string.plan_from_web_plan
                        PlanTier.Elsewhere.WEB_TRIAL -> R.string.plan_web_trial
                        PlanTier.Elsewhere.MANAGED -> R.string.plan_managed
                        PlanTier.Elsewhere.OTHER_STORE -> R.string.plan_other_store_apple
                    }
                ),
                color = Color.White.copy(alpha = 0.85f),
                textAlign = TextAlign.Center,
                modifier = Modifier.padding(top = 24.dp)
            )
        }

        SingleChoiceSegmentedButtonRow(
            modifier = Modifier
                .fillMaxWidth()
                .padding(top = 20.dp)
        ) {
            listOf(false, true).forEachIndexed { index, isYearly ->
                SegmentedButton(
                    selected = yearly == isYearly,
                    onClick = { yearly = isYearly },
                    shape = SegmentedButtonDefaults.itemShape(index = index, count = 2)
                ) { Text(stringResource(if (isYearly) R.string.plan_yearly else R.string.plan_monthly)) }
            }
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
                val wanted = if (yearly) ONE_YEAR else ONE_MONTH
                val selectedOffer = loaded.tiers.firstOrNull { it.tier == selectedTier } ?: loaded.tiers.first()
                val selectedPlan = selectedOffer.plans.firstOrNull { it.period == wanted } ?: selectedOffer.plans.first()
                Column(
                    verticalArrangement = Arrangement.spacedBy(10.dp),
                    modifier = Modifier.padding(top = 16.dp)
                ) {
                    loaded.tiers.forEach { tierOffer ->
                        val plan = tierOffer.plans.firstOrNull { it.period == wanted } ?: tierOffer.plans.first()
                        val monthly = tierOffer.plans.firstOrNull { it.period == ONE_MONTH }
                        TierCard(
                            tier = tierOffer.tier,
                            plan = plan,
                            selected = tierOffer.tier == selectedOffer.tier,
                            current = tierOffer.tier == current && me.subscription.entitled,
                            savings = if (plan.period == ONE_YEAR && monthly != null) {
                                SubscriptionOffers.savingsPercent(monthly.priceMicros, plan.priceMicros)
                            } else {
                                null
                            },
                            perMonth = if (plan.period == ONE_YEAR) perMonthText(plan.priceMicros, loaded.currencyCode) else null,
                            onClick = { selectedTier = tierOffer.tier }
                        )
                    }
                }
                if (canBuy) {
                    Text(
                        text = priceText(selectedPlan),
                        style = MaterialTheme.typography.titleMedium,
                        color = Color.White,
                        textAlign = TextAlign.Center,
                        modifier = Modifier.padding(top = 18.dp)
                    )
                    Button(
                        onClick = { (context as? Activity)?.let { account.purchase(it, selectedOffer, selectedPlan) } },
                        enabled = !verifying,
                        colors = ButtonDefaults.buttonColors(containerColor = Color.White, contentColor = Color.Black),
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(top = 12.dp)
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
                                when {
                                    me.subscription.entitled && me.subscription.source == "store" -> R.string.plan_change
                                    selectedPlan.trial != null -> R.string.paywall_start_trial
                                    else -> R.string.paywall_subscribe
                                }
                            ),
                            style = MaterialTheme.typography.titleMedium
                        )
                    }
                }
            }
        }

        if (canBuy) {
            TextButton(
                onClick = { scope.launch { account.restore() } },
                enabled = !verifying,
                modifier = Modifier.padding(top = 8.dp)
            ) { Text(stringResource(R.string.paywall_restore)) }
        }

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
        if (fullScreen) {
            TextButton(onClick = { scope.launch { account.logout() } }) {
                Text(stringResource(R.string.paywall_switch_account), color = Color.White.copy(alpha = 0.7f))
            }
        }
    }
}

private val ONE_MONTH = SubscriptionOffers.Period(1, SubscriptionOffers.Period.Unit.MONTH)
private val ONE_YEAR = SubscriptionOffers.Period(1, SubscriptionOffers.Period.Unit.YEAR)

/** Bir planın adı, neleri açtığı ve seçili dönemdeki fiyatı. Seçilen çerçeveli. */
@Composable
private fun TierCard(
    tier: PlanTier,
    plan: SubscriptionOffers.Shown,
    selected: Boolean,
    current: Boolean,
    savings: Int?,
    perMonth: String?,
    onClick: () -> Unit
) {
    val accent = Color(0xFF7C8CFF)
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .border(
                width = if (selected) 2.dp else 1.dp,
                color = if (selected) accent else Color.White.copy(alpha = 0.25f),
                shape = RoundedCornerShape(14.dp)
            )
            .selectable(selected = selected, onClick = onClick, role = Role.RadioButton)
            .padding(horizontal = 16.dp, vertical = 14.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = stringResource(tier.title),
                style = MaterialTheme.typography.titleMedium,
                color = Color.White,
                modifier = Modifier.weight(1f)
            )
            Text(
                text = stringResource(R.string.paywall_price, plan.price, plan.period?.let { periodUnit(it) } ?: ""),
                style = MaterialTheme.typography.titleMedium,
                color = Color.White
            )
        }
        Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 4.dp)) {
            if (current) Badge(stringResource(R.string.plan_current), Color.White)
            savings?.let { Badge(stringResource(R.string.plan_savings, it), accent) }
            perMonth?.let {
                Text(
                    text = stringResource(R.string.plan_per_month, it),
                    style = MaterialTheme.typography.bodySmall,
                    color = Color.White.copy(alpha = 0.6f)
                )
            }
        }
        tier.features.forEach { feature ->
            Row(verticalAlignment = Alignment.CenterVertically, modifier = Modifier.padding(top = 6.dp)) {
                Icon(
                    imageVector = Icons.Filled.CheckCircle,
                    contentDescription = null,
                    tint = accent,
                    modifier = Modifier.size(16.dp)
                )
                Text(
                    text = stringResource(feature),
                    style = MaterialTheme.typography.bodyMedium,
                    color = Color.White.copy(alpha = 0.85f),
                    modifier = Modifier.padding(start = 8.dp)
                )
            }
        }
    }
}

@Composable
private fun Badge(text: String, color: Color) {
    Text(
        text = text,
        style = MaterialTheme.typography.labelMedium,
        color = Color.Black,
        modifier = Modifier
            .padding(end = 8.dp)
            .background(color, RoundedCornerShape(6.dp))
            .padding(horizontal = 6.dp, vertical = 2.dp)
    )
}

/** Planın adı (Ayarlar da kullanıyor). */
val PlanTier.title: Int
    get() = when (this) {
        PlanTier.IG -> R.string.plan_name_ig
        PlanTier.CHANNELS -> R.string.plan_name_channels
        PlanTier.PRO -> R.string.plan_name_pro
    }

private val PlanTier.features: List<Int>
    get() = when (this) {
        PlanTier.IG -> listOf(R.string.plan_ig_f1, R.string.plan_ig_f2, R.string.plan_common_filters)
        PlanTier.CHANNELS -> listOf(R.string.plan_channels_f1, R.string.plan_channels_f2, R.string.plan_common_filters)
        PlanTier.PRO -> listOf(R.string.plan_pro_f1, R.string.plan_pro_f2, R.string.plan_pro_f3)
    }

/** Yıllık fiyatın aylık karşılığı, mağazanın para biriminde ("₺1.800"). */
private fun perMonthText(yearlyMicros: Long, currencyCode: String): String? {
    if (yearlyMicros <= 0) return null
    return runCatching {
        NumberFormat.getCurrencyInstance(Locale.forLanguageTag("tr-TR")).apply {
            currency = Currency.getInstance(currencyCode)
            maximumFractionDigits = 0
        }.format(yearlyMicros / 12.0 / 1_000_000)
    }.getOrNull()
}

/** Sunucunun "biten" saydığı durumlar: daha önce abone olmuş, şimdi değil. */
private val LAPSED = setOf("expired", "canceled", "revoked", "on_hold", "paused")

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
