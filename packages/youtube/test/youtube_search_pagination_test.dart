import 'dart:async';
import 'dart:convert';

import 'package:data/data.dart';
import 'package:http/testing.dart';
import 'package:model/model.dart';
import 'package:test/test.dart';
import 'package:youtube/youtube.dart';

import 'support/test_helpers.dart';

void main() {
  group('YouTube video search pagination', () {
    test(
      'requests the next page with the token the previous page returned',
      () async {
        final continuations = <String?>[];
        final youtube = YouTube(
          httpClient: MockClient((request) async {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            continuations.add(body['continuation'] as String?);
            return switch (continuations.length) {
              1 => jsonResponseFromObject(
                searchResultsEnvelope(
                  nextToken: 'PAGE_2',
                  videoId: 'firstVideo',
                ),
              ),
              2 => jsonResponseFromObject(
                searchResultsEnvelope(videoId: 'secondVideo'),
              ),
              _ => jsonResponseFromObject(searchResultsEnvelope()),
            };
          }),
        );

        final source = youtube.capabilities.search.videos!;
        final first = await source.searchVideo(
          const SearchQuery(query: 'flutter'),
        );
        final second = await source.searchVideo(
          const SearchQuery(query: 'flutter', pageKey: 2),
        );
        final exhausted = await source.searchVideo(
          const SearchQuery(query: 'flutter', pageKey: 3),
        );

        expect(
          (first as Success<Page<VideoModel>, Exception>)
              .success
              .data
              .single
              .id,
          'firstVideo',
        );
        expect(
          (second as Success<Page<VideoModel>, Exception>)
              .success
              .data
              .single
              .id,
          'secondVideo',
        );
        // The third call has no token of its own: it reports the broken chain
        // instead of asking for the first page again.
        expect(
          (exhausted as Error<Page<VideoModel>, Exception>).error,
          isA<PaginationChainBrokenFailure>(),
        );
        expect(continuations, [null, 'PAGE_2']);

        await youtube.close();
      },
    );

    test('does not reuse another source instance\'s token', () async {
      final firstInstance = YouTube(
        httpClient: MockClient(
          (_) async => jsonResponseFromObject(
            searchResultsEnvelope(nextToken: 'FIRST_INSTANCE_PAGE_2'),
          ),
        ),
      );
      await firstInstance.capabilities.search.videos!.searchVideo(
        const SearchQuery(query: 'flutter'),
      );

      var requests = 0;
      final secondInstance = YouTube(
        httpClient: MockClient((_) async {
          requests++;
          return jsonResponseFromObject(searchResultsEnvelope());
        }),
      );
      final page = await secondInstance.capabilities.search.videos!.searchVideo(
        const SearchQuery(query: 'flutter', pageKey: 2),
      );

      // Another instance's token is not usable, so this page reports the
      // missing token rather than quietly querying the first page again.
      expect(requests, 0);
      expect(
        (page as Error<Page<VideoModel>, Exception>).error,
        isA<PaginationChainBrokenFailure>(),
      );

      await firstInstance.close();
      await secondInstance.close();
    });

    test('keeps one token chain per sort and filter selection', () async {
      final continuations = <String?>[];
      final youtube = YouTube(
        httpClient: MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          continuations.add(body['continuation'] as String?);
          return switch (continuations.length) {
            1 => jsonResponseFromObject(
              searchResultsEnvelope(nextToken: 'RELEVANCE_PAGE_2'),
            ),
            2 => jsonResponseFromObject(
              searchResultsEnvelope(nextToken: 'VIEW_COUNT_PAGE_2'),
            ),
            _ => jsonResponseFromObject(searchResultsEnvelope()),
          };
        }),
      );

      final source = youtube.capabilities.search.videos!;
      await source.searchVideo(const SearchQuery(query: 'flutter'));
      await source.searchVideo(
        const SearchQuery(
          query: 'flutter',
          sortOption: YoutubeSearchSort.viewCount,
        ),
      );
      await source.searchVideo(const SearchQuery(query: 'flutter', pageKey: 2));

      expect(continuations, [null, null, 'RELEVANCE_PAGE_2']);

      await youtube.close();
    });

    test('a refetched page drops the tokens it had left behind', () async {
      final continuations = <String?>[];
      final youtube = YouTube(
        httpClient: MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          continuations.add(body['continuation'] as String?);
          return switch (continuations.length) {
            1 => jsonResponseFromObject(
              searchResultsEnvelope(nextToken: 'PAGE_2'),
            ),
            2 => jsonResponseFromObject(
              searchResultsEnvelope(nextToken: 'PAGE_3'),
            ),
            _ => jsonResponseFromObject(searchResultsEnvelope()),
          };
        }),
      );

      final source = youtube.capabilities.search.videos!;
      await source.searchVideo(const SearchQuery(query: 'flutter'));
      await source.searchVideo(const SearchQuery(query: 'flutter', pageKey: 2));
      // Refreshing page one starts a new chain with no next page, so the tokens
      // the previous chain left for page two and later must not be reachable.
      await source.searchVideo(const SearchQuery(query: 'flutter'));
      final refetched = await source.searchVideo(
        const SearchQuery(query: 'flutter', pageKey: 2),
      );

      expect(
        (refetched as Error<Page<VideoModel>, Exception>).error,
        isA<PaginationChainBrokenFailure>(),
      );
      expect(continuations, [null, 'PAGE_2', null]);

      await youtube.close();
    });

    test('a stale first page cannot replace the refreshed chain', () async {
      final continuations = <String?>[];
      final releaseStale = Completer<void>();
      var pageOneCalls = 0;
      final youtube = YouTube(
        httpClient: MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final continuation = body['continuation'] as String?;
          continuations.add(continuation);
          if (continuation != null) {
            return jsonResponseFromObject(
              searchResultsEnvelope(videoId: 'secondVideo'),
            );
          }
          pageOneCalls++;
          if (pageOneCalls == 1) {
            await releaseStale.future;
            return jsonResponseFromObject(
              searchResultsEnvelope(
                nextToken: 'STALE_2',
                videoId: 'firstVideo',
              ),
            );
          }
          return jsonResponseFromObject(
            searchResultsEnvelope(nextToken: 'FRESH_2', videoId: 'firstVideo'),
          );
        }),
      );

      final source = youtube.capabilities.search.videos!;
      final stale = source.searchVideo(const SearchQuery(query: 'flutter'));
      await source.searchVideo(const SearchQuery(query: 'flutter'));
      releaseStale.complete();
      await stale;

      await source.searchVideo(const SearchQuery(query: 'flutter', pageKey: 2));

      expect(
        continuations.last,
        'FRESH_2',
        reason:
            'the chain replaced by the refresh must win over the stale '
            'response that arrived later',
      );

      await youtube.close();
    });

    test('rejects a non-positive page key', () async {
      var requests = 0;
      final youtube = YouTube(
        httpClient: MockClient((_) async {
          requests++;
          return jsonResponseFromObject(
            searchResultsEnvelope(nextToken: 'UNUSED'),
          );
        }),
      );

      final result = await youtube.capabilities.search.videos!.searchVideo(
        const SearchQuery(query: 'flutter', pageKey: 0),
      );

      expect(result, isA<Error<Page<VideoModel>, Exception>>());
      expect(requests, 0);

      await youtube.close();
    });

    test('keeps one token chain per keyword', () async {
      final continuations = <String?>[];
      final youtube = YouTube(
        httpClient: MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          continuations.add(body['continuation'] as String?);
          return switch (continuations.length) {
            1 => jsonResponseFromObject(
              searchResultsEnvelope(nextToken: 'FLUTTER_PAGE_2'),
            ),
            2 => jsonResponseFromObject(
              searchResultsEnvelope(nextToken: 'DART_PAGE_2'),
            ),
            _ => jsonResponseFromObject(searchResultsEnvelope()),
          };
        }),
      );

      final source = youtube.capabilities.search.videos!;
      await source.searchVideo(const SearchQuery(query: 'flutter'));
      await source.searchVideo(const SearchQuery(query: 'dart'));
      // 两个关键词各有自己的链：第 2 页只能接自己关键词首屏的令牌。
      await source.searchVideo(const SearchQuery(query: 'flutter', pageKey: 2));
      await source.searchVideo(const SearchQuery(query: 'dart', pageKey: 2));

      expect(continuations, [null, null, 'FLUTTER_PAGE_2', 'DART_PAGE_2']);

      await youtube.close();
    });

    test('never shares a token with the creator search type', () async {
      final requests = <String?>[];
      final youtube = YouTube(
        httpClient: MockClient((request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          requests.add(body['continuation'] as String?);
          return jsonResponseFromObject(
            searchResultsEnvelope(nextToken: 'VIDEO_PAGE_2'),
          );
        }),
      );

      await youtube.capabilities.search.videos!.searchVideo(
        const SearchQuery(query: 'flutter'),
      );
      expect(requests, [null]);

      // 视频搜索的令牌属于视频搜索链：创作者搜索的第 2 页既不能取用它，也
      // 不能省略令牌再查一次首屏。
      final creator = await youtube.capabilities.search.creatorProfiles!
          .searchCreatorProfile('flutter', pageKey: 2);

      expect(
        (creator as Error<Page<CreatorProfile>, Exception>).error,
        isA<PaginationChainBrokenFailure>(),
      );
      expect(requests, [null]);

      await youtube.close();
    });
  });

  group('YouTube creator search pagination', () {
    test(
      'requests the next page with the token the previous page returned',
      () async {
        final continuations = <String?>[];
        final youtube = YouTube(
          httpClient: MockClient((request) async {
            final body = jsonDecode(request.body) as Map<String, dynamic>;
            continuations.add(body['continuation'] as String?);
            return switch (continuations.length) {
              1 => jsonResponseFromObject(
                searchResultsEnvelope(nextToken: 'PAGE_2'),
              ),
              _ => jsonResponseFromObject(searchResultsEnvelope()),
            };
          }),
        );

        final source = youtube.capabilities.search.creatorProfiles!;
        final first = await source.searchCreatorProfile('flutter');
        final second = await source.searchCreatorProfile('flutter', pageKey: 2);

        expect(
          (first as Success<Page<CreatorProfile>, Exception>)
              .success
              .totalPages,
          2,
        );
        expect(
          (second as Success<Page<CreatorProfile>, Exception>).success.data,
          isEmpty,
        );
        expect(continuations, [null, 'PAGE_2']);

        await youtube.close();
      },
    );

    test('does not reuse another source instance\'s token', () async {
      final firstInstance = YouTube(
        httpClient: MockClient(
          (_) async => jsonResponseFromObject(
            searchResultsEnvelope(nextToken: 'FIRST_INSTANCE_PAGE_2'),
          ),
        ),
      );
      await firstInstance.capabilities.search.creatorProfiles!
          .searchCreatorProfile('flutter');

      var requests = 0;
      final secondInstance = YouTube(
        httpClient: MockClient((_) async {
          requests++;
          return jsonResponseFromObject(searchResultsEnvelope());
        }),
      );
      final page = await secondInstance.capabilities.search.creatorProfiles!
          .searchCreatorProfile('flutter', pageKey: 2);

      // Another instance's token is not usable, so this page reports the
      // missing token rather than quietly querying the first page again.
      expect(requests, 0);
      expect(
        (page as Error<Page<CreatorProfile>, Exception>).error,
        isA<PaginationChainBrokenFailure>(),
      );

      await firstInstance.close();
      await secondInstance.close();
    });

    test('rejects a non-positive page key', () async {
      var requests = 0;
      final youtube = YouTube(
        httpClient: MockClient((_) async {
          requests++;
          return jsonResponseFromObject(
            searchResultsEnvelope(nextToken: 'UNUSED'),
          );
        }),
      );

      final result = await youtube.capabilities.search.creatorProfiles!
          .searchCreatorProfile('flutter', pageKey: 0);

      expect(result, isA<Error<Page<CreatorProfile>, Exception>>());
      expect(requests, 0);

      await youtube.close();
    });
  });
}
