import 'package:app/l10n/creator_audience_count_resolver.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/providers/creator_audience_count_provider.dart';
import 'package:app/providers/feed_title_provider.dart';
import 'package:app/providers/media_sources_provider.dart';
import 'package:app/providers/search_label_provider.dart';
import 'package:app/providers/source_name_provider.dart';
import 'package:bilibili/bilibili.dart';
import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:youtube/youtube.dart';

import '../helpers/source_clients.dart';

/// A neutral option no source package owns, used to prove unknown options fall
/// back to their neutral label instead of borrowing a source translation.
class const _ForeignOption(@override final String label)
    implements FilterOption {
  @override
  String get value => label;
}

/// Adapter that answers every capability with a marker containing [label], so a
/// test can tell which source produced a string.
class _FakeAdapter(@override final String sourceId, final String label)
    implements SourceLocalizationAdapter {
  @override
  String? sourceName(BuildContext context) => '$label-name';

  @override
  String? filterOptionLabel(
    BuildContext context, {
    required String groupKey,
    required FilterOption option,
  }) => '$label-option-$groupKey-${option.value}';

  @override
  String? filterGroupLabel(BuildContext context, {required String groupKey}) =>
      '$label-group-$groupKey';

  @override
  String? sortLabel(BuildContext context, SortOption option) =>
      '$label-sort-${option.value}';

  @override
  String? feedTitle(BuildContext context, String feedId) =>
      '$label-feed-$feedId';

  @override
  String? audienceCountLabel(BuildContext context, String count) =>
      '$count $label-audience';
}

/// A neutral option carrying a value a source owns, without that source's
/// concrete type.
class const _KnownValueOption(
  @override final String label,
  @override final String value,
) implements FilterOption;

/// A neutral sort carrying a value a source owns, without that source's
/// concrete type.
class const _KnownValueSort(
  @override final String label,
  @override final String value,
) implements SortOption {
  @override
  Map<String, String> toQueryParams() => const {};
}

/// Neutral sort option no source package owns, used to prove the fallback is
/// the option's own label rather than another source's translation.
class const _NeutralSortOption(@override final String label)
    implements SortOption {
  @override
  String get value => label;

  @override
  Map<String, String> toQueryParams() => const {};
}

/// Adapter that resolves nothing, standing in for a source with no copy.
class const _EmptyAdapter() implements SourceLocalizationAdapter {
  @override
  String get sourceId => 'empty';

  @override
  String? sourceName(BuildContext context) => null;

  @override
  String? filterOptionLabel(
    BuildContext context, {
    required String groupKey,
    required FilterOption option,
  }) => null;

  @override
  String? filterGroupLabel(BuildContext context, {required String groupKey}) =>
      null;

  @override
  String? sortLabel(BuildContext context, SortOption option) => null;

  @override
  String? feedTitle(BuildContext context, String feedId) => null;

  @override
  String? audienceCountLabel(BuildContext context, String count) => null;
}

SourceLocalizationRegistry _registryOf(SourceLocalizationAdapter adapter) =>
    SourceLocalizationRegistry([
      SourceLocalizationRegistration(adapter: adapter, delegates: const []),
    ]);

