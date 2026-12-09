import 'dart:convert';

enum FamvidCategory {
  blasphemy,
  profanity,
  sexual,
  slur;

  String get id => name;

  String get label => switch (this) {
    FamvidCategory.blasphemy => 'Blasphemy',
    FamvidCategory.profanity => 'Profanity',
    FamvidCategory.sexual => 'Sexual Language',
    FamvidCategory.slur => 'Slurs',
  };

  String get description => switch (this) {
    FamvidCategory.blasphemy => 'Exclamations and curses using religious names (reverent uses and titles stay untouched).',
    FamvidCategory.profanity => 'Swear words and vulgar insults classified in scene context.',
    FamvidCategory.sexual => 'Crude anatomy, sexual innuendo, and explicit sexual language (medical/literal uses stay untouched).',
    FamvidCategory.slur => 'Identity-directed slurs and taunts (neutral descriptions and figurative uses stay untouched).',
  };

  /// Ordered severity options available for this category (from Off to broadest).
  List<String> get thresholdOptions => switch (this) {
    FamvidCategory.profanity => const ['off', 'strong', 'moderate', 'mild'],
    FamvidCategory.blasphemy ||
    FamvidCategory.sexual ||
    FamvidCategory.slur => const ['off', 'strong', 'mild'],
  };

  /// Severities present in the catalog for this category (ordered Mild -> Strong).
  List<String> get wordSeverities => switch (this) {
    FamvidCategory.profanity => const ['mild', 'moderate', 'strong'],
    FamvidCategory.blasphemy ||
    FamvidCategory.sexual ||
    FamvidCategory.slur => const ['mild', 'strong'],
  };

  String thresholdTitle(String threshold) => switch (threshold) {
    'off' => 'Off',
    'strong' => 'Strong only',
    'moderate' => 'Moderate & Strong',
    'mild' => this == FamvidCategory.profanity ? 'Mild, Moderate & Strong' : 'Mild & Strong',
    _ => threshold,
  };

  String thresholdExamples(String threshold) => switch ((this, threshold)) {
    (_, 'off') => 'Allow all words in this category',
    (FamvidCategory.blasphemy, 'strong') => 'e.g. Jesus, Christ, g*dd*mn / g*dd*mmit',
    (FamvidCategory.blasphemy, 'mild') => 'e.g. God, Lord, Jesus, Christ, g*dd*mn',
    (FamvidCategory.profanity, 'strong') => 'e.g. f*ck, m*therf*cker, c*nt',
    (FamvidCategory.profanity, 'moderate') => 'e.g. sh*t, bullsh*t, b*tch, a**hole, pr*ck, f*ck, c*nt',
    (FamvidCategory.profanity, 'mild') => 'e.g. d*mn, h*ll, cr*p, p*ss, bloody, sh*t, b*tch, f*ck',
    (FamvidCategory.sexual, 'strong') => 'e.g. c*ck, d*ck, p*ssy, wh*re, sl*t, explicit sexual f*ck',
    (FamvidCategory.sexual, 'mild') => 'e.g. b**bs, t*ts, b*lls, h*rny, plus all strong sexual language',
    (FamvidCategory.slur, 'strong') => 'e.g. n***er, f*ggot, r*tard, tr*nny, k*ke, ch*nk',
    (FamvidCategory.slur, 'mild') => 'e.g. deaf/crippled (as taunts), plus all strong slurs',
    _ => '',
  };

  String shortThresholdLabel(String threshold) => switch (threshold) {
    'off' => 'Off',
    'strong' => 'Strong',
    'moderate' => 'Moderate+',
    'mild' => 'Mild+',
    _ => threshold,
  };
}

class FamvidWordEntry {
  final FamvidCategory category;
  final String wordId;
  final String uiLabel;
  final String severity; // 'mild' | 'moderate' | 'strong'
  final List<String> displayTokens;

  const FamvidWordEntry({
    required this.category,
    required this.wordId,
    required this.uiLabel,
    required this.severity,
    required this.displayTokens,
  });

  String get overrideKey => '${category.id}:$wordId';
}

