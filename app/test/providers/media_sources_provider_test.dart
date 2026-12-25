import 'dart:async';
import 'dart:io';

import 'package:app/domain/data_source_config.dart';
import 'package:app/feature/search/search_label_resolver.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/providers/media_sources_provider.dart';
import 'package:app/providers/search_label_provider.dart';
import 'package:app/routing/source_link_navigation.dart';
import 'package:bilibili/bilibili.dart';
import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:youtube/youtube.dart';

import '../helpers/source_clients.dart';

void main() {
  group('MediaSourceCatalog', () {
    test('contains source definitions without creating source instances', () {
      expect(
        createDefaultMediaSourceCatalog(testSourceClients).definitions
            .map((source) => source.id),
        ['bilibili', 'youtube'],
      );
      expect(
        createDefaultMediaSourceCatalog(testSourceClients).definitions,
        everyElement(isNotNull),
      );
    });

    test('resolves canonical and case-insensitive source IDs', () {
      expect(
        createDefaultMediaSourceCatalog(testSourceClients).find('bilibili')?.id,
        'bilibili',
      );
      expect(
        createDefaultMediaSourceCatalog(testSourceClients)
            .find(' YouTube ')
            ?.id,
        'youtube',
      );
    });

    test('keeps metadata and link routing when the source is disabled', () {
      final catalog = createDefaultMediaSourceCatalog(testSourceClients);
      final config = DataSourceConfig().withSourceEnabled('bilibili', false);

      expect(config.isSourceEnabled('bilibili'), isFalse);
      expect(catalog.find('bilibili')?.id, 'bilibili');
      expect(catalog.find('bilibili')?.linkResolver, isNotNull);
      expect(
        SourceLinkRouter(catalog)
            .resolve('https://www.bilibili.com/video/BV1xx411c7mD'),
        isA<InAppSourceLinkDecision>().having(
          (decision) => decision.sourceId,
          'sourceId',
          'bilibili',
        ),
      );
    });

    test('falls back to the first definition for stale persisted values', () {
      expect(
        createDefaultMediaSourceCatalog(testSourceClients)
            .resolvePersisted('removed')
            ?.id,
        'bilibili',
      );
      expect(
        createDefaultMediaSourceCatalog(testSourceClients)
            .resolvePersisted(null)
            ?.id,
        'bilibili',
      );
    });

    test('returns null when an empty catalog resolves a persisted value', () {
      final catalog = MediaSourceCatalog(const []);

      expect(catalog.resolvePersisted(null), isNull);
      expect(catalog.resolvePersisted('bilibili'), isNull);
    });

    test(
      'creates source instances only when a definition factory is called',
      () {
        final definition = createDefaultMediaSourceCatalog(testSourceClients)
            .definitions
            .first;
        final first = definition.create();
        final second = definition.create();

        expect(first, isA<MediaSource>());
        expect(identical(first, second), isFalse);
        unawaited(first.close());
        unawaited(second.close());
      },
    );
  });

  group('normalizeMediaSourceId', () {
    test('trims and lowercases external source IDs', () {
      expect(normalizeMediaSourceId(' YouTube '), 'youtube');
    });
  });

  group('MediaSourceSearchLabelResolver', () {
    Widget host(Locale locale, ValueChanged<BuildContext> onBuild) =>
        Provider<SearchLabelResolver>.value(
          value: searchLabelResolver,
          child: MaterialApp(
            localizationsDelegates: [
              ...AppLocalizations.localizationsDelegates,
              ...GlobalMaterialLocalizations.delegates,
              ...sourceLocalizationsDelegates,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            locale: locale,
            home: Builder(
              builder: (context) {
                onBuild(context);
                return const SizedBox.shrink();
              },
            ),
          ),
        );

    testWidgets('localizes every Bilibili sort and filter in English', (
      tester,
    ) async {
      late List<String> labels;
      await tester.pumpWidget(
        host(const Locale('en'), (context) {
          labels = [
            for (final option in PhotoOrVideoSearchSort.values)
              searchLabelResolver.sortLabel(
                context,
                sourceId: 'bilibili',
                option: option,
              ),
            for (final option in VideoDurationFilterOption.values)
              searchLabelResolver.filterOptionLabel(
                context,
                sourceId: 'bilibili',
                groupKey: VideoDurationFilter.groupKey,
                option: option,
              ),
            searchLabelResolver.filterGroupLabel(
              context,
              sourceId: 'bilibili',
              group: const VideoDurationFilter(),
            ),
          ];
        }),
      );

      expect(labels, [
        'Most Relevant',
        'Most Viewed',
        'Most Bullet Comments',
        'Latest Published',
        'Most Comments',
        'Most Saved',
        'All',
        'Under 10 minutes',
        '10-30 minutes',
        '30-60 minutes',
        'Over 60 minutes',
        'Duration',
      ]);
    });

    testWidgets('routes Bilibili labels through the Bilibili localizations', (
      tester,
    ) async {
      final l10n = lookupBilibiliLocalizations(const Locale('zh'));
      late List<String> labels;
      await tester.pumpWidget(
        host(const Locale('zh'), (context) {
          labels = [
            for (final option in PhotoOrVideoSearchSort.values)
              searchLabelResolver.sortLabel(
                context,
                sourceId: 'bilibili',
                option: option,
              ),
            for (final option in VideoDurationFilterOption.values)
              searchLabelResolver.filterOptionLabel(
                context,
                sourceId: 'bilibili',
                groupKey: VideoDurationFilter.groupKey,
                option: option,
              ),
          ];
        }),
      );

      expect(labels, [
        l10n.sortTotalRank,
        l10n.sortClick,
        l10n.sortDm,
        l10n.sortPubDate,
        l10n.sortScores,
        l10n.sortStow,
        l10n.videoDurationAll,
        l10n.videoDurationUnder10Min,
        l10n.videoDuration10To30Min,
        l10n.videoDuration30To60Min,
        l10n.videoDurationOver60Min,
      ]);
    });

    testWidgets('still localizes YouTube sorts and filters', (tester) async {
      late List<String> labels;
      await tester.pumpWidget(
        host(const Locale('en'), (context) {
          labels = [
            searchLabelResolver.sortLabel(
              context,
              sourceId: 'youtube',
              option: YoutubeSearchSort.viewCount,
            ),
            searchLabelResolver.filterOptionLabel(
              context,
              sourceId: 'youtube',
              groupKey: YoutubeFilterKey.duration,
              option: YoutubeDurationFilterOption.under3Minutes,
            ),
            searchLabelResolver.filterGroupLabel(
              context,
              sourceId: 'youtube',
              group: const YoutubeDurationFilterGroup(),
            ),
          ];
        }),
      );

      expect(labels, ['View count', 'Under 3 minutes', 'Duration']);
    });
  });

  group('neutral model label semantics', () {
    test('labels are display copy, never machine identifiers', () {
      expect(VideoDurationFilterOption.tenTo30Minutes.value, 'tenTo30Minutes');
      expect(
        VideoDurationFilterOption.tenTo30Minutes.label,
        isNot(VideoDurationFilterOption.tenTo30Minutes.value),
      );
      expect(UserType.allUsers.value, '0');
      expect(UserType.allUsers.label, isNot(UserType.allUsers.value));

      expect(const VideoDurationFilter().key, VideoDurationFilter.groupKey);
      expect(
        const VideoDurationFilter().label,
        isNot(VideoDurationFilter.groupKey),
      );

      expect(const YoutubeDurationFilterGroup().key, YoutubeFilterKey.duration);
      expect(
        const YoutubeDurationFilterGroup().label,
        isNot(YoutubeFilterKey.duration),
      );

      expect(
        ArticleSearchSort.pubdate.label,
        isNot(ArticleSearchSort.pubdate.value),
      );
      expect(
        YoutubeDurationFilterOption.under3Minutes.label,
        isNot(YoutubeDurationFilterOption.under3Minutes.value),
      );
      expect(
        YoutubeSearchSort.viewCount.label,
        isNot(YoutubeSearchSort.viewCount.value),
      );
    });
  });

  group('source package boundary', () {
    test('only the composition root imports concrete source packages', () {
      // `app/lib` consumes neutral capability interfaces from `packages/data`;
      // the source packages are wired only by `providers/`, so no other app
      // file may depend on one of them.
      final offenders = <String>[];
      for (final entity in Directory('lib').listSync(recursive: true)) {
        if (entity is! File || !entity.path.endsWith('.dart')) continue;
        final path = entity.path.replaceAll(r'\', '/');
        if (path.startsWith('lib/providers/')) continue;
        final source = entity.readAsStringSync();
        if (source.contains('package:bilibili/') ||
            source.contains('package:youtube/')) {
          offenders.add(path);
        }
      }

      expect(
        offenders,
        isEmpty,
        reason:
            'Concrete source packages must only be imported by the '
            'composition root under app/lib/providers/. Move the label or '
            'capability dispatch into a provider instead.',
      );
    });
  });
}
