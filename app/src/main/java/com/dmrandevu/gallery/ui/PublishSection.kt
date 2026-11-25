package com.dmrandevu.gallery.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Button
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Switch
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
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.stringArrayResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.dmrandevu.gallery.R
import com.dmrandevu.gallery.data.PublishFailedException
import com.dmrandevu.gallery.data.PublishItem
import com.dmrandevu.gallery.data.PublishState
import com.dmrandevu.gallery.data.PublishWindow
import com.dmrandevu.gallery.data.UnauthorizedException
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

/** İki paylaşım arası için sunulan süreler (dakika); sunucu 15 dk ile 24 sa arasını kabul ediyor. */
private val INTERVALS = listOf(15, 30, 45, 60, 90, 120, 180, 240, 360, 720, 1440)

/**
 * Ayarlar'daki "Otomatik paylaşım" bölümü: Planla düğmesini gösterme anahtarı, pencere (günler,
 * saatler, iki paylaşım arası) ve sıra. iOS ikizi: `SettingsView.publishSection`.
 *
 * NEDEN "KAYDET" DÜĞMESİ, her değişiklikte kayıt değil: bir günü kapatıp açmak ya da saati
 * kaydırmak birkaç dokunuş sürüyor; her biri sunucuya gitseydi zamanlayıcı ara hâllerden birine
 * göre bir video başlatabilirdi.
 *
 * NEDEN MESAJLAR BÖLÜMÜN İÇİNDE: sayfa kendi penceresinde açılıyor ve uygulamanın bildirim
 * balonu arkasında kalıyor (bkz. CaptionSheet).
 */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun PublishSection(
    state: PublishState,
    buttonShown: Boolean,
    onButtonShown: (Boolean) -> Unit,
    onSave: suspend (PublishWindow) -> Unit,
    onRemove: suspend (String) -> Unit,
    onRefresh: () -> Unit,
    onSessionLost: () -> Unit
) {
    val scope = rememberCoroutineScope()
    val uriHandler = LocalUriHandler.current

    var days by remember(state.window) { mutableStateOf(state.window.days.toSet()) }
    var start by remember(state.window) { mutableIntStateOf(state.window.startHour) }
    var end by remember(state.window) { mutableIntStateOf(state.window.endHour) }
    var interval by remember(state.window) { mutableIntStateOf(state.window.intervalMinutes) }
    var busy by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }
    var messageIsError by remember { mutableStateOf(false) }

    val draft = PublishWindow(days.sorted(), start, end, interval)
    val changed = draft != state.window
    val savedText = stringResource(R.string.settings_publish_saved)
    val failedText = stringResource(R.string.publish_failed)

    // Sayfa her açıldığında sıranın son hâli: arkada zamanlayıcı ilerliyor.
    LaunchedEffect(Unit) { onRefresh() }

    fun run(block: suspend () -> Unit, success: String?) {
        busy = true
        message = null
        scope.launch {
            try {
                block()
                message = success
                messageIsError = false
            } catch (e: UnauthorizedException) {
                onSessionLost()
            } catch (e: PublishFailedException) {
                message = e.serverMessage ?: failedText
                messageIsError = true
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                message = failedText
                messageIsError = true
            } finally {
                busy = false
            }
        }
    }

    Text(text = stringResource(R.string.settings_publish), style = MaterialTheme.typography.titleSmall)
    Text(
        text = stringResource(R.string.settings_publish_hint),
        style = MaterialTheme.typography.bodySmall,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        modifier = Modifier.padding(top = 4.dp)
    )

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = 8.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(
            text = stringResource(R.string.settings_publish_button),
            style = MaterialTheme.typography.bodyMedium,
            modifier = Modifier.weight(1f)
        )
        Switch(checked = buttonShown, onCheckedChange = onButtonShown)
    }

    state.problem?.let {
        Text(
            text = it,
            color = MaterialTheme.colorScheme.error,
            style = MaterialTheme.typography.bodySmall,
            modifier = Modifier.padding(top = 4.dp)
        )
    }

    Text(
        text = stringResource(R.string.settings_publish_days),
        style = MaterialTheme.typography.labelLarge,
        modifier = Modifier.padding(top = 12.dp)
    )
    val dayNames = stringArrayResource(R.array.publish_days_short)
    FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        dayNames.forEachIndexed { i, name ->
            val day = i + 1
            FilterChip(
                selected = day in days,
                onClick = { days = if (day in days) days - day else days + day },
                label = { Text(name) }
            )
        }
    }

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = 8.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Picker(
            label = stringResource(R.string.settings_publish_from),
            value = start,
            options = (0..23).toList(),
            show = { hourText(it) },
            modifier = Modifier.weight(1f)
        ) {
            start = it
            if (end <= it) end = it + 1
        }
        Picker(
            label = stringResource(R.string.settings_publish_to),
            value = end,
            options = ((start + 1)..24).toList(),
            show = { hourText(it) },
            modifier = Modifier.weight(1f)
        ) { end = it }
    }
    Picker(
        label = stringResource(R.string.settings_publish_interval),
        value = interval,
        options = INTERVALS,
        show = { intervalText(it) },
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = 8.dp)
    ) { interval = it }

    Button(
        onClick = { run({ onSave(draft) }, savedText) },
        enabled = changed && !busy && days.isNotEmpty() && end > start,
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = 8.dp)
    ) {
        Text(stringResource(R.string.settings_publish_save))
    }

    message?.let {
        Text(
            text = it,
            color = if (messageIsError) MaterialTheme.colorScheme.error else MaterialTheme.colorScheme.primary,
            style = MaterialTheme.typography.bodyMedium,
            modifier = Modifier.padding(top = 8.dp)
        )
    }

    Text(
        text = stringResource(R.string.settings_publish_queue),
        style = MaterialTheme.typography.titleSmall,
        modifier = Modifier.padding(top = 16.dp)
    )
    if (state.items.isEmpty()) {
        Text(
            text = stringResource(R.string.settings_publish_queue_empty),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.padding(top = 4.dp)
        )
    }
    state.items.forEach { item ->
        QueueRow(
            item = item,
            busy = busy,
            onRemove = { run({ onRemove(item.id) }, null) },
            onOpen = { link -> uriHandler.openUri(link) }
        )
    }
}

