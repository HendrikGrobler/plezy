package com.edde746.plezy.exoplayer

import org.junit.Assert.assertEquals
import org.junit.Test

class SubtitleCensorTest {

  @Test
  fun censorsFlaggedWordsOnlyInsideMatchingCueWindow() {
    val rules = listOf(
      SubtitleCensor.Rule(cueStartMs = 13_500L, cueEndMs = 15_000L, words = listOf("dick"))
    )

    assertEquals(
      "My friend Dick is here.",
      SubtitleCensor.censorPlainText("My friend Dick is here.", positionMs = 10_000L, rules = rules)
    )
    assertEquals(
      "Don't be such a d***!",
      SubtitleCensor.censorPlainText("Don't be such a dick!", positionMs = 14_000L, rules = rules)
    )
  }

  @Test
  fun supportsAllFourMaskModes() {
    val rules = listOf(
      SubtitleCensor.Rule(
        cueStartMs = 294_000L,
        cueEndMs = 299_000L,
        words = listOf("Fuck", "asshole", "son of a bitch")
      )
    )
    val input = "\"Fuck!\" That asshole son of a bitch!"

    assertEquals(
      input,
      SubtitleCensor.censorPlainText(input, 295_000L, rules, SubtitleCensor.MaskMode.NONE)
    )
    assertEquals(
      "\"F***!\" That a****** s** o* a b****!",
      SubtitleCensor.censorPlainText(input, 295_000L, rules, SubtitleCensor.MaskMode.PARTIAL)
    )
    assertEquals(
      "\"****!\" That ******* *** ** * *****!",
      SubtitleCensor.censorPlainText(input, 295_000L, rules, SubtitleCensor.MaskMode.FULL)
    )
    assertEquals(
      "\"***!\" That *** ***!",
      SubtitleCensor.censorPlainText(input, 295_000L, rules, SubtitleCensor.MaskMode.FIXED)
    )
  }

  @Test
  fun avoidsSubstringFalsePositives() {
    val rules = listOf(
      SubtitleCensor.Rule(cueStartMs = 5_000L, cueEndMs = 8_000L, words = listOf("ass"))
    )

    assertEquals(
      "Classic brass glasses, a**!",
      SubtitleCensor.censorPlainText("Classic brass glasses, ass!", positionMs = 6_000L, rules = rules)
    )
  }

  @Test
  fun appliesToleranceAroundCueBoundaries() {
    val rules = listOf(
      SubtitleCensor.Rule(cueStartMs = 10_000L, cueEndMs = 12_000L, words = listOf("shit"))
    )

    assertEquals(
      "Oh ***.",
      SubtitleCensor.censorPlainText("Oh shit.", positionMs = 9_500L, rules = rules, mode = SubtitleCensor.MaskMode.FIXED)
    )
    assertEquals(
      "Oh shit.",
      SubtitleCensor.censorPlainText("Oh shit.", positionMs = 8_000L, rules = rules, mode = SubtitleCensor.MaskMode.FIXED)
    )
  }
}
