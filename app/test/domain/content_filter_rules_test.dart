import 'dart:convert';

import 'package:app/datastore/preferences_data_source.dart';
import 'package:app/domain/content_filter_rules.dart';
import 'package:app/domain/content_filter_rules_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/preferences_fakes.dart';

void main() {
  group('ContentFilterRules matching', () {
    test('default rules do not filter anything', () {
      final rules = ContentFilterRules.empty;

      expect(rules.isEmpty, isTrue);
      expect(rules.isActive, isFalse);
      expect(rules.matchesTitle('Spoiler alert'), isFalse);
      expect(rules.filter(['spoiler', 'kept'], (value) => value), [
        'spoiler',
        'kept',
      ]);
    });

    test(
      'normalizes keywords by trimming, folding case and de-duplicating',
      () {
        final rules = ContentFilterRules.fromKeywords([
          '  SpOiLeR ',
          '',
          '   ',
          'spider',
          'SPOILER',
        ]);

        expect(rules.keywords, ['spoiler', 'spider']);
        expect(rules.version, kContentFilterRulesVersion);
      },
    );

    test('matches any keyword case-insensitively after trimming the title', () {
      final rules = ContentFilterRules.fromKeywords(['spoiler', '结局']);

      expect(rules.matchesTitle('  BIG SPOILER inside  '), isTrue);
      expect(rules.matchesTitle('大结局提前看'), isTrue);
      expect(rules.matchesTitle('A safe title'), isFalse);
    });

    test('treats keywords as literal text, not regular expressions', () {
      final rules = ContentFilterRules.fromKeywords([r'a.b', '[draft]']);

      expect(rules.matchesTitle('file a.b found'), isTrue);
      expect(rules.matchesTitle('axb should stay'), isFalse);
      expect(rules.matchesTitle('[draft] notes'), isTrue);
      expect(rules.matchesTitle('d notes'), isFalse);
    });

    test('keeps items with missing or blank titles', () {
      final rules = ContentFilterRules.fromKeywords(['spoiler']);

      expect(rules.matchesTitle(null), isFalse);
      expect(rules.matchesTitle(''), isFalse);
      expect(rules.matchesTitle('   '), isFalse);
    });

    test('filters items in source order without mutating the input', () {
      final rules = ContentFilterRules.fromKeywords(['spoiler']);
      final input = ['safe 1', 'SPOILER one', 'safe 2', 'spoiler two'];

      final visible = rules.filter(input, (value) => value);

      expect(visible, ['safe 1', 'safe 2']);
      expect(input, hasLength(4));
    });

    test('does not match a different field such as the creator name', () {
      final rules = ContentFilterRules.fromKeywords(['spoiler']);
      final items = [
        (id: '1', title: 'Safe title', creator: 'Spoiler Maker'),
        (id: '2', title: 'Spoiler title', creator: 'Safe Maker'),
      ];

      final visible = rules.filter(items, (item) => item.title);

      expect(visible.map((item) => item.id), ['1']);
    });
  });

  group('ContentFilterRules serialization', () {
    test('round-trips version and normalized keywords', () {
      final rules = ContentFilterRules.fromKeywords([' Spoiler ', '结局']);

      final decoded = ContentFilterRules.decode(rules.encode());

      expect(decoded, rules);
      expect(decoded.keywords, ['spoiler', '结局']);
      expect(decoded.version, kContentFilterRulesVersion);
    });

    test('writes schema version and keywords as JSON', () {
      final json = jsonDecode(
        ContentFilterRules.fromKeywords([' Spoiler ']).encode(),
      ) as Map<String, Object?>;

      expect(json['version'], kContentFilterRulesVersion);
      expect(json['keywords'], ['spoiler']);
    });

    test('falls back to empty on malformed payloads', () {
      for (final raw in <String?>[
        null,
        '',
        '   ',
        'not json',
        '[]',
        '"text"',
        '{"keywords":["spoiler"]}',
        '{"version":999,"keywords":["spoiler"]}',
        '{"version":1,"keywords":"spoiler"}',
      ]) {
        expect(
          ContentFilterRules.decode(raw),
          ContentFilterRules.empty,
          reason: 'payload: $raw',
        );
      }
    });

    test('ignores non-string keyword entries while decoding', () {
      final decoded = ContentFilterRules.decode(
        jsonEncode({
          'version': kContentFilterRulesVersion,
          'keywords': [' Spoiler ', 42, null, '结局'],
        }),
      );

      expect(decoded.keywords, ['spoiler', '结局']);
    });
  });

  group('empty visible page pagination policy', () {
    test('auto-continues empty visible pages up to the limit', () {
      for (var count = 0; count < kMaxConsecutiveEmptyPages; count++) {
        expect(
          shouldAutoContinueEmptyVisiblePage(
            hasVisibleItems: false,
            hasNextPage: true,
            consecutiveEmptyVisiblePages: count,
          ),
          isTrue,
          reason: 'count: $count',
        );
      }
      expect(
        shouldAutoContinueEmptyVisiblePage(
          hasVisibleItems: false,
          hasNextPage: true,
          consecutiveEmptyVisiblePages: kMaxConsecutiveEmptyPages,
        ),
        isFalse,
      );
    });

    test('never auto-continues when visible items exist or source ended', () {
      expect(
        shouldAutoContinueEmptyVisiblePage(
          hasVisibleItems: true,
          hasNextPage: true,
          consecutiveEmptyVisiblePages: 1,
        ),
        isFalse,
      );
      expect(
        shouldAutoContinueEmptyVisiblePage(
          hasVisibleItems: false,
          hasNextPage: false,
          consecutiveEmptyVisiblePages: 1,
        ),
        isFalse,
      );
    });

    test('offers continue only when empty with more source pages', () {
      expect(
        shouldOfferContinueWhenEmpty(hasVisibleItems: false, hasNextPage: true),
        isTrue,
      );
      expect(
        shouldOfferContinueWhenEmpty(
          hasVisibleItems: false,
          hasNextPage: false,
        ),
        isFalse,
      );
      expect(
        shouldOfferContinueWhenEmpty(hasVisibleItems: true, hasNextPage: true),
        isFalse,
      );
    });
  });

  group('ContentFilterRulesRepository', () {
    late PreferencesDataSource preferences;
    late ContentFilterRulesRepository repository;

    setUp(() {
      preferences = useInMemoryPreferences();
      repository = ContentFilterRulesRepository(preferences);
    });

    test('loads empty rules when nothing was saved', () async {
      expect(await repository.load(), ContentFilterRules.empty);
    });

    test('saves and loads normalized rules through preferences', () async {
      final rules = ContentFilterRules.fromKeywords([' Spoiler ', '结局']);

      final result = await repository.save(rules);

      expect(result.isSuccess(), isTrue);
      expect(await repository.load(), rules);
    });

    test('loads previously stored rules', () async {
      await preferences.set(
        PreferencesKey.contentFilterRules,
        '{"version":1,"keywords":["spoiler"]}',
      );

      expect((await repository.load()).keywords, ['spoiler']);
    });

    test('falls back to empty when stored rules are corrupted', () async {
      await preferences.set(
        PreferencesKey.contentFilterRules,
        '{not valid json',
      );

      expect(await repository.load(), ContentFilterRules.empty);
    });

    test('emits saved changes through watch', () async {
      final rules = ContentFilterRules.fromKeywords(['spoiler']);
      final emissions = <ContentFilterRules>[];
      final subscription = repository.watch().listen(emissions.add);
      addTearDown(subscription.cancel);

      await repository.save(rules);
      await pumpEventQueue();

      expect(emissions, contains(rules));
    });

    test('propagates write failures to the caller', () async {
      final failing = FakePreferencesDataSource()..failWrites = true;
      final failingRepository = ContentFilterRulesRepository(failing);

      final result = await failingRepository.save(
        ContentFilterRules.fromKeywords(['spoiler']),
      );

      expect(result.isSuccess(), isFalse);
      expect(await failingRepository.load(), ContentFilterRules.empty);
    });
  });
}