/// Exact 42 named word groups matching the VeilMode catalog.
const List<FamvidWordEntry> famvidWordCatalog = [
  // Blasphemy (5)
  FamvidWordEntry(category: FamvidCategory.blasphemy, wordId: 'god', uiLabel: 'God', severity: 'mild', displayTokens: ['god', 'gods']),
  FamvidWordEntry(category: FamvidCategory.blasphemy, wordId: 'lord', uiLabel: 'Lord', severity: 'mild', displayTokens: ['lord', 'lords']),
  FamvidWordEntry(category: FamvidCategory.blasphemy, wordId: 'jesus', uiLabel: 'Jesus', severity: 'strong', displayTokens: ['jesus']),
  FamvidWordEntry(category: FamvidCategory.blasphemy, wordId: 'christ', uiLabel: 'Christ', severity: 'strong', displayTokens: ['christ']),
  FamvidWordEntry(category: FamvidCategory.blasphemy, wordId: 'goddamn', uiLabel: 'G*dd*mn / g*dd*mmit', severity: 'strong', displayTokens: ['g*dd*mn', 'g*dd*mned', 'g*dd*mmit', 'g*dd*mnit']),

  // Profanity (18)
  FamvidWordEntry(category: FamvidCategory.profanity, wordId: 'damn', uiLabel: 'D*mn', severity: 'mild', displayTokens: ['d*mn', 'd*mned', 'd*mmit']),
  FamvidWordEntry(category: FamvidCategory.profanity, wordId: 'hell', uiLabel: 'H*ll', severity: 'mild', displayTokens: ['h*ll']),
  FamvidWordEntry(category: FamvidCategory.profanity, wordId: 'crap', uiLabel: 'Cr*p', severity: 'mild', displayTokens: ['cr*p', 'cr*ppy']),
  FamvidWordEntry(category: FamvidCategory.profanity, wordId: 'piss', uiLabel: 'P*ss', severity: 'mild', displayTokens: ['p*ss', 'p*ssed', 'p*ssing']),
  FamvidWordEntry(category: FamvidCategory.profanity, wordId: 'bloody', uiLabel: 'Bloody', severity: 'mild', displayTokens: ['bloody']),
  FamvidWordEntry(category: FamvidCategory.profanity, wordId: 'arse', uiLabel: 'A*se', severity: 'mild', displayTokens: ['a*se']),
  FamvidWordEntry(category: FamvidCategory.profanity, wordId: 'bollocks', uiLabel: 'B*llocks', severity: 'mild', displayTokens: ['b*llocks']),
  FamvidWordEntry(category: FamvidCategory.profanity, wordId: 'goddamn', uiLabel: 'G*dd*mn / g*dd*mmit', severity: 'mild', displayTokens: ['g*dd*mn', 'g*dd*mned', 'g*dd*mmit', 'g*dd*mnit']),
  FamvidWordEntry(category: FamvidCategory.profanity, wordId: 'shit', uiLabel: 'Sh*t', severity: 'moderate', displayTokens: ['sh*t', 'sh*ts', 'sh*tty', 'sh*tting']),
  FamvidWordEntry(category: FamvidCategory.profanity, wordId: 'bullshit', uiLabel: 'Bullsh*t', severity: 'moderate', displayTokens: ['bullsh*t', 'bullsh*tting']),
  FamvidWordEntry(category: FamvidCategory.profanity, wordId: 'bitch', uiLabel: 'B*tch', severity: 'moderate', displayTokens: ['b*tch', 'b*tches', 'b*tching']),
  FamvidWordEntry(category: FamvidCategory.profanity, wordId: 'bastard', uiLabel: 'B*stard', severity: 'moderate', displayTokens: ['b*stard', 'b*stards']),
  FamvidWordEntry(category: FamvidCategory.profanity, wordId: 'ass', uiLabel: 'A*s / a**hole', severity: 'moderate', displayTokens: ['a*s', 'a*ses', 'a**hole', 'a**holes']),
  FamvidWordEntry(category: FamvidCategory.profanity, wordId: 'prick', uiLabel: 'Pr*ck', severity: 'moderate', displayTokens: ['pr*ck', 'pr*cks']),
  FamvidWordEntry(category: FamvidCategory.profanity, wordId: 'wanker', uiLabel: 'W*nker', severity: 'moderate', displayTokens: ['w*nker', 'w*nkers']),
  FamvidWordEntry(category: FamvidCategory.profanity, wordId: 'dickhead', uiLabel: 'D*ckhead', severity: 'moderate', displayTokens: ['d*ckhead', 'd*ckheads']),
  FamvidWordEntry(category: FamvidCategory.profanity, wordId: 'fuck', uiLabel: 'F*ck', severity: 'strong', displayTokens: ['f*ck', 'f*cks', 'f*cked', 'f*cking', 'f*cker', 'm*therf*cker']),
  FamvidWordEntry(category: FamvidCategory.profanity, wordId: 'cunt', uiLabel: 'C*nt', severity: 'strong', displayTokens: ['c*nt', 'c*nts']),

  // Sexual Language (11)
  FamvidWordEntry(category: FamvidCategory.sexual, wordId: 'boobs', uiLabel: 'B**bs', severity: 'mild', displayTokens: ['b**b', 'b**bs', 'b**bies']),
  FamvidWordEntry(category: FamvidCategory.sexual, wordId: 'tits', uiLabel: 'T*ts', severity: 'mild', displayTokens: ['t*t', 't*ts', 't*tties']),
  FamvidWordEntry(category: FamvidCategory.sexual, wordId: 'balls', uiLabel: 'B*lls', severity: 'mild', displayTokens: ['b*ll', 'b*lls']),
  FamvidWordEntry(category: FamvidCategory.sexual, wordId: 'horny', uiLabel: 'H*rny', severity: 'mild', displayTokens: ['h*rny']),
  FamvidWordEntry(category: FamvidCategory.sexual, wordId: 'ass', uiLabel: 'A*s', severity: 'mild', displayTokens: ['a*s', 'a*ses']),
  FamvidWordEntry(category: FamvidCategory.sexual, wordId: 'cock', uiLabel: 'C*ck', severity: 'strong', displayTokens: ['c*ck', 'c*cks']),
  FamvidWordEntry(category: FamvidCategory.sexual, wordId: 'dick', uiLabel: 'D*ck', severity: 'strong', displayTokens: ['d*ck', 'd*cks']),
  FamvidWordEntry(category: FamvidCategory.sexual, wordId: 'pussy', uiLabel: 'P*ssy', severity: 'strong', displayTokens: ['p*ssy', 'p*ssies']),
  FamvidWordEntry(category: FamvidCategory.sexual, wordId: 'whore', uiLabel: 'Wh*re', severity: 'strong', displayTokens: ['wh*re', 'wh*res']),
  FamvidWordEntry(category: FamvidCategory.sexual, wordId: 'slut', uiLabel: 'Sl*t', severity: 'strong', displayTokens: ['sl*t', 'sl*ts']),
  FamvidWordEntry(category: FamvidCategory.sexual, wordId: 'fuck', uiLabel: 'F*ck (explicit sexual)', severity: 'strong', displayTokens: ['f*ck', 'f*cks', 'f*cked', 'f*cking']),

  // Slurs (8)
  FamvidWordEntry(category: FamvidCategory.slur, wordId: 'deaf', uiLabel: 'Deaf (as a taunt)', severity: 'mild', displayTokens: ['deaf']),
  FamvidWordEntry(category: FamvidCategory.slur, wordId: 'cripple', uiLabel: 'Cripple / crippled (as an insult)', severity: 'mild', displayTokens: ['cripple', 'cripples', 'crippled']),
  FamvidWordEntry(category: FamvidCategory.slur, wordId: 'nigger', uiLabel: 'N***er / n***a', severity: 'strong', displayTokens: ['n***er', 'n***ers', 'n***a', 'n***as']),
  FamvidWordEntry(category: FamvidCategory.slur, wordId: 'faggot', uiLabel: 'F*ggot / f*g', severity: 'strong', displayTokens: ['f*ggot', 'f*ggots', 'f*g', 'f*gs']),
  FamvidWordEntry(category: FamvidCategory.slur, wordId: 'retard', uiLabel: 'R*tard', severity: 'strong', displayTokens: ['r*tard', 'r*tards', 'r*tarded']),
  FamvidWordEntry(category: FamvidCategory.slur, wordId: 'tranny', uiLabel: 'Tr*nny', severity: 'strong', displayTokens: ['tr*nny', 'tr*nnies']),
  FamvidWordEntry(category: FamvidCategory.slur, wordId: 'kike', uiLabel: 'K*ke', severity: 'strong', displayTokens: ['k*ke', 'k*kes']),
  FamvidWordEntry(category: FamvidCategory.slur, wordId: 'chink', uiLabel: 'Ch*nk', severity: 'strong', displayTokens: ['ch*nk', 'ch*nks']),
];

