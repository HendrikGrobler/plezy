import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../models/famvid_filter_rules.dart';
import '../../services/settings_service.dart';
import '../../widgets/focusable_list_tile.dart';
import '../../widgets/settings_builder.dart';
import '../../widgets/settings_page.dart';
import '../../widgets/settings_section.dart';

/// D-pad-friendly TV & mobile settings screen for customizing VeilMode/FamVidTV
/// filter severities per category (with masked word examples) and per-word overrides.
class FamvidFilterSettingsScreen extends StatelessWidget {
  const FamvidFilterSettingsScreen({super.key});

  static FamvidFilterRules readCurrentRules(SettingsService svc) {
    final raw = svc.read(SettingsService.famvidFilterRulesJson);
    final legacyPreset = svc.read(SettingsService.famvidFilterProfile);
    return FamvidFilterRules.decodeJson(raw, fallbackPresetId: legacyPreset);
  }

  static Future<void> writeRules(SettingsService svc, FamvidFilterRules rules) async {
    await svc.write(SettingsService.famvidFilterRulesJson, rules.encodeJson());
    final preset = rules.matchingPresetId();
    if (preset != 'custom') {
      await svc.write(SettingsService.famvidFilterProfile, preset);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SettingsBuilder(
      prefs: const [
        SettingsService.famvidFilterRulesJson,
        SettingsService.famvidFilterProfile,
      ],
      builder: (context) {
        final svc = SettingsService.instance;
        final rules = readCurrentRules(svc);
        final activePreset = rules.matchingPresetId();

        return SettingsPage(
          title: const Text('Categories & Words'),
          children: [
            SettingsGroup(
              title: 'Quick Preset',
              children: [
                FocusableListTile(
                  leading: const Icon(Symbols.tune_rounded),
                  title: const Text('Preset'),
                  subtitle: Text(_presetSummary(activePreset)),
                  trailing: const Icon(Symbols.chevron_right_rounded),
                  onTap: () => _showPresetDialog(context, svc, activePreset),
                ),
              ],
            ),
            SettingsGroup(
              title: 'Categories & Severities',
              children: [
                for (final category in FamvidCategory.values)
                  _categorySeverityTile(context, svc, rules, category),
              ],
            ),
            SettingsGroup(
              title: 'Per-Word Overrides',
              children: [
                for (final category in FamvidCategory.values)
                  _categoryWordsDrilldownTile(context, rules, category),
                FocusableSwitchListTile(
                  secondary: const Icon(Symbols.auto_awesome_rounded),
                  title: const Text('Unlisted Context-Tagged Words'),
                  subtitle: const Text(
                    'Follow category thresholds for offensive words outside the 42 named word groups',
                  ),
                  value: rules.includeUnlisted,
                  onChanged: (v) => writeRules(svc, rules.withIncludeUnlisted(v)),
                ),
                if (rules.wordOverrides.isNotEmpty)
                  FocusableListTile(
                    leading: const Icon(Symbols.restart_alt_rounded),
                    title: const Text('Reset All Per-Word Overrides'),
                    subtitle: Text(
                      'Clears ${rules.wordOverrides.length} custom word '
                      '${rules.wordOverrides.length == 1 ? 'override' : 'overrides'}',
                    ),
                    onTap: () => writeRules(svc, rules.withoutAllOverrides()),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }

  static String _presetSummary(String presetId) => switch (presetId) {
    'family_default' => 'Family Default — Profanity: Moderate+, Sexual: Strong, Slurs: Mild+, Blasphemy: Off',
    'strict_kids' => 'Strict / Kids — All 4 categories at Mild+',
    'strong_only' => 'Strong Only — Profanity, Sexual & Slurs at Strong only',
    _ => 'Custom — customized categories or per-word overrides',
  };

  Widget _categorySeverityTile(
    BuildContext context,
    SettingsService svc,
    FamvidFilterRules rules,
    FamvidCategory category,
  ) {
    final threshold = rules.thresholdFor(category);
    return FocusableListTile(
      leading: Icon(_categoryIcon(category)),
      title: Text(category.label),
      subtitle: Text(
        '${category.thresholdTitle(threshold)} — ${category.thresholdExamples(threshold)}',
      ),
      trailing: const Icon(Symbols.chevron_right_rounded),
      onTap: () => _showCategorySeverityDialog(context, svc, rules, category),
    );
  }

  Widget _categoryWordsDrilldownTile(
    BuildContext context,
    FamvidFilterRules rules,
    FamvidCategory category,
  ) {
    final total = famvidWordsForCategory(category).length;
    final muted = rules.mutedCountForCategory(category);
    final customCount = rules.overrideCountForCategory(category);
    final customLabel = customCount > 0 ? ' · $customCount custom' : '';
    return FocusableListTile(
      leading: Icon(_categoryIcon(category)),
      title: Text('${category.label} Words ($total)'),
      subtitle: Text('$muted of $total muted$customLabel'),
      trailing: const Icon(Symbols.chevron_right_rounded),
      onTap: () {
        Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => FamvidCategoryWordsScreen(category: category),
          ),
        );
      },
    );
  }

  static IconData _categoryIcon(FamvidCategory category) => switch (category) {
    FamvidCategory.blasphemy => Symbols.church_rounded,
    FamvidCategory.profanity => Symbols.chat_error_rounded,
    FamvidCategory.sexual => Symbols.visibility_off_rounded,
    FamvidCategory.slur => Symbols.shield_rounded,
  };

  Future<void> _showPresetDialog(
    BuildContext context,
    SettingsService svc,
    String currentPreset,
  ) async {
    const presets = [
      (
        id: 'family_default',
        title: 'Family Default',
        subtitle: 'Profanity: Moderate+ · Sexual: Strong · Slurs: Mild+ · Blasphemy: Off',
      ),
      (
        id: 'strict_kids',
        title: 'Strict / Kids',
        subtitle: 'All 4 categories (Blasphemy, Profanity, Sexual, Slurs) at Mild+',
      ),
      (
        id: 'strong_only',
        title: 'Strong Only',
        subtitle: 'Profanity, Sexual & Slurs at Strong only · Blasphemy: Off',
      ),
    ];

    final chosen = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Select Filter Preset'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final p in presets)
                FocusableListTile(
                  autofocus: p.id == currentPreset,
                  leading: Icon(
                    p.id == currentPreset ? Symbols.radio_button_checked_rounded : Symbols.radio_button_unchecked_rounded,
                  ),
                  title: Text(p.title),
                  subtitle: Text(p.subtitle),
                  onTap: () => Navigator.of(dialogContext).pop(p.id),
                ),
            ],
          ),
        ),
      ),
    );

    if (chosen != null) {
      await writeRules(svc, FamvidFilterRules.fromPresetId(chosen));
    }
  }

  Future<void> _showCategorySeverityDialog(
    BuildContext context,
    SettingsService svc,
    FamvidFilterRules rules,
    FamvidCategory category,
  ) async {
    final current = rules.thresholdFor(category);
    final chosen = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(category.label),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  category.description,
                  style: Theme.of(dialogContext).textTheme.bodySmall,
                ),
              ),
              for (final option in category.thresholdOptions)
                FocusableListTile(
                  autofocus: option == current,
                  leading: Icon(
                    option == current ? Symbols.radio_button_checked_rounded : Symbols.radio_button_unchecked_rounded,
                  ),
                  title: Text(category.thresholdTitle(option)),
                  subtitle: Text(category.thresholdExamples(option)),
                  onTap: () => Navigator.of(dialogContext).pop(option),
                ),
            ],
          ),
        ),
      ),
    );

    if (chosen != null && chosen != current) {
      await writeRules(svc, rules.withCategoryThreshold(category, chosen));
    }
  }
}

