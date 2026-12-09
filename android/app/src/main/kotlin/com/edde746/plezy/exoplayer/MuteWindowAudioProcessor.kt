package com.edde746.plezy.exoplayer

import android.util.Log
import androidx.annotation.OptIn
import androidx.media3.common.C
import androidx.media3.common.audio.AudioProcessor
import androidx.media3.common.audio.BaseAudioProcessor
import androidx.media3.common.util.UnstableApi
import java.nio.ByteBuffer
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicLong
import java.util.concurrent.atomic.AtomicReference
import kotlin.math.abs
import kotlin.math.min

/**
 * Sample-accurate, lock-free PCM audio mute processor for FamVidTV.
 *
 * Operates in the decoded PCM pipeline ahead of [PlezyRenderersFactory.channelMixProcessor],
 * allowing:
 * - Zero-glitch live updates to mute intervals (via [AtomicReference]) as SSE word timestamps arrive.
 * - Smooth 20ms linear fade-out/fade-in ramps at mute edges (no digital clicks/pops).
 * - Optional center-channel-only dialogue muting on 5.1/7.1 surround tracks (SMPTE channel index 2 = FC),
 *   keeping music and sound effects intact while muting spoken dialogue.
 * - Exact media-time tracking anchored on [onSinkBuffer] after every flush/seek without integer-division drift.
 */
@OptIn(UnstableApi::class)
class MuteWindowAudioProcessor : BaseAudioProcessor() {

  data class MuteWindow(val startUs: Long, val endUs: Long)

  companion object {
    private const val TAG = "MuteWindowAudioProc"
    const val FADE_DURATION_US = 20_000L
    private const val PTS_RESYNC_THRESHOLD_US = 50_000L
    private const val CENTER_CHANNEL_INDEX = 2
  }

  private val enabled = AtomicBoolean(false)
  private val centerChannelOnly = AtomicBoolean(false)
  private val windowsRef = AtomicReference<Array<MuteWindow>>(emptyArray())
  private val streamOffsetUs = AtomicLong(0L)

  // Playback-thread PTS anchor state (set from PositionFixAudioSink.handleBuffer / flush / reset)
  @Volatile private var pendingAnchorPtsUs: Long = Long.MIN_VALUE
  private var anchorPtsUs: Long = Long.MIN_VALUE
  private var framesSinceAnchor: Long = 0L
  private var loggedFirstBufferAfterFlush: Boolean = false
  private var lastLoggedMutedWindowStartUs: Long = Long.MIN_VALUE

  private fun safeLogI(message: String) {
    runCatching { Log.i(TAG, message) }
  }

  /**
   * Called by [AudioStreamOffsetTrackerRenderer] on `enable` / `replaceStream`.
   * Media3 adds `INITIAL_RENDERER_POSITION_OFFSET_US` (1_000_000_000_000us) to
   * renderer/sink presentation timestamps; subtracting [offsetUs] recovers 0-based media time.
   */
  fun setStreamOffsetUs(offsetUs: Long) {
    val prev = streamOffsetUs.getAndSet(offsetUs)
    if (prev != offsetUs) {
      safeLogI("Stream offset updated: ${offsetUs}us")
    }
  }

  val isFilterEnabled: Boolean
    get() = enabled.get()

  val isCenterChannelOnly: Boolean
    get() = centerChannelOnly.get()

  fun setFilterConfig(isEnabled: Boolean, muteCenterOnly: Boolean) {
    enabled.set(isEnabled)
    centerChannelOnly.set(muteCenterOnly)
    if (!isEnabled) {
      windowsRef.set(emptyArray())
    }
  }

  /**
   * Atomically replaces the active mute schedule. Safe to call from any thread while playing.
   * Input windows are sorted and merged defensively.
   */
  fun setMuteWindows(windows: List<MuteWindow>) {
    if (windows.isEmpty()) {
      windowsRef.set(emptyArray())
      return
    }
    val sorted = windows
      .filter { it.endUs > it.startUs }
      .sortedBy { it.startUs }
    if (sorted.isEmpty()) {
      windowsRef.set(emptyArray())
      return
    }
    val merged = ArrayList<MuteWindow>(sorted.size)
    var curStart = sorted[0].startUs
    var curEnd = sorted[0].endUs
    for (i in 1 until sorted.size) {
      val next = sorted[i]
      if (next.startUs <= curEnd) {
        if (next.endUs > curEnd) curEnd = next.endUs
      } else {
        merged.add(MuteWindow(curStart, curEnd))
        curStart = next.startUs
        curEnd = next.endUs
      }
    }
    merged.add(MuteWindow(curStart, curEnd))
    windowsRef.set(merged.toTypedArray())
  }