Widget _host(
  Locale locale,
  ValueChanged<BuildContext> onBuild, {
  List<LocalizationsDelegate<dynamic>>? delegates,
}) => MaterialApp(
  localizationsDelegates:
      delegates ??
      [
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
);

void main() {
  group('SourceLocalizationRegistry', () {
    test('rejects a duplicate source ID instead of overwriting it', () {
      expect(
        () => SourceLocalizationRegistry([
          SourceLocalizationRegistration(
            adapter: _FakeAdapter('bilibili', 'first'),
            delegates: const [],
          ),
          SourceLocalizationRegistration(
            adapter: _FakeAdapter('bilibili', 'second'),
            delegates: const [],
          ),
        ]),
        throwsArgumentError,
      );
    });

    test('rejects a non-canonical source ID', () {
      expect(
        () => SourceLocalizationRegistry([
          SourceLocalizationRegistration(
            adapter: _FakeAdapter(' Bilibili ', 'x'),
            delegates: const [],
          ),
        ]),
        throwsArgumentError,
      );
    });

    test('normalizes lookups and returns null for unknown sources', () {
      final registry = _registryOf(_FakeAdapter('bilibili', 'b'));

      expect(registry.adapterFor(' BILIBILI ')?.sourceId, 'bilibili');
      expect(registry.adapterFor('youtube'), isNull);
    });

    test('derives delegates from the same registrations', () {
      final registry = SourceLocalizationRegistry([
        SourceLocalizationRegistration(
          adapter: _FakeAdapter('bilibili', 'b'),
          delegates: const [BilibiliLocalizations.delegate],
        ),
        SourceLocalizationRegistration(
          adapter: _FakeAdapter('youtube', 'y'),
          delegates: const [YoutubeLocalizations.delegate],
        ),
      ]);

      expect(registry.delegates, [
        BilibiliLocalizations.delegate,
        YoutubeLocalizations.delegate,
      ]);
    });

    test('default registrations cover every default catalog source', () {
      for (final definition in createDefaultMediaSourceCatalog(
        testSourceClients,
      ).definitions) {
        final adapter = defaultSourceLocalizationRegistry.adapterFor(
          definition.id,
        );
        expect(
          adapter,
          isNotNull,
          reason: '${definition.id} has no localization adapter',
        );
        // A source with copy must ship its delegates, otherwise its copy would
        // silently fall back to the source locale in every other locale.
        final registration = defaultSourceLocalizationRegistrations.singleWhere(
          (registration) => registration.adapter.sourceId == definition.id,
        );
        expect(
          registration.delegates,
          isNotEmpty,
          reason: '${definition.id} registers no LocalizationsDelegate',
        );
      }
      expect(
        defaultSourceLocalizationRegistry.delegates,
        containsAll([
          BilibiliLocalizations.delegate,
          YoutubeLocalizations.delegate,
        ]),
      );
    });
  });

  group('search label dispatch', () {
    testWidgets('keeps equal keys independent per source', (tester) async {
      final resolver = MediaSourceSearchLabelResolver(
        SourceLocalizationRegistry([
          SourceLocalizationRegistration(
            adapter: _FakeAdapter('bilibili', 'b'),
            delegates: const [],
          ),
          SourceLocalizationRegistration(
            adapter: _FakeAdapter('youtube', 'y'),
            delegates: const [],
          ),
        ]),
      );
      const option = _ForeignOption('shared');
      late List<String> labels;

      await tester.pumpWidget(
        _host(const Locale('en'), (context) {
          labels = [
            for (final sourceId in ['bilibili', 'youtube'])
              resolver.filterOptionLabel(
                context,
                sourceId: sourceId,
                groupKey: 'duration',
                option: option,
              ),
          ];
        }),
      );

      expect(labels, ['b-option-duration-shared', 'y-option-duration-shared']);
    });

    testWidgets('unknown source and unknown key fall back to neutral labels', (
      tester,
    ) async {
      const option = _ForeignOption('Neutral');
      const group = SingleFilterGroup(
        key: 'duration',
        label: 'Neutral group',
        options: [option],
      );
      late List<String> labels;

      await tester.pumpWidget(
        _host(const Locale('en'), (context) {
          labels = [
            searchLabelResolver.filterOptionLabel(
              context,
              sourceId: 'unregistered',
              groupKey: group.key,
              option: option,
            ),
            searchLabelResolver.filterGroupLabel(
              context,
              sourceId: 'unregistered',
              group: group,
            ),
            searchLabelResolver.sortLabel(
              context,
              sourceId: 'unregistered',
              option: const _NeutralSortOption('Neutral sort'),
            ),
            // A registered source with an option it does not own also falls back.
            searchLabelResolver.filterOptionLabel(
              context,
              sourceId: 'bilibili',
              groupKey: group.key,
              option: option,
            ),
          ];
        }),
      );

      expect(labels, ['Neutral', 'Neutral group', 'Neutral sort', 'Neutral']);
    });

    testWidgets('an adapter that resolves nothing uses the neutral label', (
      tester,
    ) async {
      final resolver = MediaSourceSearchLabelResolver(
        _registryOf(const _EmptyAdapter()),
      );
      const option = _ForeignOption('Neutral');
      const group = SingleFilterGroup(
        key: 'duration',
        label: 'Display group',
        options: [option],
      );
      const sort = _NeutralSortOption('Display sort');
      late List<String> labels;

      await tester.pumpWidget(
        _host(const Locale('en'), (context) {
          labels = [
            resolver.filterOptionLabel(
              context,
              sourceId: 'empty',
              groupKey: group.key,
              option: option,
            ),
            resolver.filterGroupLabel(context, sourceId: 'empty', group: group),
            resolver.sortLabel(context, sourceId: 'empty', option: sort),
          ];
        }),
      );

      // The fallback is the model's display copy, not its machine key/value.
      expect(labels, ['Neutral', 'Display group', 'Display sort']);
    });

    testWidgets('neutral options and sorts resolve by stable value', (
      tester,
    ) async {
      const biliOption = _KnownValueOption(
        'Neutral duration',
        'tenTo30Minutes',
      );
      const ytOption = _KnownValueOption('Neutral upload date', 'today');
      const biliSort = _KnownValueSort('Neutral sort', 'pubdate');
      const ytSort = _KnownValueSort('Neutral sort', 'viewCount');
      late List<String> labels;

      await tester.pumpWidget(
        _host(const Locale('en'), (context) {
          labels = [
            searchLabelResolver.filterOptionLabel(
              context,
              sourceId: 'bilibili',
              groupKey: VideoDurationFilter.groupKey,
              option: biliOption,
            ),
            searchLabelResolver.filterOptionLabel(
              context,
              sourceId: 'youtube',
              groupKey: YoutubeFilterKey.uploadDate,
              option: ytOption,
            ),
            searchLabelResolver.sortLabel(
              context,
              sourceId: 'bilibili',
              option: biliSort,
            ),
            searchLabelResolver.sortLabel(
              context,
              sourceId: 'youtube',
              option: ytSort,
            ),
          ];
        }),
      );

      expect(labels, [
        '10-30 minutes',
        'Today',
        'Latest Published',
        'View count',
      ]);
    });

    testWidgets('switching locale updates the same option id', (tester) async {
      const option = VideoDurationFilterOption.below10Minutes;
      final resolved = <String, String>{};

      for (final locale in [const Locale('en'), const Locale('zh')]) {
        await tester.pumpWidget(
          _host(locale, (context) {
            resolved[locale.languageCode] = searchLabelResolver
                .filterOptionLabel(
                  context,
                  sourceId: 'bilibili',
                  groupKey: VideoDurationFilter.groupKey,
                  option: option,
                );
          }),
        );
      }

      expect(resolved['en'], 'Under 10 minutes');
      expect(resolved['zh'], '10分钟以下');
    });

    testWidgets('a picked group keeps its key and resolves by source', (
      tester,
    ) async {
      final picked = const VideoDurationFilter().copyWith(
        selection: VideoDurationFilterOption.below10Minutes,
      );

      expect(picked.key, VideoDurationFilter.groupKey);
      expect(picked, isA<SingleFilterGroup>());
      expect(picked.runtimeType, isNot(VideoDurationFilter));
      expect(picked.toQueryParams(), {
        VideoDurationFilter.groupKey:
            VideoDurationFilterOption.below10Minutes.value,
      });

      final resolved = <String, String>{};
      for (final locale in [const Locale('en'), const Locale('zh')]) {
        await tester.pumpWidget(
          _host(locale, (context) {
            resolved['${locale.languageCode}:group'] = searchLabelResolver
                .filterGroupLabel(context, sourceId: 'bilibili', group: picked);
            resolved['${locale.languageCode}:option'] = searchLabelResolver
                .filterOptionLabel(
                  context,
                  sourceId: 'bilibili',
                  groupKey: picked.key,
                  option: picked.selection!,
                );
          }),
        );
      }

      expect(resolved['en:group'], 'Duration');
      expect(resolved['zh:group'], '时长');
      expect(resolved['en:option'], 'Under 10 minutes');
      expect(resolved['zh:option'], '10分钟以下');
    });

    testWidgets('equal group keys resolve to each source own copy', (
      tester,
    ) async {
      late List<String> labels;
      await tester.pumpWidget(
        _host(const Locale('zh'), (context) {
          labels = [
            searchLabelResolver.filterGroupLabel(
              context,
              sourceId: 'bilibili',
              group: const VideoDurationFilter(),
            ),
            searchLabelResolver.filterGroupLabel(
              context,
              sourceId: 'youtube',
              group: const YoutubeDurationFilterGroup(),
            ),
          ];
        }),
      );

      // Both sources use the stable key `duration`, but each owns its copy.
      expect(VideoDurationFilter.groupKey, YoutubeFilterKey.duration);
      expect(labels, ['时长', '视频时长']);
    });
  });

  group('audience count labels', () {
    testWidgets('each source labels the count with its own term', (
      tester,
    ) async {
      final resolved = <String, String>{};
      for (final locale in [const Locale('en'), const Locale('zh')]) {
        await tester.pumpWidget(
          _host(locale, (context) {
            for (final sourceId in ['bilibili', 'youtube']) {
              resolved['${locale.languageCode}:$sourceId'] =
                  creatorAudienceCountResolver.audienceCountLabel(
                    context,
                    sourceId: sourceId,
                    count: '1.2K',
                  );
            }
          }),
        );
      }

      expect(resolved['en:bilibili'], '1.2K followers');
      expect(resolved['en:youtube'], '1.2K subscribers');
      expect(resolved['zh:bilibili'], '1.2K 粉丝');
      expect(resolved['zh:youtube'], '1.2K 订阅者');
    });

    testWidgets('unknown, missing and copy-less sources keep the bare count', (
      tester,
    ) async {
      final empty = MediaSourceCreatorAudienceCountResolver(
        _registryOf(const _EmptyAdapter()),
      );
      late List<String> labels;

      await tester.pumpWidget(
        _host(const Locale('zh'), (context) {
          labels = [
            creatorAudienceCountResolver.audienceCountLabel(
              context,
              sourceId: 'unregistered',
              count: '1.2K',
            ),
            creatorAudienceCountResolver.audienceCountLabel(
              context,
              sourceId: null,
              count: '1.2K',
            ),
            empty.audienceCountLabel(context, sourceId: 'empty', count: '1.2K'),
            const FallbackCreatorAudienceCountResolver().audienceCountLabel(
              context,
              sourceId: 'bilibili',
              count: '1.2K',
            ),
          ];
        }),
      );

      // 未知来源不得借用某个平台的术语，只能显示数字本身。
      expect(labels, ['1.2K', '1.2K', '1.2K', '1.2K']);
    });

    testWidgets('a registered source never borrows another source copy', (
      tester,
    ) async {
      late List<String> labels;

      await tester.pumpWidget(
        _host(const Locale('zh'), (context) {
          labels = [
            for (final sourceId in ['bilibili', 'youtube'])
              creatorAudienceCountResolver.audienceCountLabel(
                context,
                sourceId: sourceId,
                count: '500',
              ),
          ];
        }),
      );

      expect(labels.first, contains('粉丝'));
      expect(labels.first, isNot(contains('订阅者')));
      expect(labels.last, contains('订阅者'));
      expect(labels.last, isNot(contains('粉丝')));
    });
  });

  group('missing source delegates', () {
    testWidgets('fall back to the source locale without throwing', (
      tester,
    ) async {
      final zh = lookupBilibiliLocalizations(const Locale('zh'));
      late List<String> labels;

      await tester.pumpWidget(
        _host(
          const Locale('en'),
          (context) {
            labels = [
              searchLabelResolver.filterOptionLabel(
                context,
                sourceId: 'bilibili',
                groupKey: VideoDurationFilter.groupKey,
                option: VideoDurationFilterOption.below10Minutes,
              ),
              sourceNameResolver.sourceName(
                context,
                'bilibili',
                fallback: 'Bilibili',
              ),
              MediaSourceFeedTitleResolver(defaultSourceLocalizationRegistry)
                  .resolve(
                    context,
                    sourceId: 'bilibili',
                    feedId: 'popular',
                    fallback: 'data title',
                  ),
            ];
          },
          // No source delegates: the adapter must not use `biliL10n`'s forced
          // unwrap, it must resolve the declared fallback locale.
          delegates: [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
        ),
      );

      expect(labels, [
        zh.videoDurationUnder10Min,
        zh.sourceName,
        zh.feedTitlePopular,
      ]);
    });
  });

  group('source names', () {
    testWidgets('localize Bilibili and YouTube by locale', (tester) async {
      final resolved = <String, String>{};
      for (final locale in [const Locale('en'), const Locale('zh')]) {
        await tester.pumpWidget(
          _host(locale, (context) {
            for (final sourceId in ['bilibili', 'youtube']) {
              resolved['${locale.languageCode}:$sourceId'] = sourceNameResolver
                  .sourceName(context, sourceId, fallback: 'Fallback');
            }
          }),
        );
      }

      expect(resolved['en:bilibili'], 'Bilibili');
      expect(resolved['zh:bilibili'], '哔哩哔哩');
      expect(resolved['en:youtube'], 'YouTube');
      expect(resolved['zh:youtube'], 'YouTube');
    });

    testWidgets('fall back to the catalog name for unknown sources', (
      tester,
    ) async {
      late String name;
      await tester.pumpWidget(
        _host(const Locale('en'), (context) {
          name = sourceNameResolver.sourceName(
            context,
            'unregistered',
            fallback: 'Catalog name',
          );
        }),
      );

      expect(name, 'Catalog name');
    });
  });

  group('feed titles', () {
    testWidgets('resolve through the registry and fall back otherwise', (
      tester,
    ) async {
      final l10n = lookupBilibiliLocalizations(const Locale('en'));
      final resolved = <String, String>{};
      await tester.pumpWidget(
        _host(const Locale('en'), (context) {
          final resolver = MediaSourceFeedTitleResolver(
            defaultSourceLocalizationRegistry,
          );
          resolved['known'] = resolver.resolve(
            context,
            sourceId: 'bilibili',
            feedId: 'popular',
            fallback: 'data title',
          );
          resolved['unknownFeed'] = resolver.resolve(
            context,
            sourceId: 'bilibili',
            feedId: 'not-a-feed',
            fallback: 'data title',
          );
          resolved['unknownSource'] = resolver.resolve(
            context,
            sourceId: 'unregistered',
            feedId: 'popular',
            fallback: 'data title',
          );
        }),
      );

      expect(resolved['known'], l10n.feedTitlePopular);
      expect(resolved['unknownFeed'], 'data title');
      expect(resolved['unknownSource'], 'data title');
    });
  });

  group('delegate registration', () {
    test('every registered delegate supports and loads each app locale', () async {
      const appLocales = [Locale('en'), Locale('zh')];
      final appLanguageCodes = appLocales.map((locale) => locale.languageCode);

      // A source that adds a Locale must ship its resources for that Locale,
      // otherwise the delegate silently skips it and the source falls back.
      expect(
        BilibiliLocalizations.supportedLocales.map(
          (locale) => locale.languageCode,
        ),
        containsAll(appLanguageCodes),
      );
      expect(
        YoutubeLocalizations.supportedLocales.map(
          (locale) => locale.languageCode,
        ),
        containsAll(appLanguageCodes),
      );

      for (final registration in defaultSourceLocalizationRegistrations) {
        expect(
          registration.delegates,
          isNotEmpty,
          reason: '${registration.adapter.sourceId} registers no delegate',
        );
        for (final delegate in registration.delegates) {
          for (final locale in appLocales) {
            expect(
              delegate.isSupported(locale),
              isTrue,
              reason:
                  '${registration.adapter.sourceId} delegate must support '
                  '$locale',
            );
            expect(
              await delegate.load(locale),
              isNotNull,
              reason:
                  '${registration.adapter.sourceId} delegate must load $locale',
            );
          }
        }
      }
    });

    testWidgets('MaterialApp installs the source delegates for every locale', (
      tester,
    ) async {
      for (final locale in [const Locale('en'), const Locale('zh')]) {
        late bool bilibiliLoaded;
        late bool youtubeLoaded;
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: [
              ...AppLocalizations.localizationsDelegates,
              ...GlobalMaterialLocalizations.delegates,
              ...sourceLocalizationsDelegates,
            ],
            supportedLocales: const [
              Locale('zh', 'CN'),
              ...AppLocalizations.supportedLocales,
            ],
            locale: locale,
            home: Builder(
              builder: (context) {
                bilibiliLoaded = BilibiliLocalizations.of(context) != null;
                youtubeLoaded = YoutubeLocalizations.of(context) != null;
                return const SizedBox.shrink();
              },
            ),
          ),
        );

        expect(bilibiliLoaded, isTrue, reason: 'bilibili missing for $locale');
        expect(youtubeLoaded, isTrue, reason: 'youtube missing for $locale');
      }
    });
  });
}
