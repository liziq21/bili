import 'package:app/feature/home/bloc/home_bloc.dart';
import 'package:app/feature/home/home_config.dart';
import 'package:data/data.dart' hide Page;
import 'package:flutter_test/flutter_test.dart';

void main() {
  FeedSectionState<VideoModel> videoSection(String id, String title) =>
      FeedSectionState<VideoModel>(id: id, title: title);

  FeedSectionState<LiveRoomModel> liveSection(String id, String title) =>
      FeedSectionState<LiveRoomModel>(id: id, title: title);

  HomeState buildState({
    HomeConfig? homeConfig,
    String? filterId,
    List<FeedSectionState<VideoModel>> videoSections = const [],
    List<FeedSectionState<LiveRoomModel>> liveSections = const [],
  }) => HomeState(
    sourceId: 'test',
    homeConfig: homeConfig ?? HomeConfig({}),
    filterId: filterId,
    videoSections: videoSections,
    liveSections: liveSections,
  );

  group('filters', () {
    test('follows configured sort order and drops hidden tabs', () {
      final state = buildState(
        homeConfig: HomeConfig({
          'test': HomeSourceConfig(const [
            HomeTabConfig(id: 'popular', label: 'Popular', sortOrder: 2),
            HomeTabConfig(id: 'ranking', label: 'Ranking', sortOrder: 1),
            HomeTabConfig(id: 'live', label: 'Live', isVisible: false),
          ]),
        }),
        videoSections: [
          videoSection('popular', 'Popular'),
          videoSection('ranking', 'Ranking'),
        ],
        liveSections: [liveSection('live', 'Live')],
      );

      expect(state.filters.map((filter) => filter.id), [
        HomeState.videoFilterId('ranking'),
        HomeState.videoFilterId('popular'),
      ]);
      expect(state.filters.map((filter) => filter.label), [
        'Ranking',
        'Popular',
      ]);
    });

    test('falls back to section order when the source has no config', () {
      final state = buildState(
        videoSections: [
          videoSection('popular', 'Popular'),
          videoSection('ranking', 'Ranking'),
        ],
        liveSections: [liveSection('live', 'Live')],
      );

      expect(state.filters.map((filter) => filter.id), [
        HomeState.videoFilterId('popular'),
        HomeState.videoFilterId('ranking'),
        HomeState.liveFilterId('live'),
      ]);
    });
  });

  group('activeFilter', () {
    test('prefers the selected filter id', () {
      final state = buildState(
        filterId: HomeState.videoFilterId('ranking'),
        videoSections: [
          videoSection('popular', 'Popular'),
          videoSection('ranking', 'Ranking'),
        ],
      );

      expect(state.activeFilter?.rawId, 'ranking');
    });

    test('falls back to the configured main tab', () {
      final state = buildState(
        homeConfig: HomeConfig({
          'test': HomeSourceConfig(const [
            HomeTabConfig(id: 'popular', label: 'Popular'),
            HomeTabConfig(id: 'ranking', label: 'Ranking'),
          ], mainTabId: 'ranking'),
        }),
        videoSections: [
          videoSection('popular', 'Popular'),
          videoSection('ranking', 'Ranking'),
        ],
      );

      expect(state.activeFilter?.rawId, 'ranking');
    });

    test('falls back to the first filter when nothing is selected', () {
      final state = buildState(
        videoSections: [videoSection('popular', 'Popular')],
      );

      expect(state.activeFilter?.rawId, 'popular');
    });

    test('is null when the source provides no feeds', () {
      final state = buildState();

      expect(state.activeFilter, isNull);
    });
  });

  group('visible sections', () {
    test('only expose the section matching the active filter', () {
      final state = buildState(
        filterId: HomeState.liveFilterId('live'),
        videoSections: [videoSection('popular', 'Popular')],
        liveSections: [liveSection('live', 'Live')],
      );

      expect(state.visibleVideoSections, isEmpty);
      expect(state.visibleLiveSections.single.id, 'live');
    });
  });

  group('derived value caching', () {
    test('computes each derived value once per state instance', () {
      final state = buildState(
        videoSections: [
          videoSection('popular', 'Popular'),
          videoSection('ranking', 'Ranking'),
        ],
      );

      expect(identical(state.filters, state.filters), isTrue);
      expect(identical(state.activeFilter, state.activeFilter), isTrue);
      expect(
        identical(state.visibleVideoSections, state.visibleVideoSections),
        isTrue,
      );
      expect(
        identical(state.visibleLiveSections, state.visibleLiveSections),
        isTrue,
      );
    });

    test('copyWith rebuilds the cache instead of reusing the old state', () {
      final state = buildState(
        videoSections: [
          videoSection('popular', 'Popular'),
          videoSection('ranking', 'Ranking'),
        ],
      );
      final selected = state.copyWith(
        filterId: HomeState.videoFilterId('ranking'),
      );

      expect(identical(selected.activeFilter, state.activeFilter), isFalse);
      expect(state.activeFilter?.rawId, 'popular');
      expect(selected.activeFilter?.rawId, 'ranking');
    });

    test('reading the cache does not change state equality', () {
      final first = buildState(
        videoSections: [videoSection('popular', 'Popular')],
      );
      final second = buildState(
        videoSections: [videoSection('popular', 'Popular')],
      );

      expect(first, second);
      first.filters;
      first.activeFilter;
      first.visibleVideoSections;
      expect(first, second);
    });
  });
}