/// D-pad-friendly per-word toggle screen for a single VeilMode category (5–18 words),
/// grouped by severity with masked labels and variant examples.
class FamvidCategoryWordsScreen extends StatelessWidget {
  final FamvidCategory category;

  const FamvidCategoryWordsScreen({super.key, required this.category});

  @override
  Widget build(BuildContext context) {
    return SettingsBuilder(
      prefs: const [
        SettingsService.famvidFilterRulesJson,
        SettingsService.famvidFilterProfile,
      ],
      builder: (context) {
        final svc = SettingsService.instance;
        final rules = FamvidFilterSettingsScreen.readCurrentRules(svc);
        final allWords = famvidWordsForCategory(category);
        final customCount = rules.overrideCountForCategory(category);
        final threshold = rules.thresholdFor(category);

        return SettingsPage(
          title: Text('${category.label} Words'),
          children: [
            SettingsGroup(
              children: [
                FocusableListTile(
                  leading: const Icon(Symbols.info_rounded),
                  title: Text('Category level: ${category.thresholdTitle(threshold)}'),
                  subtitle: const Text(
                    'Toggle any word below to override the category setting for that word.',
                  ),
                ),
                if (customCount > 0)
                  FocusableListTile(
                    leading: const Icon(Symbols.restart_alt_rounded),
                    title: const Text('Reset Category Word Overrides'),
                    subtitle: Text(
                      'Restore $customCount custom ${customCount == 1 ? 'word' : 'words'} to category default',
                    ),
                    onTap: () => FamvidFilterSettingsScreen.writeRules(
                      svc,
                      rules.withoutOverridesForCategory(category),
                    ),
                  ),
              ],
            ),
            for (final sev in category.wordSeverities)
              SettingsGroup(
                title: _severityGroupTitle(sev),
                children: [
                  for (final word in allWords.where((w) => w.severity == sev))
                    _wordToggleTile(svc, rules, word),
                ],
              ),
          ],
        );
      },
    );
  }

  static String _severityGroupTitle(String severity) => switch (severity) {
    'mild' => 'Mild',
    'moderate' => 'Moderate',
    'strong' => 'Strong',
    _ => severity,
  };

  Widget _wordToggleTile(
    SettingsService svc,
    FamvidFilterRules rules,
    FamvidWordEntry word,
  ) {
    final muted = rules.isWordMuted(word);
    final override = rules.overrideFor(word);
    final statusTag = switch (override) {
      'mute' => 'Custom: Always mute',
      'allow' => 'Custom: Always allow',
      _ => 'Follows category',
    };
    final variants = word.displayTokens.join(', ');

    return FocusableSwitchListTile(
      key: ValueKey('famvid-word-${word.overrideKey}'),
      title: Text(word.uiLabel),
      subtitle: Text('$variants · $statusTag'),
      value: muted,
      onChanged: (v) => FamvidFilterSettingsScreen.writeRules(
        svc,
        rules.withWordMuted(word, v),
      ),
    );
  }
}
