package com.dmrandevu.gallery.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.FilterChip
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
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

/**
 * Ayarlar'daki "Otomatik paylaşım" bölümü: Planla düğmesini gösterme anahtarı, pencere (günler,
 * saatler) ve sıra. iOS ikizi: `UI/PublishSection.swift`.
 *
 * İKİ PAYLAŞIM ARASI YOK: sıradakiler pencere açıkken art arda paylaşılıyor; seçici kalktı.
 * SIRADA PAYLAŞILANLAR YOK: liste uzadıkça onlarla doluyordu (sunucu da artık göndermiyor).
 * AÇIKLAMA: satırda yalnızca ilk satırı görünüyor; tamamı, sırada bekleyende düzenlenebilir hâlde,
 * [PublishCaptionDialog]'da.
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
    onUpdateCaption: suspend (String, String) -> Unit,
    onRefresh: () -> Unit,
    onSessionLost: () -> Unit
) {
    val scope = rememberCoroutineScope()
    val uriHandler = LocalUriHandler.current

    var days by remember(state.window) { mutableStateOf(state.window.days.toSet()) }
    var start by remember(state.window) { mutableIntStateOf(state.window.startHour) }
    var end by remember(state.window) { mutableIntStateOf(state.window.endHour) }
    var busy by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }
    var messageIsError by remember { mutableStateOf(false) }

    // Açıklaması açık olan satır (null: pencere kapalı).
    var captionItem by remember { mutableStateOf<PublishItem?>(null) }

    val draft = PublishWindow(days.sorted(), start, end)
    val changed = draft != state.window
    val savedText = stringResource(R.string.settings_publish_saved)
    val failedText = stringResource(R.string.publish_failed)
    val captionSavedText = stringResource(R.string.publish_caption_saved)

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
    if (state.shown.isEmpty()) {
        Text(
            text = stringResource(R.string.settings_publish_queue_empty),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.padding(top = 4.dp)
        )
    }
    state.shown.forEach { item ->
        QueueRow(
            item = item,
            busy = busy,
            onRemove = { run({ onRemove(item.id) }, null) },
            onCaption = { captionItem = item },
            onOpen = { link -> uriHandler.openUri(link) }
        )
    }

    captionItem?.let { item ->
        PublishCaptionDialog(
            item = item,
            onDismiss = { captionItem = null },
            onSave = { caption ->
                onUpdateCaption(item.id, caption)
                message = captionSavedText
                messageIsError = false
                captionItem = null
            },
            onSessionLost = {
                captionItem = null
                onSessionLost()
            }
        )
    }
}

@Composable
private fun QueueRow(
    item: PublishItem,
    busy: Boolean,
    onRemove: () -> Unit,
    onCaption: () -> Unit,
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
            if (item.caption.isNotBlank()) {
                TextButton(onClick = onCaption) {
                    Text(
                        stringResource(
                            if (item.captionEditable) R.string.publish_caption_edit else R.string.publish_caption_show
                        )
                    )
                }
            }
            if (item.isQueued || item.isFailed) {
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

/**
 * Sıradaki bir videonun açıklamasının tamamı. Sırada bekliyorsa düzenlenip kaydediliyor; paylaşım
 * başlamışsa ya da başarısız olduysa yalnızca okunuyor.
 *
 * NEDEN AYRI BİR PENCERE: satırda açıklamanın yalnızca ilk satırı sığıyor ve sahip, sıraya aldığı
 * bir Reels'in açıklamasını paylaşılmadan önce kontrol edemiyordu.
 */
@Composable
private fun PublishCaptionDialog(
    item: PublishItem,
    onDismiss: () -> Unit,
    onSave: suspend (String) -> Unit,
    onSessionLost: () -> Unit
) {
    val scope = rememberCoroutineScope()
    var text by remember(item.id) { mutableStateOf(item.caption) }
    var saving by remember { mutableStateOf(false) }
    var failure by remember { mutableStateOf<String?>(null) }
    val failedText = stringResource(R.string.publish_failed)

    AlertDialog(
        onDismissRequest = { if (!saving) onDismiss() },
        title = { Text(stringResource(R.string.publish_caption_title)) },
        text = {
            Column {
                if (item.captionEditable) {
                    OutlinedTextField(
                        value = text,
                        onValueChange = { text = it },
                        enabled = !saving,
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(min = 160.dp, max = 360.dp)
                    )
                } else {
                    SelectionContainer {
                        Text(
                            text = item.caption,
                            modifier = Modifier
                                .heightIn(max = 360.dp)
                                .verticalScroll(rememberScrollState())
                        )
                    }
                }
                failure?.let {
                    Text(
                        text = it,
                        color = MaterialTheme.colorScheme.error,
                        style = MaterialTheme.typography.bodySmall,
                        modifier = Modifier.padding(top = 8.dp)
                    )
                }
            }
        },
        confirmButton = {
            if (item.captionEditable) {
                TextButton(
                    enabled = !saving && text.isNotBlank() && text != item.caption,
                    onClick = {
                        saving = true
                        failure = null
                        scope.launch {
                            try {
                                onSave(text)
                            } catch (e: UnauthorizedException) {
                                onSessionLost()
                            } catch (e: PublishFailedException) {
                                failure = e.serverMessage ?: failedText
                            } catch (e: CancellationException) {
                                throw e
                            } catch (e: Exception) {
                                failure = failedText
                            } finally {
                                saving = false
                            }
                        }
                    }
                ) { Text(stringResource(R.string.publish_caption_save)) }
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss, enabled = !saving) { Text(stringResource(R.string.cancel)) }
        }
    )
}
