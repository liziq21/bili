import 'dart:async';
import 'dart:convert';

import 'package:data/data.dart';
import 'package:flutter/widgets.dart' hide Page;
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:model/model.dart';
import 'package:test/test.dart';
import 'package:youtube/src/youtube_utils.dart';
import 'package:youtube/youtube.dart';

/// A neutral option whose value matches a YouTube option but whose type does
/// not, proving label resolution uses the stable value.
class const _NeutralOption(
  @override final String label,
  @override final String value,
) implements FilterOption;

/// A neutral sort whose value matches a YouTube sort but whose type does not.
class const _NeutralSort(
  @override final String label,
  @override final String value,
) implements SortOption {
  @override
  Map<String, String> toQueryParams() => const {};
}

void main() {
  group('YouTube Package Initializer Tests', () {
    test('YouTube facade creates RemoteDataSources with sourceId "youtube" and exposes sort & filter options', () {
      final youtube = YouTube(
        httpClient: MockClient((_) async => http.Response('', 200)),
      );

      final videoDS = youtube.capabilities.search.videos!;
      final creatorDS = youtube.capabilities.search.creatorProfiles!;
      final suggestDS = youtube.capabilities.search.suggest!;

      expect(videoDS, isA<VideoSearchRemoteDataSource>());
      expect(creatorDS, isA<CreatorProfileSearchRemoteDataSource>());
      expect(suggestDS, isA<SearchSuggestRemoteDataSource>());

      expect(videoDS.sourceId, equals('youtube'));
      expect(creatorDS.sourceId, equals('youtube'));
      expect(suggestDS.sourceId, equals('youtube'));

      expect(videoDS.sortOptions, isNotEmpty);
      expect(videoDS.sortOptions.length, equals(4));

      expect(videoDS.filters, isNotEmpty);
      expect(videoDS.filters.length, equals(3));
      // Channel search takes only a query and page key, so it must not
      // advertise sort/filter metadata it cannot apply.
      expect(creatorDS.sortOptions, isEmpty);
      expect(creatorDS.filters, isEmpty);
      expect(
        youtube.capabilities.feeds.videos.map((feed) => feed.id),
        equals(['live', 'gaming', 'podcasts']),
      );
      expect(
        youtube.capabilities.feeds.videos,
        same(youtube.capabilities.feeds.videos),
        reason:
            'the discovery feeds keep the next-page continuation token in '
            'memory, so a second read must not build fresh instances',
      );

      unawaited(youtube.close());
    });

    test(
      'YouTube routes every request through the injected http client',
      () async {
        var clientUsed = false;
        final mockClient = MockClient((_) async {
          clientUsed = true;
          return http.Response('unavailable', 503);
        });

        final youtube = YouTube(httpClient: mockClient);
        final ds = youtube.capabilities.search.videos!;
        await ds.searchVideo(const SearchQuery(query: 'test', pageKey: 1));

        expect(clientUsed, isTrue);
        await youtube.close();
      },
    );

    test('Remote data sources sanitize error handling and do not leak stack traces into Result.error', () async {
      final youtube = YouTube(
        httpClient: MockClient((_) async => http.Response('unavailable', 503)),
      );

      final ds = youtube.capabilities.search.videos!;
      final videoRes = await ds.searchVideo(
        SearchQuery(
          query: 'test',
          pageKey: 1,
          filters: const [
            SingleFilterGroup(
              key: 'upload_date',
              label: 'invalid',
              options: [YoutubeUploadDateFilterOption.today],
              selection: YoutubeUploadDateFilterOption.today,
            ),
          ],
        ),
      );
      expect(videoRes, isA<Result<Page<VideoModel>, Exception>>());
      expect(videoRes, isA<Error>());
      if (videoRes is Error) {
        expect(videoRes.toString(), isNot(contains('\n#0')));
      }

      await youtube.close();
    });

    test(
      'sort and filter options encode to the tokens the YouTube chips use',
      () {
        expect(YoutubeSearchSort.relevance.sortValue, equals(0));
        expect(YoutubeSearchSort.rating.sortValue, equals(1));
        expect(YoutubeSearchSort.uploadDate.sortValue, equals(2));
        expect(YoutubeSearchSort.viewCount.sortValue, equals(3));

        expect(YoutubeDurationFilterOption.under3Minutes.paramValue, 4);
        expect(YoutubeDurationFilterOption.threeTo20Minutes.paramValue, 5);
        expect(YoutubeDurationFilterOption.over20Minutes.paramValue, 2);

        // 序列化值保持重命名前的写法：旧版本保存的时长筛选必须仍能解析。
        expect(
          YoutubeDurationFilterOption.under3Minutes.value,
          'under4Minutes',
        );
        expect(
          YoutubeDurationFilterOption.threeTo20Minutes.value,
          'fourTo20Minutes',
        );
        expect(
          YoutubeDurationFilterOption.over20Minutes.value,
          'over20Minutes',
        );

        expect(YoutubeFeatureFilterOption.hd.paramValue, 4);
        expect(YoutubeFeatureFilterOption.subtitles.paramValue, 5);
        expect(YoutubeFeatureFilterOption.creativeCommons.paramValue, 6);
        expect(YoutubeFeatureFilterOption.threeD.paramValue, 7);
        expect(YoutubeFeatureFilterOption.live.paramValue, 8);
        expect(YoutubeFeatureFilterOption.fourK.paramValue, 14);
        expect(YoutubeFeatureFilterOption.threeSixty.paramValue, 15);
        expect(YoutubeFeatureFilterOption.hdr.paramValue, 25);
      },
    );

    test('neutral labels are display copy, not machine identifiers', () {
      expect(YoutubeDurationFilterOption.under3Minutes.value, 'under4Minutes');
      expect(
        YoutubeDurationFilterOption.under3Minutes.label,
        isNot(YoutubeDurationFilterOption.under3Minutes.value),
      );
      expect(
        const YoutubeDurationFilterGroup().label,
        isNot(YoutubeFilterKey.duration),
      );
      expect(
        YoutubeSearchSort.viewCount.label,
        isNot(YoutubeSearchSort.viewCount.value),
      );
    });

    test('labels the creator audience as subscribers in zh and en', () {
      final zh = lookupYoutubeLocalizations(const Locale('zh'));
      final en = lookupYoutubeLocalizations(const Locale('en'));

      expect(zh.subscribersCount('1.2万'), equals('1.2万 订阅者'));
      expect(en.subscribersCount('12K'), equals('12K subscribers'));
    });

    test('Search sort and filter options localize correctly in Chinese (zh) and English (en)', () {
      final zh = lookupYoutubeLocalizations(const Locale('zh'));
      final en = lookupYoutubeLocalizations(const Locale('en'));

      // Sort option localization
      expect(YoutubeSearchSort.relevance.labelWithL10n(zh), equals('相关性'));
      expect(
        YoutubeSearchSort.relevance.labelWithL10n(en),
        equals('Relevance'),
      );

      expect(YoutubeSearchSort.uploadDate.labelWithL10n(zh), equals('上传时间'));
      expect(
        YoutubeSearchSort.uploadDate.labelWithL10n(en),
        equals('Upload date'),
      );

      expect(YoutubeSearchSort.viewCount.labelWithL10n(zh), equals('播放量'));
      expect(
        YoutubeSearchSort.viewCount.labelWithL10n(en),
        equals('View count'),
      );

      expect(YoutubeSearchSort.rating.labelWithL10n(zh), equals('评分'));
      expect(YoutubeSearchSort.rating.labelWithL10n(en), equals('Rating'));

      // Filter option localization
      expect(
        YoutubeUploadDateFilterOption.today.labelWithL10n(zh),
        equals('今天'),
      );
      expect(
        YoutubeUploadDateFilterOption.today.labelWithL10n(en),
        equals('Today'),
      );

      expect(
        YoutubeDurationFilterOption.under3Minutes.labelWithL10n(zh),
        equals('3分钟以下'),
      );
      expect(
        YoutubeDurationFilterOption.under3Minutes.labelWithL10n(en),
        equals('Under 3 minutes'),
      );

      expect(YoutubeFeatureFilterOption.live.labelWithL10n(zh), equals('直播'));
      expect(YoutubeFeatureFilterOption.live.labelWithL10n(en), equals('Live'));

      // Filter group title localization
      const uploadGroup = YoutubeUploadDateFilterGroup();
      const durationGroup = YoutubeDurationFilterGroup();
      const featureGroup = YoutubeFeatureFilterGroup();

      expect(uploadGroup.labelWithL10n(zh), equals('上传时间'));
      expect(uploadGroup.labelWithL10n(en), equals('Upload date'));

      expect(durationGroup.labelWithL10n(zh), equals('视频时长'));
      expect(durationGroup.labelWithL10n(en), equals('Duration'));

      expect(featureGroup.labelWithL10n(zh), equals('功能特性'));
      expect(featureGroup.labelWithL10n(en), equals('Features'));
    });

    test('neutral filter options and groups resolve by YouTube key only', () {
      final zh = lookupYoutubeLocalizations(const Locale('zh'));
      final en = lookupYoutubeLocalizations(const Locale('en'));

      // The filter sheet replaces entries in a List<FilterGroup>, so after a
      // pick the entry is a neutral SingleFilterGroup. It still names the same
      // YouTube group by key and its selected option by value.
      final picked = const YoutubeUploadDateFilterGroup().copyWith(
        selection: YoutubeUploadDateFilterOption.today,
      );
      final FilterGroup neutral = SingleFilterGroup(
        key: picked.key,
        label: picked.label,
        options: picked.options,
        selection: picked.selection,
      );
      expect(en.filterGroupTitle(neutral.key), equals('Upload date'));
      expect(zh.filterGroupTitle(neutral.key), equals('上传时间'));
      final selection = (neutral as SingleFilterGroup).selection!;
      expect(
        youtubeOptionLabel(neutral.key, selection.value, en),
        equals('Today'),
      );
      expect(
        youtubeOptionLabel(neutral.key, selection.value, zh),
        equals('今天'),
      );

      // A neutral option with a known value resolves without its concrete type.
      const neutralOption = _NeutralOption('Neutral', 'today');
      expect(
        youtubeOptionLabel(
          YoutubeFilterKey.uploadDate,
          neutralOption.value,
          en,
        ),
        equals('Today'),
      );
      expect(
        youtubeOptionLabel(YoutubeFilterKey.duration, 'under4Minutes', zh),
        equals('3分钟以下'),
      );
      expect(
        youtubeOptionLabel(YoutubeFilterKey.feature, 'fourK', en),
        equals('4K'),
      );
      expect(
        youtubeOptionLabel(YoutubeFilterKey.feature, 'threeSixty', zh),
        equals('360°'),
      );
      expect(
        youtubeOptionLabel(YoutubeFilterKey.uploadDate, 'unknown', en),
        isNull,
      );

      // A key from another source resolves to nothing, so YouTube's copy is
      // never substituted for that source's label.
      const otherGroup = SingleFilterGroup(
        key: 'pubdate',
        label: '发布时间',
        options: [],
      );
      expect(en.filterGroupTitle(otherGroup.key), isNull);
      expect(
        youtubeSortLabel(YoutubeSearchSort.rating.value, en),
        equals('Rating'),
      );
      const neutralSort = _NeutralSort('Neutral', 'viewCount');
      expect(youtubeSortLabel(neutralSort.value, en), equals('View count'));
      expect(youtubeSortLabel('unknown', en), isNull);
    });

    test('every static discovery feed id has the expected localized title', () {
      final zh = lookupYoutubeLocalizations(const Locale('zh'));
      final en = lookupYoutubeLocalizations(const Locale('en'));
      final youtube = YouTube(
        httpClient: MockClient((_) async => http.Response('', 200)),
      );
      addTearDown(youtube.close);
      final expected = <String, (String, String)>{
        'live': ('直播', 'Live'),
        'gaming': ('游戏', 'Gaming'),
        'podcasts': ('播客', 'Podcasts'),
      };
      final feedIds = youtube.capabilities.feeds.videos.map((feed) => feed.id);

      expect(feedIds.toSet(), expected.keys.toSet());
      for (final MapEntry(key: feedId, value: (zhTitle, enTitle))
          in expected.entries) {
        expect(zh.feedTitle(feedId), zhTitle, reason: feedId);
        expect(en.feedTitle(feedId), enTitle, reason: feedId);
      }
      // Dynamic or unknown feed ids stay untranslated for the caller to render.
      expect(en.feedTitle('dQw4w9WgXcQ'), isNull);
    });

    test(
      'video search sends the encoded InnerTube params for sort and filters',
      () async {
        Map<String, dynamic>? requestBody;
        final youtube = YouTube(
          httpClient: MockClient((request) async {
            requestBody = jsonDecode(request.body) as Map<String, dynamic>;
            return http.Response(jsonEncode({'contents': {}}), 200);
          }),
        );

        final result = await youtube.capabilities.search.videos!.searchVideo(
          const SearchQuery(
            query: 'flutter',
            sortOption: YoutubeSearchSort.viewCount,
            filters: [
              YoutubeUploadDateFilterGroup(
                selection: YoutubeUploadDateFilterOption.today,
              ),
              YoutubeFeatureFilterGroup(
                selections: {YoutubeFeatureFilterOption.fourK},
              ),
            ],
          ),
        );

        expect(result, isA<Success<Page<VideoModel>, Exception>>());
        // Pinned to the wire format YouTube itself uses: field 1 sort = 3
        // (Popularity), field 2 filters = today + video + 4K.
        expect(requestBody?['params'], equals('CAMSBggCEAFwAQ=='));

        await youtube.close();
      },
    );

    test('searchSuggestDataSource sanitizes control characters and returns empty list on blank queries', () async {
      var requestMade = false;
      final youtube = YouTube(
        httpClient: MockClient((request) async {
          requestMade = true;
          expect(request.url.queryParameters['q'], equals('flutter'));
          return http.Response(
            '["flutter", [["flutter tutorial", 0], ["flutter course", 0]]]',
            200,
            headers: {'content-type': 'text/plain'},
          );
        }),
      );

      final suggestDS = youtube.capabilities.search.suggest!;

      // Blank or control-character-only query fast returns Result.success([])
      final blankResult = await suggestDS.getSuggests('   \r\n\x00 ');
      expect(blankResult, isA<Success<List<String>, Exception>>());
      expect(
        (blankResult as Success<List<String>, Exception>).success,
        isEmpty,
      );
      expect(requestMade, isFalse);

      // Query with control characters sanitizes query input and suggestion outputs
      final result = await suggestDS.getSuggests('flut\r\nter\x00');
      expect(requestMade, isTrue);
      expect(result, isA<Success<List<String>, Exception>>());
      expect(
        (result as Success<List<String>, Exception>).success,
        equals(['flutter tutorial', 'flutter course']),
      );

      await youtube.close();
    });

    test('videoSearchDataSource and creatorProfileSearchDataSource sanitize control characters and handle blank queries', () async {
      var videoRequestMade = false;
      var creatorRequestMade = false;

      final youtube = YouTube(
        httpClient: MockClient((request) async {
          if (request.url.path.contains('/search')) {
            videoRequestMade = true;
            creatorRequestMade = true;
          }
          return http.Response('{}', 200);
        }),
      );

      final videoDS = youtube.capabilities.search.videos!;
      final creatorDS = youtube.capabilities.search.creatorProfiles!;

      // Blank query fast-returns empty Page without making HTTP request
      final blankVideoRes = await videoDS.searchVideo(
        const SearchQuery(query: '  \r\n\x00  '),
      );
      expect(blankVideoRes, isA<Success<Page<VideoModel>, Exception>>());
      expect(
        (blankVideoRes as Success<Page<VideoModel>, Exception>).success.data,
        isEmpty,
      );
      expect(videoRequestMade, isFalse);

      final blankCreatorRes = await creatorDS.searchCreatorProfile('  \x1f  ');
      expect(blankCreatorRes, isA<Success<Page<CreatorProfile>, Exception>>());
      expect(
        (blankCreatorRes as Success<Page<CreatorProfile>, Exception>)
            .success
            .data,
        isEmpty,
      );
      expect(creatorRequestMade, isFalse);

      await youtube.close();
    });

    test('parseYoutubeCount reads grouped and decimal-comma counts', () {
      expect(parseYoutubeCount('12,825,676 views'), 12825676);
      expect(parseYoutubeCount('1,234'), 1234);
      expect(parseYoutubeCount('85.6K subscribers'), 85600);
      expect(parseYoutubeCount('8.56万位订阅者'), 85600);
      expect(parseYoutubeCount('1.2M views'), 1200000);
      expect(parseYoutubeCount('1,2 Mio. Abonnenten'), 1200000);
      expect(parseYoutubeCount('1,2K'), 1200);
      expect(parseYoutubeCount('No views'), isNull);
      expect(parseYoutubeCount(null), isNull);
    });

    test('parseYoutubePublicationTime marks absolute and relative times', () {
      // 绝对时间（ISO 日期）可以直接和订阅时刻比较。
      final exact = parseYoutubePublicationTime('2026-11-01T12:00:00Z');
      expect(exact.date, DateTime.parse('2026-11-01T12:00:00Z'));
      expect(exact.precision, PublishedAtPrecision.exact);

      // 相对文本只能估个大概，不能用来判断「是否晚于订阅」。
      final relative = parseYoutubePublicationTime('3 days ago');
      expect(relative.date, isNotNull);
      expect(relative.precision, PublishedAtPrecision.relative);
      expect(
        parseYoutubePublicationTime('3 天前').precision,
        PublishedAtPrecision.relative,
      );

      // 没有可用时间时既不猜日期，也不声明精度。
      expect(parseYoutubePublicationTime(null), (date: null, precision: null));
      expect(parseYoutubePublicationTime('  '), (date: null, precision: null));
      expect(parseYoutubePublicationTime('1.2M views'), (
        date: null,
        precision: null,
      ));
    });

    test('parseYoutubePublicationTimeFromRows skips unparsable rows', () {
      // 频道锁定的元数据行混杂播放量、时长和日期文本。
      final parsed = parseYoutubePublicationTimeFromRows([
        '1.2M views',
        '3:21',
        '2026-11-01T12:00:00Z',
        '2 days ago',
      ]);
      expect(parsed.date, DateTime.parse('2026-11-01T12:00:00Z'));
      expect(parsed.precision, PublishedAtPrecision.exact);

      final relative = parseYoutubePublicationTimeFromRows([
        '订阅 1.2 万',
        '2 天前',
      ]);
      expect(relative.date, isNotNull);
      expect(relative.precision, PublishedAtPrecision.relative);

      expect(parseYoutubePublicationTimeFromRows(['1.2M views', '3:21']), (
        date: null,
        precision: null,
      ));
    });

    test('parseYoutubeDuration reads m:ss and h:mm:ss', () {
      expect(parseYoutubeDuration('3:21'), 201);
      expect(parseYoutubeDuration('2:44:25'), 9865);
      expect(parseYoutubeDuration(' 12:05 '), 725);
      expect(parseYoutubeDuration(null), isNull);
      expect(parseYoutubeDuration(''), isNull);
      expect(parseYoutubeDuration('LIVE'), isNull);
      expect(parseYoutubeDuration('3:xx'), isNull);
      expect(parseYoutubeDuration('1:2:3:4'), isNull);
    });

    test('normalizeYoutubeUrl and buildYoutubeWatchUrl tests', () {
      const secure = 'https://yt3.googleusercontent.com/pic.jpg';
      expect(normalizeYoutubeUrl(null), isNull);
      expect(normalizeYoutubeUrl(''), isNull);
      expect(normalizeYoutubeUrl('  \r\n\t'), isNull);
      expect(
        normalizeYoutubeUrl('//yt3.googleusercontent.com/pic.jpg'),
        equals(secure),
      );
      expect(
        normalizeYoutubeUrl('  //yt3.googleusercontent.com/pic.jpg  '),
        equals(secure),
      );
      expect(
        normalizeYoutubeUrl('http://yt3.googleusercontent.com/pic.jpg'),
        equals(secure),
      );
      expect(
        normalizeYoutubeUrl('https://yt3.googleusercontent.com/pic.jpg'),
        equals(secure),
      );
      expect(
        normalizeYoutubeUrl('HTTP://yt3.googleusercontent.com/pic.jpg'),
        equals(secure),
      );
      expect(
        normalizeYoutubeUrl('HtTp://yt3.googleusercontent.com/pic.jpg'),
        equals(secure),
      );
      expect(
        normalizeYoutubeUrl(' https://yt3.googleusercontent.com/pic.jpg '),
        equals(secure),
      );
      for (final url in [
        'ftp://yt3.googleusercontent.com/pic.jpg',
        'data:image/png;base64,AAAA',
        'javascript:alert(1)',
        '/pic.jpg',
      ]) {
        expect(normalizeYoutubeUrl(url), isNull, reason: url);
      }

      expect(buildYoutubeWatchUrl(null), equals(''));
      expect(buildYoutubeWatchUrl(''), equals(''));
      expect(buildYoutubeWatchUrl('   \r\n\x00 '), equals(''));
      expect(
        buildYoutubeWatchUrl('abc123\r\n45\x00'),
        equals('https://www.youtube.com/watch?v=abc12345'),
      );
    });

    test('videoSearchDataSource and creatorProfileSearchDataSource normalize thumbnail URLs in DTOs', () async {
      final jsonResponse = '''
{
  "contents": {
    "twoColumnSearchResultsRenderer": {
      "primaryContents": {
        "sectionListRenderer": {
          "contents": [
            {
              "itemSectionRenderer": {
                "contents": [
                  {
                    "videoRenderer": {
                      "videoId": "abc12345",
                      "title": {"runs": [{"text": "Sample Video"}]},
                      "thumbnail": {
                        "thumbnails": [
                          {"url": "//yt3.googleusercontent.com/thumb.jpg", "width": 120, "height": 90}
                        ]
                      }
                    }
                  },
                  {
                    "channelRenderer": {
                      "channelId": "UC123456",
                      "title": {"simpleText": "Sample Channel"},
                      "thumbnail": {
                        "thumbnails": [
                          {"url": "http://yt3.googleusercontent.com/avatar.jpg", "width": 88, "height": 88}
                        ]
                      }
                    }
                  }
                ]
              }
            }
          ]
        }
      }
    }
  }
}
''';

      final youtube = YouTube(
        httpClient: MockClient((_) async => http.Response(jsonResponse, 200)),
      );

      final videoDS = youtube.capabilities.search.videos!;
      final videoRes = await videoDS.searchVideo(
        const SearchQuery(query: 'sample'),
      );
      expect(videoRes, isA<Success<Page<VideoModel>, Exception>>());
      final videos =
          (videoRes as Success<Page<VideoModel>, Exception>).success.data;
      expect(videos, hasLength(1));
      expect(
        videos.first.thumbnailUrl,
        equals('https://yt3.googleusercontent.com/thumb.jpg'),
      );

      final creatorDS = youtube.capabilities.search.creatorProfiles!;
      final creatorRes = await creatorDS.searchCreatorProfile('sample');
      expect(creatorRes, isA<Success<Page<CreatorProfile>, Exception>>());
      final profiles =
          (creatorRes as Success<Page<CreatorProfile>, Exception>).success.data;
      expect(profiles, hasLength(1));
      expect(
        profiles.first.thumbnailUrl,
        equals('https://yt3.googleusercontent.com/avatar.jpg'),
      );

      await youtube.close();
    });
  });
}
