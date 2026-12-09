package com.edde746.plezy.exoplayer

import androidx.media3.common.C
import androidx.media3.common.audio.AudioProcessor
import androidx.media3.common.util.UnstableApi
import java.nio.ByteBuffer
import java.nio.ByteOrder
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

@OptIn(UnstableApi::class)
class MuteWindowAudioProcessorTest {

  private fun makePcm16Buffer(frames: Int, channels: Int, sampleValue: Short = 10_000): ByteBuffer {
    val buf = ByteBuffer.allocateDirect(frames * channels * 2).order(ByteOrder.nativeOrder())
    for (f in 0 until frames) {
      for (c in 0 until channels) {
        buf.putShort(sampleValue)
      }
    }
    buf.flip()
    return buf
  }

  @Test
  fun disabledProcessorStaysInactive() {
    val processor = MuteWindowAudioProcessor()
    processor.configure(AudioProcessor.AudioFormat(48_000, 2, C.ENCODING_PCM_16BIT))
    assertFalse(processor.isActive)
  }

  @Test
  fun mutesExactWindowWithSmoothRampOnStereoPcm16() {
    val sampleRate = 1_000 // 1 sample = 1ms for crystal-clear test assertions
    val processor = MuteWindowAudioProcessor()
    processor.setFilterConfig(isEnabled = true, muteCenterOnly = false)
    processor.configure(AudioProcessor.AudioFormat(sampleRate, 2, C.ENCODING_PCM_16BIT))
    processor.flush()
    assertTrue(processor.isActive)

    // Mute 100ms .. 300ms (with 20ms ramp: 100..120 fade-out, 120..280 silent, 280..300 fade-in)
    processor.setMuteWindows(listOf(MuteWindowAudioProcessor.MuteWindow(100_000L, 300_000L)))

    val input = makePcm16Buffer(frames = 400, channels = 2, sampleValue = 10_000)
    processor.onSinkBuffer(0L)
    processor.queueInput(input)
    val out = processor.output.order(ByteOrder.nativeOrder())

    fun leftAtMs(ms: Int): Short = out.getShort(ms * 4)

    // Before mute window: untouched
    assertEquals(10_000.toShort(), leftAtMs(50))
    // Mid fade-out (110ms = 50% gain)
    assertTrue("expected ~5000 at 110ms, got ${leftAtMs(110)}", leftAtMs(110) in 4500..5500)
    // Deep inside mute window: dead silent
    assertEquals(0.toShort(), leftAtMs(150))
    assertEquals(0.toShort(), leftAtMs(250))
    // Mid fade-in (290ms = 50% gain)
    assertTrue("expected ~5000 at 290ms, got ${leftAtMs(290)}", leftAtMs(290) in 4500..5500)
    // After mute window: untouched
    assertEquals(10_000.toShort(), leftAtMs(350))
  }

  @Test
  fun centerChannelOnlyMutesOnlyIndex2OnFivePointOne() {
    val sampleRate = 1_000
    val processor = MuteWindowAudioProcessor()
    processor.setFilterConfig(isEnabled = true, muteCenterOnly = true)
    processor.configure(AudioProcessor.AudioFormat(sampleRate, 6, C.ENCODING_PCM_16BIT))
    processor.flush()

    processor.setMuteWindows(listOf(MuteWindowAudioProcessor.MuteWindow(100_000L, 300_000L)))
    val input = makePcm16Buffer(frames = 400, channels = 6, sampleValue = 10_000)
    processor.onSinkBuffer(0L)
    processor.queueInput(input)
    val out = processor.output.order(ByteOrder.nativeOrder())

    // At 200ms (center of mute window): FL(0), FR(1), LFE(3), BL(4), BR(5) untouched; FC(2) = 0
    val frameByteOffset = 200 * 6 * 2
    assertEquals(10_000.toShort(), out.getShort(frameByteOffset + 0 * 2))
    assertEquals(10_000.toShort(), out.getShort(frameByteOffset + 1 * 2))
    assertEquals(0.toShort(), out.getShort(frameByteOffset + 2 * 2))
    assertEquals(10_000.toShort(), out.getShort(frameByteOffset + 3 * 2))
    assertEquals(10_000.toShort(), out.getShort(frameByteOffset + 4 * 2))
    assertEquals(10_000.toShort(), out.getShort(frameByteOffset + 5 * 2))
  }

  @Test
  fun seekResyncsPtsAndHotSwappedWindowsTakeEffectImmediately() {
    val sampleRate = 1_000
    val processor = MuteWindowAudioProcessor()
    processor.setFilterConfig(isEnabled = true, muteCenterOnly = false)
    processor.configure(AudioProcessor.AudioFormat(sampleRate, 2, C.ENCODING_PCM_16BIT))
    processor.flush()

    // Start with empty mute list (simulating SSE not yet arrived)
    val buf1 = makePcm16Buffer(frames = 100, channels = 2, sampleValue = 8_000)
    processor.onSinkBuffer(0L)
    processor.queueInput(buf1)
    assertEquals(8_000.toShort(), processor.output.order(ByteOrder.nativeOrder()).getShort(50 * 4))

    // Hot-swap mute window at 60s..60.3s and simulate a seek to 59.9s
    processor.setMuteWindows(listOf(MuteWindowAudioProcessor.MuteWindow(60_000_000L, 60_300_000L)))
    processor.onSinkFlush()
    processor.flush()

    val buf2 = makePcm16Buffer(frames = 500, channels = 2, sampleValue = 8_000)
    processor.onSinkBuffer(59_900_000L)
    processor.queueInput(buf2)
    val out2 = processor.output.order(ByteOrder.nativeOrder())

    // 50ms into buf2 = 59.95s (before mute) -> 8000
    assertEquals(8_000.toShort(), out2.getShort(50 * 4))
    // 250ms into buf2 = 60.15s (inside mute) -> 0
    assertEquals(0.toShort(), out2.getShort(250 * 4))
    // 450ms into buf2 = 60.35s (after mute) -> 8000
    assertEquals(8_000.toShort(), out2.getShort(450 * 4))
  }

  @Test
  fun subtractsMedia3RendererStreamOffsetBeforeMatchingMuteWindows() {
    val sampleRate = 1_000
    val media3OffsetUs = 1_000_000_000_000L // Media3 INITIAL_RENDERER_POSITION_OFFSET_US
    val processor = MuteWindowAudioProcessor()
    processor.setFilterConfig(isEnabled = true, muteCenterOnly = false)
    processor.setStreamOffsetUs(media3OffsetUs)
    processor.configure(AudioProcessor.AudioFormat(sampleRate, 2, C.ENCODING_PCM_16BIT))
    processor.flush()

    // Mute 294.7s .. 295.1s in 0-based media time
    processor.setMuteWindows(listOf(MuteWindowAudioProcessor.MuteWindow(294_700_000L, 295_100_000L)))

    // Feed buffer starting at 294.5s media time shifted by Media3's 1e12us renderer offset
    val buf = makePcm16Buffer(frames = 800, channels = 2, sampleValue = 9_000)
    processor.onSinkBuffer(media3OffsetUs + 294_500_000L)
    processor.queueInput(buf)
    val out = processor.output.order(ByteOrder.nativeOrder())

    // 100ms in = 294.6s (before mute) -> untouched
    assertEquals(9_000.toShort(), out.getShort(100 * 4))
    // 400ms in = 294.9s (inside mute) -> 0
    assertEquals(0.toShort(), out.getShort(400 * 4))
    // 700ms in = 295.2s (after mute) -> untouched
    assertEquals(9_000.toShort(), out.getShort(700 * 4))
  }
}
