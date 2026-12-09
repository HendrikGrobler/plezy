import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:plezy/media/media_source_info.dart';
import 'package:plezy/models/famvid_filter_rules.dart';
import 'package:plezy/mpv/mpv.dart';
import 'package:plezy/services/famvid_filter_service.dart';
import 'package:plezy/services/playback_initialization_types.dart';

class _FakePlayer implements Player {
  final List<List<AudioMuteWindow>> receivedWindows = [];
  final List<({bool enabled, bool centerChannelOnly, String subtitleMaskMode})> receivedConfigs = [];

  @override
  String get playerType => 'exoplayer';

  @override
  Duration get currentPosition => const Duration(seconds: 42);

  @override
  Future<void> setAudioFilterConfig({
    required bool enabled,
    bool centerChannelOnly = false,
    String subtitleMaskMode = 'fixed',
  }) async {
    receivedConfigs.add((
      enabled: enabled,
      centerChannelOnly: centerChannelOnly,
      subtitleMaskMode: subtitleMaskMode,
    ));
  }

  @override
  Future<void> setMuteWindows(List<AudioMuteWindow> windows) async {
    receivedWindows.add(windows);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('FamvidFilterController pushes cached mute windows immediately', () async {
    final fakePlayer = _FakePlayer();
    String? infoMsg;
    String? errMsg;

    final mockClient = MockClient((request) async {
      expect(request.url.toString(), 'https://filter.example.com/v1/filter/session');
      expect(request.headers['X-Plex-Token'], 'plex-secret');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['ratingKey'], '12345');
      expect(body['profileId'], 'family_default');
      expect(body['padBeforeMs'], 250);
      expect(body['padAfterMs'], 250);
      expect((body['filterRules'] as Map)['categories']['profanity'], 'moderate');
      return http.Response(
        jsonEncode({
          'sessionId': 'sess-1',
          'cached': true,
          'status': 'complete',
          'muteWindows': [
            {
              'startMs': 10200,
              'endMs': 10600,
              'cueStartMs': 9500,
              'cueEndMs': 11800,
              'words': ['fuck'],
              'source': 'word',
              'cueIndex': 3,
            },
            {
              'startMs': 41000,
              'endMs': 41500,
              'cueStartMs': 40000,
              'cueEndMs': 42500,
              'words': ['asshole'],
              'source': 'word',
              'cueIndex': 12,
            },
          ],
        }),
        200,
      );
    });

    final ctrl = FamvidFilterController(
      sidecarUrl: 'https://filter.example.com/',
      plexToken: 'plex-secret',
      ratingKey: '12345',
      profileId: 'family_default',
      filterRules: FamvidFilterRules.familyDefault.toSidecarJson(),
      padBeforeMs: 250,
      padAfterMs: 250,
      player: fakePlayer,
      httpClient: mockClient,
      onInfo: (m) => infoMsg = m,
      onError: (m) => errMsg = m,
    );

    await ctrl.start(startPosition: const Duration(seconds: 15));

    expect(errMsg, isNull);
    expect(infoMsg, contains('2 mute ranges'));
    expect(fakePlayer.receivedWindows, hasLength(1));
    expect(
      fakePlayer.receivedWindows.first
          .map((w) => {
                'startMs': w.startMs,
                'endMs': w.endMs,
                'cueStartMs': w.cueStartMs,
                'cueEndMs': w.cueEndMs,
                'words': w.words,
              })
          .toList(),
      [
        {'startMs': 10200, 'endMs': 10600, 'cueStartMs': 9500, 'cueEndMs': 11800, 'words': ['fuck']},
        {'startMs': 41000, 'endMs': 41500, 'cueStartMs': 40000, 'cueEndMs': 42500, 'words': ['asshole']},
      ],
    );

    ctrl.dispose();
    // Dispose clears mute windows on the player
    await Future<void>.delayed(Duration.zero);
    expect(fakePlayer.receivedWindows.last, isEmpty);
  });

  test('FamvidFilterController surfaces NO_EXTERNAL_SRT 422 error cleanly', () async {
    final fakePlayer = _FakePlayer();
    String? errMsg;

    final mockClient = MockClient((_) async {
      return http.Response(
        jsonEncode({'error': 'NO_EXTERNAL_SRT', 'message': 'No external .srt found'}),
        422,
      );
    });

    final ctrl = FamvidFilterController(
      sidecarUrl: 'http://192.168.1.50:8787',
      plexToken: 'tok',
      ratingKey: '999',
      profileId: 'strict_kids',
      player: fakePlayer,
      httpClient: mockClient,
      onError: (m) => errMsg = m,
    );

    await ctrl.start(startPosition: Duration.zero);
    expect(errMsg, 'No external .srt found');
    expect(fakePlayer.receivedWindows, isEmpty);
    ctrl.dispose();
  });

  test('FamvidFilterRules catalog has 42 words and supports category + per-word overrides', () {
    expect(famvidWordCatalog, hasLength(42));
    final damn = famvidWordCatalog.firstWhere(
      (w) => w.category == FamvidCategory.profanity && w.wordId == 'damn',
    );
    final shit = famvidWordCatalog.firstWhere(
      (w) => w.category == FamvidCategory.profanity && w.wordId == 'shit',
    );

    var rules = FamvidFilterRules.familyDefault;
    expect(rules.matchingPresetId(), 'family_default');
    expect(rules.isWordMuted(damn), isFalse);
    expect(rules.isWordMuted(shit), isTrue);

    // Override individual words
    rules = rules.withWordMuted(damn, true).withWordMuted(shit, false);
    expect(rules.matchingPresetId(), 'custom');
    expect(rules.isWordMuted(damn), isTrue);
    expect(rules.isWordMuted(shit), isFalse);
    expect(rules.overrideCountForCategory(FamvidCategory.profanity), 2);

    // Round-trip JSON encoding
    final decoded = FamvidFilterRules.decodeJson(rules.encodeJson());
    expect(decoded.isWordMuted(damn), isTrue);
    expect(decoded.isWordMuted(shit), isFalse);

    // Toggling back to category default removes override
    final restored = decoded.withWordMuted(damn, false).withWordMuted(shit, true);
    expect(restored.wordOverrides, isEmpty);
    expect(restored.matchingPresetId(), 'family_default');
  });