@Composable
private fun QueueRow(
    item: PublishItem,
    busy: Boolean,
    onRemove: () -> Unit,
    onOpen: (String) -> Unit
) {
    val status = when {
        item.isQueued -> stringResource(R.string.publish_status_queued)
        item.isPublishing -> stringResource(R.string.publish_status_publishing)
        item.isPublished -> stringResource(R.string.publish_status_published)
        else -> stringResource(R.string.publish_status_failed)
    }
    val time = when {
        item.isQueued -> formatPublishAt(item.scheduledAt)
        item.isPublished -> formatPublishAt(item.publishedAt)
        else -> null
    }
    val statusColor = when {
        item.isFailed -> MaterialTheme.colorScheme.error
        item.isPublished -> MaterialTheme.colorScheme.primary
        else -> MaterialTheme.colorScheme.onSurface
    }
    Column(modifier = Modifier.padding(top = 10.dp)) {
        Text(
            text = listOfNotNull(status, time).joinToString(" · "),
            style = MaterialTheme.typography.labelLarge,
            color = statusColor
        )
        Text(
            text = item.caption.lineSequence().firstOrNull { it.isNotBlank() }
                ?: stringResource(R.string.publish_no_caption),
            style = MaterialTheme.typography.bodySmall,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis
        )
        item.error?.let {
            Text(text = it, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.error)
        }
        Row {
            if (item.isQueued || item.isFailed || item.isPublished) {
                TextButton(onClick = onRemove, enabled = !busy) {
                    Text(stringResource(R.string.publish_remove))
                }
            }
            item.permalink?.let { link ->
                TextButton(onClick = { onOpen(link) }) {
                    Text(stringResource(R.string.publish_open))
                }
            }
        }
    }
}

/** Bir değer seçtiren düğme + açılır liste. */
@Composable
private fun Picker(
    label: String,
    value: Int,
    options: List<Int>,
    show: @Composable (Int) -> String,
    modifier: Modifier = Modifier,
    onPick: (Int) -> Unit
) {
    var open by remember { mutableStateOf(false) }
    Box(modifier) {
        OutlinedButton(onClick = { open = true }, modifier = Modifier.fillMaxWidth()) {
            Text("$label: ${show(value)}")
        }
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            options.forEach { option ->
                DropdownMenuItem(
                    text = { Text(show(option)) },
                    onClick = {
                        open = false
                        onPick(option)
                    }
                )
            }
        }
    }
}

@Composable
private fun hourText(hour: Int): String = "%02d:00".format(hour)

@Composable
private fun intervalText(minutes: Int): String = when {
    minutes < 60 -> stringResource(R.string.publish_minutes, minutes)
    minutes % 60 == 0 -> stringResource(R.string.publish_hours, minutes / 60)
    else -> stringResource(R.string.publish_hours_minutes, minutes / 60, minutes % 60)
}
