import 'package:bilibili/bilibili.dart';
import 'package:bpi/bpi.dart';
import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:model/model.dart';

/// A neutral option carrying a source option's stable value, used to prove the
/// duration mapping reads [FilterOption.value] instead of the runtime type.
class const _NeutralOption(
  @override final String value,
  @override final String label,
) implements FilterOption {
  @override
  bool operator ==(Object other) =>
      other is _NeutralOption && other.value == value;

  @override
  int get hashCode => value.hashCode;
}

class MockNetworkSearchDataSource() implements NetworkSearchDataSource {
  String? lastCapturedQuery;
  Map<Symbol, dynamic>? lastNamedArguments;

  static final _emptyResult = NetworkSearchResult.fromJson(const {
    'page': 1,
    'pagesize': 20,
    'numResults': 0,
    'numPages': 1,
    'result': {},
  });

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.positionalArguments.isNotEmpty) {
      lastCapturedQuery = invocation.positionalArguments.first as String;
    }
    lastNamedArguments = invocation.namedArguments;
    return Future.value(_emptyResult);
  }
}

void main() {
  group('Bilibili Search Remote Data Sources Tests', () {
    late MockNetworkSearchDataSource mockNetwork;

    setUp(() {
      mockNetwork = MockNetworkSearchDataSource();
    });

    group('BiliVideoSearchRemoteDataSource', () {
      late BiliVideoSearchRemoteDataSource dataSource;

      setUp(() {
        dataSource = BiliVideoSearchRemoteDataSource(network: mockNetwork);
      });

      test('strips control characters from search video query', () async {
        final result = await dataSource.searchVideo(
          const SearchQuery(query: 'flut\r\nter\x00'),
        );
        expect(result, isA<Success<Page<VideoModel>, Exception>>());
        expect(mockNetwork.lastCapturedQuery, equals('flutter'));
      });

      test('passes the selected sort and duration to the network', () async {
        await dataSource.searchVideo(
          SearchQuery(
            query: 'flutter',
            sortOption: PhotoOrVideoSearchSort.pubdate,
            filters: [
              const VideoDurationFilter().copyWith(
                selection: VideoDurationFilterOption.tenTo30Minutes,
              ),
            ],
          ),
        );

        expect(mockNetwork.lastNamedArguments?[#order], 'pubdate');
        expect(mockNetwork.lastNamedArguments?[#duration], '2');
      });

      test(
        'maps the duration filter by stable value after a neutral rebuild',
        () async {
          const option = _NeutralOption('tenTo30Minutes', '10-30 minutes');

          await dataSource.searchVideo(
            const SearchQuery(
              query: 'flutter',
              filters: [
                SingleFilterGroup(
                  key: VideoDurationFilter.groupKey,
                  label: 'Duration',
                  options: [option],
                  selection: option,
                ),
              ],
            ),
          );

          expect(mockNetwork.lastNamedArguments?[#duration], '2');
        },
      );

      test(
        'omits the duration parameter for the all-duration option',
        () async {
          await dataSource.searchVideo(const SearchQuery(query: 'flutter'));

          expect(mockNetwork.lastNamedArguments?[#order], isNull);
          expect(mockNetwork.lastNamedArguments?[#duration], isNull);
        },
      );

      test(
        'returns empty Page when search video query is empty or whitespace',
        () async {
          final result = await dataSource.searchVideo(
            const SearchQuery(query: '   \r\n\x00'),
          );
          expect(result, isA<Success<Page<VideoModel>, Exception>>());
          expect(mockNetwork.lastCapturedQuery, isNull);
          if (result case Success(:final success)) {
            expect(success.data, isEmpty);
          }
        },
      );

      // 请求参数是 B 站搜索 API 的对外契约：枚举值名就是 wire 值，改名会静默改变
      // 请求。这里钉住字面量，改名必须同时改这里并确认 API 仍接受。
      Future<void> expectParameters(
        SearchQuery query,
        Map<Symbol, Object?> expected,
      ) async {
        mockNetwork.lastNamedArguments = null;
        await dataSource.searchVideo(query);
        expect(
          mockNetwork.lastNamedArguments,
          isNotNull,
          reason: '$query must reach the network, not short-circuit',
        );
        for (final MapEntry(key: name, value: value) in expected.entries) {
          expect(
            mockNetwork.lastNamedArguments?[name],
            value,
            reason: '$query must send $name=$value',
          );
        }
      }

      test('maps every exposed sort to its documented order value', () async {
        const expectedOrders = {
          PhotoOrVideoSearchSort.totalrank: 'totalrank',
          PhotoOrVideoSearchSort.click: 'click',
          PhotoOrVideoSearchSort.dm: 'dm',
          PhotoOrVideoSearchSort.pubdate: 'pubdate',
          PhotoOrVideoSearchSort.scores: 'scores',
          PhotoOrVideoSearchSort.stow: 'stow',
        };
        expect(
          PhotoOrVideoSearchSort.values,
          expectedOrders.keys,
          reason: 'a new sort option needs its own documented order value',
        );

        for (final MapEntry(key: sort, value: order)
            in expectedOrders.entries) {
          await expectParameters(
            SearchQuery(query: 'flutter', sortOption: sort),
            {#order: order},
          );
        }
      });

      test('maps every exposed duration to its numeric value', () async {
        const expectedDurations = {
          VideoDurationFilterOption.allDuration: null,
          VideoDurationFilterOption.below10Minutes: '1',
          VideoDurationFilterOption.tenTo30Minutes: '2',
          VideoDurationFilterOption.thirtyTo60Minutes: '3',
          VideoDurationFilterOption.above60Minutes: '4',
        };
        expect(
          VideoDurationFilterOption.values,
          expectedDurations.keys,
          reason: 'a new duration option needs its own documented value',
        );

        for (final MapEntry(key: option, value: duration)
            in expectedDurations.entries) {
          await expectParameters(
            SearchQuery(
              query: 'flutter',
              filters: [
                const VideoDurationFilter().copyWith(selection: option),
              ],
            ),
            {#duration: duration},
          );
        }
      });

      test('declares only the filters and sorts it actually sends', () {
        expect(dataSource.filters.single, isA<VideoDurationFilter>());
        expect(
          dataSource.sortOptions,
          PhotoOrVideoSearchSort.values,
          reason: 'the advertised sorts must be exactly the ones mapped above',
        );
      });
    });

    group('BiliCreatorProfileSearchRemoteDataSource', () {
      late BiliCreatorProfileSearchRemoteDataSource dataSource;

      setUp(() {
        dataSource = BiliCreatorProfileSearchRemoteDataSource(
          network: mockNetwork,
        );
      });

      test('strips control characters from creator profile query', () async {
        final result = await dataSource.searchCreatorProfile(
          'up\r\nmaster\x1f',
        );
        expect(result, isA<Success<Page<CreatorProfile>, Exception>>());
        expect(mockNetwork.lastCapturedQuery, equals('upmaster'));
      });

      test(
        'returns empty Page when creator profile query is empty or whitespace',
        () async {
          final result = await dataSource.searchCreatorProfile('\r\n   ');
          expect(result, isA<Success<Page<CreatorProfile>, Exception>>());
          expect(mockNetwork.lastCapturedQuery, isNull);
          if (result case Success(:final success)) {
            expect(success.data, isEmpty);
          }
        },
      );
    });

    group('BiliLiveRoomSearchRemoteDataSource', () {
      late BiliLiveRoomSearchRemoteDataSource dataSource;

      setUp(() {
        dataSource = BiliLiveRoomSearchRemoteDataSource(network: mockNetwork);
      });

      test('strips control characters from live room query', () async {
        final result = await dataSource.searchLiveRoom('live\x00stream\r\n');
        expect(result, isA<Success<Page<LiveRoomModel>, Exception>>());
        expect(mockNetwork.lastCapturedQuery, equals('livestream'));
      });

      test(
        'returns empty Page when live room query is empty or whitespace',
        () async {
          final result = await dataSource.searchLiveRoom('\x7f\x00');
          expect(result, isA<Success<Page<LiveRoomModel>, Exception>>());
          expect(mockNetwork.lastCapturedQuery, isNull);
          if (result case Success(:final success)) {
            expect(success.data, isEmpty);
          }
        },
      );
    });

    group('BiliAggregateSearchRemoteDataSource', () {
      late BiliAggregateSearchRemoteDataSource dataSource;

      setUp(() {
        dataSource = BiliAggregateSearchRemoteDataSource(network: mockNetwork);
      });

      test('strips control characters from aggregate search query', () async {
        final result = await dataSource.searchAll('all\r\nin\x00one');
        expect(result, isA<Success<AggregateSearchPage, Exception>>());
        expect(mockNetwork.lastCapturedQuery, equals('allinone'));
      });

      test('returns empty AggregateSearchPage when aggregate search query is empty or whitespace', () async {
        final result = await dataSource.searchAll(' \r\n ');
        expect(result, isA<Success<AggregateSearchPage, Exception>>());
        expect(mockNetwork.lastCapturedQuery, isNull);
        if (result case Success(:final success)) {
          expect(success.data, isEmpty);
          expect(success.creatorProfile, isNull);
          expect(success.creatorProfileVideos, isNull);
        }
      });
    });
  });
}