  test('findPreferredExternalSrtSidecar prefers non-forced English external SRT', () {
    final forcedAss = PlaybackSubtitleSidecar(
      sourceStreamId: 101,
      track: SubtitleTrack.uri(
        'https://plex.local/library/streams/101',
        title: 'Signs',
        language: 'eng',
        codec: 'ass',
        isForced: true,
      ),
    );
    final spanishSrt = PlaybackSubtitleSidecar(
      sourceStreamId: 102,
      track: SubtitleTrack.uri(
        'https://plex.local/library/streams/102.srt',
        title: 'Spanish',
        language: 'spa',
        codec: 'srt',
      ),
    );
    final forcedEnglishSrt = PlaybackSubtitleSidecar(
      sourceStreamId: 103,
      track: SubtitleTrack.uri(
        'https://plex.local/library/streams/103.srt',
        title: 'English Forced',
        language: 'eng',
        codec: 'srt',
        isForced: true,
      ),
    );
    final fullEnglishSrt = PlaybackSubtitleSidecar(
      sourceStreamId: 104,
      track: SubtitleTrack.uri(
        'https://plex.local/library/streams/104?X-Plex-Token=tok',
        title: 'English (External SRT)',
        language: 'en',
        codec: 'subrip',
      ),
    );

    final mediaTracks = [
      MediaSubtitleTrack(id: 101, codec: 'ass', languageCode: 'eng', selected: false, forced: true, external: true),
      MediaSubtitleTrack(id: 102, codec: 'srt', languageCode: 'spa', selected: false, forced: false, external: true),
      MediaSubtitleTrack(id: 103, codec: 'srt', languageCode: 'eng', selected: false, forced: true, external: true),
      MediaSubtitleTrack(id: 104, codec: 'srt', languageCode: 'eng', selected: false, forced: false, external: true),
    ];

    expect(
      findPreferredExternalSrtSidecar([forcedAss, spanishSrt, forcedEnglishSrt, fullEnglishSrt], mediaTracks),
      same(fullEnglishSrt),
    );
    expect(
      findPreferredExternalSrtSidecar([forcedAss, spanishSrt], mediaTracks),
      same(spanishSrt),
    );
    expect(
      findPreferredExternalSrtSidecar([forcedAss], mediaTracks),
      isNull,
    );
  });

  test('FamvidFilterController supports temporary per-video overrides and reset', () async {
    final fakePlayer = _FakePlayer();
    final requests = <Map<String, dynamic>>[];

    final mockClient = MockClient((request) async {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      requests.add(body);
      final pad = (body['padBeforeMs'] as num?)?.toInt() ?? 200;
      return http.Response(
        jsonEncode({
          'sessionId': 'sess-${requests.length}',
          'cached': true,
          'status': 'complete',
          'muteWindows': [
            {'startMs': 10_000 - pad, 'endMs': 10_200 + pad, 'source': 'word', 'cueIndex': 1},
          ],
        }),
        200,
      );
    });

    final ctrl = FamvidFilterController(
      sidecarUrl: 'https://filter.example.com',
      plexToken: 'tok',
      ratingKey: '42',
      profileId: 'family_default',
      padBeforeMs: 200,
      padAfterMs: 200,
      centerChannelOnly: false,
      subtitleMaskMode: 'fixed',
      player: fakePlayer,
      httpClient: mockClient,
    );

    await ctrl.start(startPosition: Duration.zero);
    expect(ctrl.hasOverrides, isFalse);
    expect(requests, hasLength(1));

    // Change padding -> re-queries sidecar at player.currentPosition
    await ctrl.applyVideoOverrides(padMs: 300);
    expect(ctrl.hasOverrides, isTrue);
    expect(requests, hasLength(2));
    expect(requests.last['padBeforeMs'], 300);
    expect(requests.last['playbackPosSec'], 42);

    // Change native channel & mask settings -> pushes config directly without extra HTTP call
    await ctrl.applyVideoOverrides(centerChannelOnly: true, subtitleMaskMode: 'full');
    expect(requests, hasLength(2));
    expect(fakePlayer.receivedConfigs.last, (
      enabled: true,
      centerChannelOnly: true,
      subtitleMaskMode: 'full',
    ));

    // Turn off for this video -> clears mute windows without HTTP call
    await ctrl.applyVideoOverrides(filterLevel: 'off');
    expect(requests, hasLength(2));
    expect(fakePlayer.receivedWindows.last, isEmpty);

    // Reset -> restores initial defaults and re-fetches
    await ctrl.resetOverrides();
    expect(ctrl.hasOverrides, isFalse);
    expect(ctrl.padMs, 200);
    expect(ctrl.filterLevel, 'global');
    expect(requests, hasLength(3));
    expect(requests.last['padBeforeMs'], 200);
    expect(fakePlayer.receivedConfigs.last, (
      enabled: true,
      centerChannelOnly: false,
      subtitleMaskMode: 'fixed',
    ));

    ctrl.dispose();
  });
}