List<FamvidWordEntry> famvidWordsForCategory(FamvidCategory category) =>
    famvidWordCatalog.where((w) => w.category == category).toList(growable: false);

int _severityRank(String severity) => switch (severity) {
  'mild' => 1,
  'moderate' => 2,
  'strong' => 3,
  _ => 3,
};

int _thresholdMinRank(String threshold) => switch (threshold) {
  'off' => 99,
  'strong' => 3,
  'moderate' => 2,
  'mild' => 1,
  _ => 99,
};

class FamvidFilterRules {
  final Map<FamvidCategory, String> categories;
  final bool includeUnlisted;
  final Map<String, String> wordOverrides; // "${category}:${wordId}" -> "mute" | "allow"

  const FamvidFilterRules({
    required this.categories,
    this.includeUnlisted = true,
    this.wordOverrides = const {},
  });

  static const FamvidFilterRules familyDefault = FamvidFilterRules(
    categories: {
      FamvidCategory.blasphemy: 'off',
      FamvidCategory.profanity: 'moderate',
      FamvidCategory.sexual: 'strong',
      FamvidCategory.slur: 'mild',
    },
    includeUnlisted: true,
    wordOverrides: {},
  );

  static const FamvidFilterRules strictKids = FamvidFilterRules(
    categories: {
      FamvidCategory.blasphemy: 'mild',
      FamvidCategory.profanity: 'mild',
      FamvidCategory.sexual: 'mild',
      FamvidCategory.slur: 'mild',
    },
    includeUnlisted: true,
    wordOverrides: {},
  );

