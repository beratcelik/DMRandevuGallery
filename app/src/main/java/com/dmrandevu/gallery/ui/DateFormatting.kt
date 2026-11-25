package com.dmrandevu.gallery.ui

import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

private val TR = Locale("tr", "TR")
private val TIME = DateTimeFormatter.ofPattern("HH:mm", TR)
private val DAY_MONTH = DateTimeFormatter.ofPattern("d MMMM", TR)
private val DAY_MONTH_YEAR = DateTimeFormatter.ofPattern("d MMMM yyyy", TR)
private val WEEKDAY = DateTimeFormatter.ofPattern("EEEE", TR)

/**
 * When a video reached us on Instagram, phrased the way the operator thinks about it:
 * today and yesterday are named, anything older gets its date (with the year only when it
 * is not the current one). Returns null for a missing or unparseable timestamp, so callers
 * can simply omit the label.
 */
fun formatSentAt(isoTimestamp: String?): String? {
    if (isoTimestamp.isNullOrBlank()) return null
    val instant = runCatching { Instant.parse(isoTimestamp) }.getOrNull() ?: return null
    val moment = instant.atZone(ZoneId.systemDefault())
    val date = moment.toLocalDate()
    val today = LocalDate.now()
    val time = moment.format(TIME)

    return when {
        date == today -> "Bugün $time"
        date == today.minusDays(1) -> "Dün $time"
        date.year == today.year -> "${moment.format(DAY_MONTH)} $time"
        else -> "${moment.format(DAY_MONTH_YEAR)} $time"
    }
}

/**
 * When a queued Reel is expected to go out (or went out), as the owner plans a week: today,
 * tomorrow and yesterday by name, the coming days of this week by weekday ("Salı 10:00"), anything
 * further by date. Null for a missing or unparseable timestamp.
 */
fun formatPublishAt(isoTimestamp: String?): String? {
    if (isoTimestamp.isNullOrBlank()) return null
    val instant = runCatching { Instant.parse(isoTimestamp) }.getOrNull() ?: return null
    val moment = instant.atZone(ZoneId.systemDefault())
    val date = moment.toLocalDate()
    val today = LocalDate.now()
    val time = moment.format(TIME)
    return when {
        date == today -> "Bugün $time"
        date == today.plusDays(1) -> "Yarın $time"
        date == today.minusDays(1) -> "Dün $time"
        date.isAfter(today) && date.isBefore(today.plusDays(7)) ->
            "${moment.format(WEEKDAY).replaceFirstChar { it.titlecase(TR) }} $time"
        date.year == today.year -> "${moment.format(DAY_MONTH)} $time"
        else -> "${moment.format(DAY_MONTH_YEAR)} $time"
    }
}

/**
 * Bir aboneliğin yenileneceği ya da biteceği gün: "25 Aralık", başka bir yıldaysa "3 Ocak 2027".
 * Tarih yoksa tire; cümle yine okunur kalıyor.
 */
fun formatDate(instant: Instant?): String {
    if (instant == null) return "—"
    val date = instant.atZone(ZoneId.systemDefault()).toLocalDate()
    return if (date.year == LocalDate.now().year) date.format(DAY_MONTH) else date.format(DAY_MONTH_YEAR)
}
