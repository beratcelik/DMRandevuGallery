package com.dmrandevu.gallery.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.drag
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.dp
import com.dmrandevu.gallery.R
import java.util.Locale

/**
 * The band the bar takes up above the action row. Everything that sits over the bottom of the
 * video (the filter rail, the undo chip) sits above this band all the time, so the bar coming and
 * going moves nothing. Thin on purpose: the Material slider, thumb and touch target together, stood
 * about 48 dp tall and pushed the rail up every time the screen was touched.
 */
val SCRUBBER_BAND = 24.dp

/**
 * The scrubber under the video: where you are, how much is left, and a thin bar to move about with.
 *
 * Kept out of [VideoPage] because that file already carries the whole screen, and this
 * needs to know nothing about players or downloads.
 */
@Composable
fun VideoScrubber(
    positionMs: Long,
    durationMs: Long,
    onScrubTo: (Long) -> Unit,
    onScrubFinished: () -> Unit,
    modifier: Modifier = Modifier,
) {
    // Until the player reports a duration there is nothing meaningful to scrub along.
    if (durationMs <= 0) return

    var dragging by remember { mutableStateOf(false) }
    // The gesture outlives recompositions; it must call the latest callbacks and duration.
    val scrubTo by rememberUpdatedState(onScrubTo)
    val finished by rememberUpdatedState(onScrubFinished)
    val duration by rememberUpdatedState(durationMs)
    val fraction = (positionMs.toFloat() / durationMs).coerceIn(0f, 1f)
    val positionLabel = stringResource(R.string.playback_position)

    Row(
        modifier = modifier
            .fillMaxWidth()
            .height(SCRUBBER_BAND)
            .padding(horizontal = 16.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(
            text = clock(positionMs),
            color = Color.White,
            style = MaterialTheme.typography.labelSmall
        )
        Canvas(
            modifier = Modifier
                .weight(1f)
                .fillMaxHeight()
                .padding(horizontal = 10.dp)
                .testTag("scrubber")
                .semantics {
                    contentDescription = positionLabel
                    stateDescription = clock(positionMs)
                }
                // The whole band takes the finger, not only the 3 dp line.
                .pointerInput(Unit) {
                    fun at(x: Float) = ((x / size.width).coerceIn(0f, 1f) * duration).toLong()
                    awaitEachGesture {
                        val down = awaitFirstDown()
                        dragging = true
                        down.consume()
                        scrubTo(at(down.position.x))
                        drag(down.id) { change ->
                            change.consume()
                            scrubTo(at(change.position.x))
                        }
                        dragging = false
                        finished()
                    }
                }
        ) {
            val y = size.height / 2
            val track = 3.dp.toPx()
            val x = fraction * size.width
            drawLine(Color.White.copy(alpha = 0.3f), Offset(0f, y), Offset(size.width, y), track, StrokeCap.Round)
            drawLine(Color.White.copy(alpha = 0.85f), Offset(0f, y), Offset(x, y), track, StrokeCap.Round)
            drawCircle(Color.White, radius = (if (dragging) 7.dp else 5.dp).toPx(), center = Offset(x, y))
        }
        Text(
            // Counting down rather than up: how much is left is the thing worth knowing.
            text = "-${clock(durationMs - positionMs)}",
            color = Color.White,
            style = MaterialTheme.typography.labelSmall
        )
    }
}

/** The badge shown while the screen is held down and the video is running fast. */
@Composable
fun SpeedBadge(speed: Int, modifier: Modifier = Modifier) {
    Box(
        modifier = modifier
            .background(Color.Black.copy(alpha = 0.55f), CircleShape)
            .padding(horizontal = 14.dp, vertical = 6.dp)
    ) {
        Text(
            text = stringResource(R.string.playback_speed, speed),
            color = Color.White,
            style = MaterialTheme.typography.labelLarge
        )
    }
}

private fun clock(ms: Long): String {
    val seconds = (ms.coerceAtLeast(0) + 500) / 1000
    return String.format(Locale.US, "%d:%02d", seconds / 60, seconds % 60)
}