  static const FamvidFilterRules strongOnly = FamvidFilterRules(
    categories: {
      FamvidCategory.blasphemy: 'off',
      FamvidCategory.profanity: 'strong',
      FamvidCategory.sexual: 'strong',
      FamvidCategory.slur: 'strong',
    },
    includeUnlisted: true,
    wordOverrides: {},
  );

  static FamvidFilterRules fromPresetId(String? presetId) => switch (presetId) {
    'strict_kids' || 'strict_with_medical' => strictKids,
    'strong_only' => strongOnly,
    _ => familyDefault,
  };

  String thresholdFor(FamvidCategory category) => categories[category] ?? 'off';

  bool isMutedByCategory(FamvidWordEntry word) {
    final threshold = thresholdFor(word.category);
    return _severityRank(word.severity) >= _thresholdMinRank(threshold);
  }

  bool isWordMuted(FamvidWordEntry word) {
    final ov = wordOverrides[word.overrideKey];
    if (ov == 'mute') return true;
    if (ov == 'allow') return false;
    return isMutedByCategory(word);
  }

  String? overrideFor(FamvidWordEntry word) => wordOverrides[word.overrideKey];

  int overrideCountForCategory(FamvidCategory category) {
    final prefix = '${category.id}:';
    return wordOverrides.keys.where((k) => k.startsWith(prefix)).length;
  }

  int mutedCountForCategory(FamvidCategory category) =>
      famvidWordsForCategory(category).where(isWordMuted).length;

  FamvidFilterRules withCategoryThreshold(FamvidCategory category, String threshold) {
    final nextCategories = Map<FamvidCategory, String>.of(categories)..[category] = threshold;
    return FamvidFilterRules(
      categories: nextCategories,
      includeUnlisted: includeUnlisted,
      wordOverrides: wordOverrides,
    );
  }