  /**
   * Called by [PositionFixAudioSink.handleBuffer] on the ExoPlayer playback thread right before
   * [DefaultAudioSink.handleBuffer] feeds PCM bytes into the processing pipeline.
   */
  fun onSinkBuffer(presentationTimeUs: Long) {
    if (presentationTimeUs == C.TIME_UNSET || presentationTimeUs == Long.MIN_VALUE) return
    val offsetUs = streamOffsetUs.get()
    val mediaPtsUs = if (offsetUs > 0L && presentationTimeUs >= offsetUs) {
      presentationTimeUs - offsetUs
    } else {
      presentationTimeUs
    }
    if (anchorPtsUs == Long.MIN_VALUE) {
      pendingAnchorPtsUs = mediaPtsUs
      if (!loggedFirstBufferAfterFlush) {
        loggedFirstBufferAfterFlush = true
        safeLogI(
          "First audio buffer: rawPts=${presentationTimeUs}us offset=${offsetUs}us " +
            "mediaMs=${mediaPtsUs / 1_000L} windows=${windowsRef.get().size} " +
            "ch=${inputAudioFormat.channelCount} sr=${inputAudioFormat.sampleRate} enc=${inputAudioFormat.encoding}"
        )
      }
      return
    }
    val sampleRate = inputAudioFormat.sampleRate
    if (sampleRate > 0) {
      val expectedPtsUs = anchorPtsUs + (framesSinceAnchor * 1_000_000L) / sampleRate
      if (abs(mediaPtsUs - expectedPtsUs) > PTS_RESYNC_THRESHOLD_US) {
        pendingAnchorPtsUs = mediaPtsUs
      }
    }
  }

  /** Called by [PositionFixAudioSink.flush] / [PositionFixAudioSink.reset]. */
  fun onSinkFlush() {
    pendingAnchorPtsUs = Long.MIN_VALUE
    anchorPtsUs = Long.MIN_VALUE
    framesSinceAnchor = 0L
    loggedFirstBufferAfterFlush = false
    lastLoggedMutedWindowStartUs = Long.MIN_VALUE
  }

  override fun onConfigure(inputAudioFormat: AudioProcessor.AudioFormat): AudioProcessor.AudioFormat {
    val isOn = enabled.get()
    safeLogI(
      "onConfigure: enabled=$isOn centerOnly=${centerChannelOnly.get()} " +
        "sr=${inputAudioFormat.sampleRate} ch=${inputAudioFormat.channelCount} enc=${inputAudioFormat.encoding}"
    )
    if (!isOn) {
      return AudioProcessor.AudioFormat.NOT_SET
    }
    if (inputAudioFormat.encoding != C.ENCODING_PCM_16BIT &&
      inputAudioFormat.encoding != C.ENCODING_PCM_FLOAT
    ) {
      return AudioProcessor.AudioFormat.NOT_SET
    }
    return inputAudioFormat
  }

  override fun onFlush() {
    anchorPtsUs = Long.MIN_VALUE
    framesSinceAnchor = 0L
  }

  override fun onReset() {
    pendingAnchorPtsUs = Long.MIN_VALUE
    anchorPtsUs = Long.MIN_VALUE
    framesSinceAnchor = 0L
  }

