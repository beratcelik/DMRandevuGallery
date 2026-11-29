package com.dmrandevu.gallery.ui

import android.graphics.Bitmap
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.FilterQuality
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import com.dmrandevu.gallery.R
import com.dmrandevu.gallery.media.frame.VerticalFill
import com.dmrandevu.gallery.media.frame.VerticalFrame

/**
 * Ayarlar: "her zaman 9:16 dışa aktar" ve boşluğun dolgusu, arkadaki videonun bir karesiyle
 * önizlenmiş. iOS ikizi `SettingsView`'daki `verticalSection`.
 *
 * Önizleme dışa aktarmanın düzenini ([VerticalFrame]) gösteriyor; bulanıklığı ise yaklaşık: kare
 * küçültülüp büyütülüyor. Dışa aktarmadaki bulanıklık GL'de (VerticalFrameEffect).
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun VerticalExportSection(
    on: Boolean,
    fill: VerticalFill,
    frame: PreviewFrame?,
    onToggle: (Boolean) -> Unit,
    onFill: (VerticalFill) -> Unit
) {
    Text(
        text = stringResource(R.string.settings_vertical),
        style = MaterialTheme.typography.titleSmall
    )
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(top = 4.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(
            text = stringResource(R.string.settings_vertical_switch),
            style = MaterialTheme.typography.bodyMedium,
            modifier = Modifier.weight(1f)
        )
        Switch(checked = on, onCheckedChange = onToggle, modifier = Modifier.testTag("verticalSwitch"))
    }
    if (on) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .padding(vertical = 10.dp),
            contentAlignment = Alignment.Center
        ) {
            VerticalPreview(fill = fill, frame = frame, modifier = Modifier.fillMaxWidth(0.4f))
        }
        val fills = VerticalFill.entries
        SingleChoiceSegmentedButtonRow(modifier = Modifier.fillMaxWidth()) {
            fills.forEachIndexed { index, option ->
                SegmentedButton(
                    selected = option == fill,
                    onClick = { onFill(option) },
                    shape = SegmentedButtonDefaults.itemShape(index, fills.size)
                ) {
                    Text(stringResource(option.label), maxLines = 1)
                }
            }
        }
    }
    val alreadyVertical = frame != null && VerticalFrame.isVertical(frame.image.width, frame.image.height)
    Text(
        text = stringResource(
            when {
                !on -> R.string.settings_vertical_hint_off
                alreadyVertical -> R.string.settings_vertical_hint_already
                else -> R.string.settings_vertical_hint_on
            }
        ),
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        style = MaterialTheme.typography.bodySmall,
        modifier = Modifier.padding(top = 8.dp)
    )
}

/**
 * 9:16 bir kutu: ortada video karesi (sığdırılmış), çevresinde seçilen dolgu. Kare gelmediyse yatay
 * bir yer tutucu, ki düzen yine görülsün.
 */
@Composable
private fun VerticalPreview(fill: VerticalFill, frame: PreviewFrame?, modifier: Modifier = Modifier) {
    val image = remember(frame) { frame?.image?.asImageBitmap() }
    val soft = remember(frame) { frame?.image?.let { softened(it).asImageBitmap() } }
    Box(
        modifier
            .aspectRatio(VerticalFrame.ASPECT.toFloat())
            .clip(RoundedCornerShape(10.dp))
            .background(if (fill == VerticalFill.WHITE) Color.White else Color.Black)
    ) {
        if (fill == VerticalFill.BLUR && soft != null) {
            Image(
                bitmap = soft,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                filterQuality = FilterQuality.High,
                modifier = Modifier.matchParentSize()
            )
            Box(
                Modifier
                    .matchParentSize()
                    .background(Color.Black.copy(alpha = 1f - VerticalFrame.BLUR_DIM))
            )
        }
        if (image != null) {
            Image(
                bitmap = image,
                contentDescription = null,
                contentScale = ContentScale.Fit,
                modifier = Modifier.matchParentSize()
            )
        } else {
            Box(
                Modifier
                    .align(Alignment.Center)
                    .fillMaxWidth()
                    .aspectRatio(16f / 9f)
                    .background(Brush.verticalGradient(listOf(Color(0xFF2E3A46), Color(0xFFC9D3DA))))
            )
        }
    }
}

/** Kaba ama ucuz bulanıklık: kare çok küçültülüyor, gösterilirken yumuşakça büyüyor. */
internal fun softened(source: Bitmap): Bitmap {
    val width = SOFT_PIXELS
    val height = (SOFT_PIXELS * source.height / source.width.toFloat()).toInt().coerceAtLeast(1)
    return Bitmap.createScaledBitmap(source, width, height, true)
}

private val VerticalFill.label: Int
    get() = when (this) {
        VerticalFill.BLACK -> R.string.vertical_fill_black
        VerticalFill.WHITE -> R.string.vertical_fill_white
        VerticalFill.BLUR -> R.string.vertical_fill_blur
    }

/** Bulanık önizlemenin küçültüldüğü genişlik. */
private const val SOFT_PIXELS = 24