  FamvidFilterRules withIncludeUnlisted(bool value) => FamvidFilterRules(
    categories: categories,
    includeUnlisted: value,
    wordOverrides: wordOverrides,
  );

  FamvidFilterRules withWordMuted(FamvidWordEntry word, bool mute) {
    final nextOverrides = Map<String, String>.of(wordOverrides);
    final categoryDefault = isMutedByCategory(word);
    if (mute == categoryDefault) {
      nextOverrides.remove(word.overrideKey);
    } else {
      nextOverrides[word.overrideKey] = mute ? 'mute' : 'allow';
    }
    return FamvidFilterRules(
      categories: categories,
      includeUnlisted: includeUnlisted,
      wordOverrides: nextOverrides,
    );
  }

  FamvidFilterRules withoutOverridesForCategory(FamvidCategory category) {
    final prefix = '${category.id}:';
    final nextOverrides = Map<String, String>.of(wordOverrides)
      ..removeWhere((k, _) => k.startsWith(prefix));
    return FamvidFilterRules(
      categories: categories,
      includeUnlisted: includeUnlisted,
      wordOverrides: nextOverrides,
    );
  }

  FamvidFilterRules withoutAllOverrides() => FamvidFilterRules(
    categories: categories,
    includeUnlisted: includeUnlisted,
    wordOverrides: const {},
  );

  String matchingPresetId() {
    if (_matches(familyDefault)) return 'family_default';
    if (_matches(strictKids)) return 'strict_kids';
    if (_matches(strongOnly)) return 'strong_only';
    return 'custom';
  }

  bool _matches(FamvidFilterRules other) {
    if (includeUnlisted != other.includeUnlisted) return false;
    if (wordOverrides.isNotEmpty || other.wordOverrides.isNotEmpty) return false;
    for (final cat in FamvidCategory.values) {
      if (thresholdFor(cat) != other.thresholdFor(cat)) return false;
    }
    return true;
  }

  String summaryLine() {
    final parts = <String>[];
    for (final cat in FamvidCategory.values) {
      final t = thresholdFor(cat);
      if (t != 'off') {
        parts.add('${cat.label}: ${cat.shortThresholdLabel(t)}');
      }
    }
    final base = parts.isEmpty ? 'All categories off' : parts.join(' · ');
    if (wordOverrides.isEmpty) return base;
    final count = wordOverrides.length;
    return '$base · $count custom ${count == 1 ? 'word' : 'words'}';
  }

  Map<String, Object?> toSidecarJson() => {
    'categories': {
      for (final cat in FamvidCategory.values) cat.id: thresholdFor(cat),
    },
    'includeUnlisted': includeUnlisted,
    'wordOverrides': wordOverrides,
  };

  String encodeJson() => jsonEncode(toSidecarJson());

  static FamvidFilterRules decodeJson(String raw, {String? fallbackPresetId}) {
    if (raw.trim().isEmpty) {
      return fromPresetId(fallbackPresetId);
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        return fromPresetId(fallbackPresetId);
      }
      final rawCats = decoded['categories'];
      final cats = <FamvidCategory, String>{};
      for (final cat in FamvidCategory.values) {
        final v = rawCats is Map ? rawCats[cat.id] : null;
        if (v is String && cat.thresholdOptions.contains(v)) {
          cats[cat] = v;
        } else {
          cats[cat] = familyDefault.thresholdFor(cat);
        }
      }
      final includeUnlisted = decoded['includeUnlisted'] is bool
          ? decoded['includeUnlisted'] as bool
          : true;
      final overrides = <String, String>{};
      final rawOv = decoded['wordOverrides'];
      if (rawOv is Map) {
        for (final entry in rawOv.entries) {
          if (entry.key is String && (entry.value == 'mute' || entry.value == 'allow')) {
            overrides[entry.key as String] = entry.value as String;
          }
        }
      }
      return FamvidFilterRules(
        categories: cats,
        includeUnlisted: includeUnlisted,
        wordOverrides: overrides,
      );
    } catch (_) {
      return fromPresetId(fallbackPresetId);
    }
  }
}
