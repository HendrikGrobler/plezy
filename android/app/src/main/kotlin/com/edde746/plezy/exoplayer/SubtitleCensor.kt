package com.edde746.plezy.exoplayer

import android.text.SpannableStringBuilder
import android.text.Spanned
import androidx.annotation.OptIn
import androidx.media3.common.text.Cue
import androidx.media3.common.util.UnstableApi

/**
 * Context-scoped, in-place subtitle cue censor for ExoPlayer text tracks.
 *
 * Uses the Jev-classified [Rule] windows (sync-shifted to audio playback time) so
 * only flagged words inside the matching cue's time window are masked.
 */
@OptIn(UnstableApi::class)
object SubtitleCensor {
  /** Tolerance around cue start/end to absorb minor embedded-vs-external SRT offsets and cue delivery timing. */
  const val CUE_TOLERANCE_MS: Long = 750L

  enum class MaskMode {
    /** Leave subtitle text untouched (audio filtering only). */
    NONE,
    /** Keep first letter, mask the rest: "Fuck" -> "F***". */
    PARTIAL,
    /** Replace every letter with '*': "Fuck" -> "****". */
    FULL,
    /** Replace entire matched word/phrase with constant "***" to hide word length. */
    FIXED;

    companion object {
      fun fromWire(value: String?): MaskMode = when (value?.lowercase()) {
        "none", "off" -> NONE
        "partial" -> PARTIAL
        "full", "complete" -> FULL
        "fixed", "constant" -> FIXED
        else -> FIXED
      }
    }
  }

  data class Rule(
    val cueStartMs: Long,
    val cueEndMs: Long,
    val words: List<String>
  )

  internal data class MaskEdit(
    val start: Int,
    val endExclusive: Int,
    val replacement: String
  )

  fun censorCues(
    cues: List<Cue>,
    positionMs: Long,
    rules: List<Rule>,
    mode: MaskMode = MaskMode.FIXED
  ): List<Cue> {
    if (mode == MaskMode.NONE || cues.isEmpty() || rules.isEmpty() || positionMs < 0L) return cues
    val activeWords = collectActiveWords(positionMs, rules)
    if (activeWords.isEmpty()) return cues

    var anyChanged = false
    val result = cues.map { cue ->
      val text = cue.text ?: return@map cue
      if (cue.bitmap != null || text.isEmpty()) return@map cue
      val edits = findMaskEdits(text.toString(), activeWords, mode)
      if (edits.isEmpty()) return@map cue

      anyChanged = true
      val censored: CharSequence = if (text is Spanned) {
        val ssb = SpannableStringBuilder(text)
        // Apply from end to start so earlier indices and spans stay valid.
        for (edit in edits.asReversed()) {
          ssb.replace(edit.start, edit.endExclusive, edit.replacement)
        }
        ssb
      } else {
        applyEditsToString(text.toString(), edits)
      }
      cue.buildUpon().setText(censored).build()
    }
    return if (anyChanged) result else cues
  }

  /** Pure-JVM entry point used by unit tests. */
  internal fun censorPlainText(
    text: String,
    positionMs: Long,
    rules: List<Rule>,
    mode: MaskMode = MaskMode.PARTIAL
  ): String {
    if (mode == MaskMode.NONE || text.isEmpty() || rules.isEmpty() || positionMs < 0L) return text
    val activeWords = collectActiveWords(positionMs, rules)
    if (activeWords.isEmpty()) return text
    val edits = findMaskEdits(text, activeWords, mode)
    if (edits.isEmpty()) return text
    return applyEditsToString(text, edits)
  }

  internal fun collectActiveWords(positionMs: Long, rules: List<Rule>): List<String> {
    val words = LinkedHashSet<String>()
    for (rule in rules) {
      if (positionMs >= rule.cueStartMs - CUE_TOLERANCE_MS &&
        positionMs <= rule.cueEndMs + CUE_TOLERANCE_MS
      ) {
        for (w in rule.words) {
          val trimmed = w.trim()
          if (trimmed.isNotEmpty()) words.add(trimmed)
        }
      }
    }
    if (words.isEmpty()) return emptyList()
    // Match longer words/phrases first so multi-word phrases aren't partially masked.
    return words.sortedByDescending { it.length }
  }

  internal fun findMaskEdits(
    text: String,
    activeWords: List<String>,
    mode: MaskMode = MaskMode.PARTIAL
  ): List<MaskEdit> {
    if (mode == MaskMode.NONE || text.isEmpty() || activeWords.isEmpty()) return emptyList()
    val claimed = BooleanArray(text.length)
    val edits = mutableListOf<MaskEdit>()

    for (word in activeWords) {
      val escaped = word.split(Regex("\\s+")).filter { it.isNotEmpty() }.joinToString("\\s+") { Regex.escape(it) }
      if (escaped.isEmpty()) continue
      val regex = Regex("(?iu)(?<![\\p{L}\\p{N}])$escaped(?![\\p{L}\\p{N}])")
      for (match in regex.findAll(text)) {
        val start = match.range.first
        val endExclusive = match.range.last + 1
        var overlaps = false
        for (i in start until endExclusive) {
          if (claimed[i]) {
            overlaps = true
            break
          }
        }
        if (overlaps) continue
        for (i in start until endExclusive) claimed[i] = true
        edits.add(MaskEdit(start, endExclusive, maskPhrase(match.value, mode)))
      }
    }

    edits.sortBy { it.start }
    return edits
  }

  private fun applyEditsToString(text: String, edits: List<MaskEdit>): String {
    val sb = StringBuilder(text)
    for (edit in edits.asReversed()) {
      sb.replace(edit.start, edit.endExclusive, edit.replacement)
    }
    return sb.toString()
  }

  internal fun maskPhrase(matched: String, mode: MaskMode = MaskMode.PARTIAL): String {
    return when (mode) {
      MaskMode.NONE -> matched
      MaskMode.FIXED -> "***"
      MaskMode.FULL -> {
        val sb = StringBuilder(matched.length)
        for (ch in matched) {
          sb.append(if (ch.isWhitespace()) ch else '*')
        }
        sb.toString()
      }
      MaskMode.PARTIAL -> {
        val sb = StringBuilder(matched.length)
        var inWord = false
        for (ch in matched) {
          if (ch.isWhitespace()) {
            sb.append(ch)
            inWord = false
          } else if (!inWord) {
            sb.append(ch)
            inWord = true
          } else {
            sb.append('*')
          }
        }
        sb.toString()
      }
    }
  }
}