  override fun queueInput(inputBuffer: ByteBuffer) {
    val remaining = inputBuffer.remaining()
    if (remaining == 0) return

    val sampleRate = inputAudioFormat.sampleRate
    val channelCount = inputAudioFormat.channelCount
    val encoding = inputAudioFormat.encoding
    val bytesPerSample = if (encoding == C.ENCODING_PCM_FLOAT) 4 else 2
    val bytesPerFrame = channelCount * bytesPerSample
    if (sampleRate <= 0 || bytesPerFrame <= 0) {
      val out = replaceOutputBuffer(remaining)
      out.put(inputBuffer)
      out.flip()
      return
    }

    val pendingPts = pendingAnchorPtsUs
    if (pendingPts != Long.MIN_VALUE) {
      anchorPtsUs = pendingPts
      framesSinceAnchor = 0L
      pendingAnchorPtsUs = Long.MIN_VALUE
    }

    val frameCount = remaining / bytesPerFrame
    val out = replaceOutputBuffer(remaining)
    val windows = windowsRef.get()

    if (!enabled.get() || windows.isEmpty() || anchorPtsUs == Long.MIN_VALUE || frameCount == 0) {
      out.put(inputBuffer)
      out.flip()
      framesSinceAnchor += frameCount.toLong()
      return
    }

    val bufferStartUs = anchorPtsUs + (framesSinceAnchor * 1_000_000L) / sampleRate
    val bufferEndUs = anchorPtsUs + ((framesSinceAnchor + frameCount) * 1_000_000L) / sampleRate

    val firstOverlapIdx = findFirstOverlappingWindow(windows, bufferStartUs, bufferEndUs)
    if (firstOverlapIdx < 0) {
      // Fast path: 99%+ of audio buffers do not overlap any mute window
      out.put(inputBuffer)
      out.flip()
      framesSinceAnchor += frameCount.toLong()
      return
    }

    val muteCenter = centerChannelOnly.get() && channelCount >= 6
    val hitWindow = windows[firstOverlapIdx]
    if (hitWindow.startUs != lastLoggedMutedWindowStartUs) {
      lastLoggedMutedWindowStartUs = hitWindow.startUs
      safeLogI(
        "Muting active: window=[${hitWindow.startUs / 1_000L}ms..${hitWindow.endUs / 1_000L}ms] " +
          "at mediaMs=${bufferStartUs / 1_000L} ch=$channelCount muteCenterOnly=$muteCenter"
      )
    }
    var winIdx = firstOverlapIdx

    for (frame in 0 until frameCount) {
      val framePtsUs = anchorPtsUs + ((framesSinceAnchor + frame) * 1_000_000L) / sampleRate
      while (winIdx < windows.size && windows[winIdx].endUs <= framePtsUs) {
        winIdx++
      }
      val gain = if (winIdx < windows.size) {
        gainForWindow(framePtsUs, windows[winIdx])
      } else {
        1.0f
      }

      if (encoding == C.ENCODING_PCM_16BIT) {
        for (ch in 0 until channelCount) {
          val sample = inputBuffer.short
          val applyGain = if (muteCenter) (ch == CENTER_CHANNEL_INDEX) else true
          if (applyGain && gain < 1.0f) {
            val scaled = if (gain <= 0.0f) 0 else (sample * gain).toInt().coerceIn(Short.MIN_VALUE.toInt(), Short.MAX_VALUE.toInt())
            out.putShort(scaled.toShort())
          } else {
            out.putShort(sample)
          }
        }
      } else {
        for (ch in 0 until channelCount) {
          val sample = inputBuffer.float
          val applyGain = if (muteCenter) (ch == CENTER_CHANNEL_INDEX) else true
          if (applyGain && gain < 1.0f) {
            out.putFloat(if (gain <= 0.0f) 0.0f else sample * gain)
          } else {
            out.putFloat(sample)
          }
        }
      }
    }

    // Copy any trailing partial bytes defensively
    if (inputBuffer.hasRemaining()) {
      out.put(inputBuffer)
    }

    out.flip()
    framesSinceAnchor += frameCount.toLong()
  }

  private fun findFirstOverlappingWindow(
    windows: Array<MuteWindow>,
    bufferStartUs: Long,
    bufferEndUs: Long
  ): Int {
    // Binary search for the first window with endUs > bufferStartUs
    var lo = 0
    var hi = windows.size - 1
    var candidate = -1
    while (lo <= hi) {
      val mid = (lo + hi) ushr 1
      if (windows[mid].endUs > bufferStartUs) {
        candidate = mid
        hi = mid - 1
      } else {
        lo = mid + 1
      }
    }
    if (candidate >= 0 && windows[candidate].startUs < bufferEndUs) {
      return candidate
    }
    return -1
  }

  private fun gainForWindow(ptsUs: Long, window: MuteWindow): Float {
    if (ptsUs < window.startUs || ptsUs >= window.endUs) return 1.0f
    val durationUs = window.endUs - window.startUs
    val fadeUs = min(FADE_DURATION_US, durationUs / 2)
    if (fadeUs <= 0L) return 0.0f

    val intoWindow = ptsUs - window.startUs
    if (intoWindow < fadeUs) {
      return 1.0f - (intoWindow.toFloat() / fadeUs.toFloat())
    }
    val remaining = window.endUs - ptsUs
    if (remaining < fadeUs) {
      return 1.0f - (remaining.toFloat() / fadeUs.toFloat())
    }
    return 0.0f
  }
}
