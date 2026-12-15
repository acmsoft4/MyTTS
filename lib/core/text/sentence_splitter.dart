import 'ko_normalize.dart';

/// Represents a single split sentence segment with paragraph break metadata.
class SentencePart {
  const SentencePart({
    required this.text,
    required this.hasParagraphBreak,
  });

  final String text;
  final bool hasParagraphBreak;
}

/// Utilities for pause tag encoding, sentence splitting, and Gemini chunking.
class SentenceSplitter {
  /// Private-use characters protecting `[쉼]` and `[긴 쉼]` during normalization.
  static const String pauseShort = '\uE000';
  static const String pauseLong = '\uE001';

  /// Maximum character count bundled per Gemini TTS chunk within a paragraph.
  static const int geminiChunkMaxChars = 300;

  /// Replaces user-typed `[쉼]` and `[긴 쉼]` with internal marker codepoints.
  static String markPauses(String text) {
    return text
        .replaceAll(RegExp(r'\[\s*긴\s*쉼\s*\]'), pauseLong)
        .replaceAll(RegExp(r'\[\s*쉼\s*\]'), pauseShort);
  }

  /// Restores internal markers back into readable `[쉼]` / `[긴 쉼]` tags.
  static String unmarkPauses(String text) {
    return text
        .replaceAll(pauseShort, '[쉼]')
        .replaceAll(pauseLong, '[긴 쉼]');
  }

  /// Converts internal markers into Gemini 3.8 `<short pause>` / `<long pause>`.
  static String toGeminiNewPauseTags(String text) {
    return text
        .replaceAll(pauseShort, ' <short pause> ')
        .replaceAll(pauseLong, ' <long pause> ')
        .replaceAll(RegExp(r' {2,}'), ' ')
        .trim();
  }

  /// Converts internal markers into punctuation for Gemini 2.5 preview models.
  static String toGeminiLegacyPauseTags(String text) {
    return text
        .replaceAll(RegExp(r'\s*\uE000\s*'), ', ')
        .replaceAll(RegExp(r'\s*\uE001\s*'), '… ')
        .replaceAll(RegExp(r' {2,}'), ' ')
        .trim();
  }

  /// Strips internal pause markers for device TTS engines.
  static String stripPauses(String text) {
    return text
        .replaceAll(RegExp(r'[\uE000\uE001]'), ' ')
        .replaceAll(RegExp(r' {2,}'), ' ')
        .trim();
  }

  /// Encodes pause tags and optionally runs Korean normalization.
  static String prepareForSpeech(
    String rawText, {
    required bool normalize,
    required String dict,
    bool spellCaps = true,
  }) {
    final marked = markPauses(rawText);
    if (!normalize) return marked;
    return KoNormalize.normalize(marked, dict: dict, spellCaps: spellCaps);
  }

  /// Splits text into readable sentence parts (re-splitting sentences > 140 chars).
  static List<SentencePart> split(String text) {
    final out = <SentencePart>[];
    final paragraphs = text.split(RegExp(r'\n+'));
    final sentenceRe = RegExp(r'''[^]*?[.!?…。]+["'”’)\]]*(?:\s+|$)|.+$''');

    for (var pi = 0; pi < paragraphs.length; pi++) {
      final para = paragraphs[pi];
      if (para.trim().isEmpty) continue;
      final matches = sentenceRe.allMatches(para).map((m) => m.group(0)!).toList();
      for (var si = 0; si < matches.length; si++) {
        var rest = matches[si];
        while (rest.trim().length > 140) {
          var cut = rest.lastIndexOf(', ', 130);
          if (cut < 40) cut = rest.lastIndexOf(' ', 130);
          if (cut < 40) cut = 130;
          out.add(SentencePart(
            text: rest.substring(0, cut + 1),
            hasParagraphBreak: false,
          ));
          rest = rest.substring(cut + 1);
        }
        if (rest.trim().isNotEmpty) {
          out.add(SentencePart(
            text: rest,
            hasParagraphBreak: si == matches.length - 1 && pi < paragraphs.length - 1,
          ));
        }
      }
    }
    return out;
  }

  /// Returns exclusive end index for a Gemini chunk starting at [startIndex].
  static int geminiChunkEnd(
    List<SentencePart> parts,
    int startIndex, {
    int maxChars = geminiChunkMaxChars,
  }) {
    var j = startIndex;
    var len = 0;
    while (j < parts.length) {
      final n = parts[j].text.length;
      if (j > startIndex && len + n > maxChars) break;
      len += n;
      j++;
      if (parts[j - 1].hasParagraphBreak) break;
    }
    return j;
  }

  /// Separator inserted between bundled sentences inside a Gemini chunk.
  static String gapMarker(double gapSeconds) {
    if (gapSeconds >= 0.7) return ' $pauseLong ';
    if (gapSeconds >= 0.3) return ' $pauseShort ';
    return ' ';
  }

  /// Joins normalized sentences `[startIndex, endIndex)` with gap markers.
  static String buildChunkText(
    List<SentencePart> parts,
    int startIndex,
    int endIndex, {
    required bool normalize,
    required String dict,
    required double gapSeconds,
    bool spellCaps = true,
  }) {
    final sep = gapMarker(gapSeconds);
    return parts
        .sublist(startIndex, endIndex)
        .map((p) => prepareForSpeech(
              p.text,
              normalize: normalize,
              dict: dict,
              spellCaps: spellCaps,
            ).trim())
        .join(sep)
        .trim();
  }
}
