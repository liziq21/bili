import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:ypi/ypi.dart';

final class _CapturedResponse {
  const _CapturedResponse(this.response, this.bodyBytes);

  final http.Response response;
  final List<int> bodyBytes;
}

Future<void> main(List<String> args) async {
  final force = args.contains('--force');
  final client = http.Client();

  final testingDir = Directory('testing');
  if (!testingDir.existsSync()) {
    testingDir.createSync(recursive: true);
  }

  void saveResponse(String path, _CapturedResponse captured) {
    final file = File(path);
    if (file.existsSync() && !force) {
      print('Skipped (already exists, pass --force to overwrite): $path');
      return;
    }
    file.writeAsBytesSync(captured.bodyBytes);
    print('Saved: $path (HTTP ${captured.response.statusCode})');
  }

  bool shouldFetch(String path) => !File(path).existsSync() || force;

  void skipNote(String path) {
    print('Skipped (already exists, pass --force to overwrite): $path');
  }

  try {
    const requestTimeout = Duration(seconds: 30);

    if (args.contains('--capture-search-channel')) {
      await _captureSearchChannelFixture(client, requestTimeout, force: force);
      return;
    }

    if (args.contains('--probe-channel-lockup')) {
      await _probeChannelSearchForLockup(client, requestTimeout);
      return;
    }

    print('1. Fetching search video JSON...');
    if (!shouldFetch('testing/search_video.json')) {
      skipNote('testing/search_video.json');
    } else {
      final videoSearchResponse = await client
          .post(
            Uri.parse('https://www.youtube.com/youtubei/v1/search'),
            headers: _headers,
            body: jsonEncode({
              'context': _clientContext,
              'query': 'Flutter',
              'params': YoutubeSearchParams.encode(contentType: 1),
            }),
          )
          .timeout(requestTimeout);
      final video = _captureJson(
        videoSearchResponse,
        'search video',
        (json) => _validateSearchResponse(
          json,
          containsItem: _rendererItem('videoRenderer'),
        ),
      );
      saveResponse('testing/search_video.json', video);
    }

    print('2. Fetching search channel JSON...');
    if (!shouldFetch('testing/search_channel.json')) {
      skipNote('testing/search_channel.json');
    } else {
      final channelSearchResponse = await client
          .post(
            Uri.parse('https://www.youtube.com/youtubei/v1/search'),
            headers: _headers,
            body: jsonEncode({
              'context': _clientContext,
              'query': 'Flutter',
              'params': YoutubeSearchParams.encode(contentType: 2),
            }),
          )
          .timeout(requestTimeout);
      final channel = _captureJson(
        channelSearchResponse,
        'search channel',
        (json) => _validateSearchResponse(
          json,
          containsItem: _rendererItem('channelRenderer'),
        ),
      );
      saveResponse('testing/search_channel.json', channel);
    }

    print('3. Fetching search playlist JSON...');
    if (!shouldFetch('testing/search_playlist.json')) {
      skipNote('testing/search_playlist.json');
    } else {
      final playlistSearchResponse = await client
          .post(
            Uri.parse('https://www.youtube.com/youtubei/v1/search'),
            headers: _headers,
            body: jsonEncode({
              'context': _clientContext,
              'query': 'Flutter',
              'params': YoutubeSearchParams.encode(contentType: 3),
            }),
          )
          .timeout(requestTimeout);
      final playlist = _captureJson(
        playlistSearchResponse,
        'search playlist',
        (json) => _validateSearchResponse(
          json,
          containsItem: _containsPlaylistLockup,
        ),
      );
      saveResponse('testing/search_playlist.json', playlist);
    }

    print('4. Fetching search suggest JSON...');
    if (!shouldFetch('testing/search_suggest.json')) {
      skipNote('testing/search_suggest.json');
    } else {
      final suggestResponse = await client
          .get(
            Uri.parse(
              'https://suggestqueries.google.com/complete/search?q=Flutter&client=youtube&ds=yt',
            ),
          )
          .timeout(requestTimeout);
      final suggest = _captureJson(
        suggestResponse,
        'search suggest',
        _validateSuggestResponse,
      );
      saveResponse('testing/search_suggest.json', suggest);
    }

    // Browse + continuation are captured as a pair: the continuation token
    // comes from the same response body that is saved to browse.json. The pair
    // is therefore all-or-nothing: if either file already exists, skip both.
    // Fetching just one half would write a continuation built from a fresh
    // browse response next to a stale browse.json, leaving the two fixtures
    // describing different runs.
    final browseNeedsFetch = shouldFetch('testing/browse.json');
    final contNeedsFetch = shouldFetch('testing/browse_continuation.json');

    if (browseNeedsFetch != contNeedsFetch) {
      final existing = browseNeedsFetch
          ? 'testing/browse_continuation.json'
          : 'testing/browse.json';
      print(
        'Skipped the browse fixture pair because $existing already exists; '
        'pass --force to refresh both.',
      );
      if (!browseNeedsFetch) skipNote('testing/browse.json');
      if (!contNeedsFetch) skipNote('testing/browse_continuation.json');
    } else if (!browseNeedsFetch) {
      skipNote('testing/browse.json');
      skipNote('testing/browse_continuation.json');
    } else {
      print('5. Fetching channel browse JSON...');
      final browseResponse = await client
          .post(
            Uri.parse('https://www.youtube.com/youtubei/v1/browse'),
            headers: _headers,
            body: jsonEncode(<String, dynamic>{
              'context': _clientContext,
              'browseId': _browseChannelId,
              'params': _browseVideosParams,
            }),
          )
          .timeout(requestTimeout);
      final browse = _captureJson(
        browseResponse,
        'channel browse',
        _validateBrowseResponse,
      );
      saveResponse('testing/browse.json', browse);

      // The continuation page is a separate request carrying the token the
      // same response body hands back. Capturing it here keeps both pages on
      // the same write path, so the redaction in _captureJson applies to it
      // as well. When browse.json was just saved (or --force), the token
      // below is extracted from the freshly fetched body, matching what was
      // written to disk.
      print('6. Fetching channel browse continuation JSON...');
      final continuationToken = _continuationTokenFrom(
        jsonDecode(utf8.decode(browse.bodyBytes)),
      );
      if (continuationToken == null) {
        throw const FormatException(
          'channel browse carried no continuation token: the second page '
          'could not be captured, and testing/browse_continuation.json '
          'would keep whatever it last held',
        );
      }
      final continuationResponse = await client
          .post(
            Uri.parse('https://www.youtube.com/youtubei/v1/browse'),
            headers: _headers,
            body: jsonEncode(<String, dynamic>{
              'context': _clientContext,
              'continuation': continuationToken,
            }),
          )
          .timeout(requestTimeout);
      final continuation = _captureJson(
        continuationResponse,
        'channel browse continuation',
        (dynamic decoded) => _validateBrowseContinuationResponse(
          Map<String, dynamic>.from(decoded as Map),
        ),
      );
      saveResponse('testing/browse_continuation.json', continuation);
    }

    print('7. Fetching watch next JSON...');
    if (!shouldFetch('testing/watch_next.json')) {
      skipNote('testing/watch_next.json');
    } else {
      final nextResponse = await client
          .post(
            Uri.parse('https://www.youtube.com/youtubei/v1/next'),
            headers: _headers,
            body: jsonEncode(<String, dynamic>{
              'context': _clientContext,
              'videoId': _watchNextVideoId,
            }),
          )
          .timeout(requestTimeout);
      final next = _captureJson(
        nextResponse,
        'watch next',
        _validateNextResponse,
      );
      saveResponse('testing/watch_next.json', next);
    }

    print('7b. Fetching watch next JSON with foreign link cards...');
    if (!shouldFetch('testing/watch_next_foreign_cards.json')) {
      skipNote('testing/watch_next_foreign_cards.json');
    } else {
      final foreignCardsResponse = await client
          .post(
            Uri.parse('https://www.youtube.com/youtubei/v1/next'),
            headers: _headers,
            body: jsonEncode(<String, dynamic>{
              'context': _watchNextForeignCardsContext,
              'videoId': _watchNextForeignCardsVideoId,
            }),
          )
          .timeout(requestTimeout);
      final foreignCards = _captureJson(
        foreignCardsResponse,
        'watch next foreign link cards',
        _validateNextResponse,
      );
      saveResponse('testing/watch_next_foreign_cards.json', foreignCards);
    }

    print('8. Fetching video comments JSON...');
    if (!shouldFetch('testing/comments.json')) {
      skipNote('testing/comments.json');
    } else {
      final watchNextJson = jsonDecode(
        File('testing/watch_next.json').readAsStringSync(),
      ) as Map<String, dynamic>;
      final commentsToken = NetworkYouTubeWatchNextResponse.fromJson(
        watchNextJson,
      ).commentsContinuationToken;
      if (commentsToken == null || commentsToken.isEmpty) {
        throw const FormatException(
          'watch_next.json carried no comments continuation token',
        );
      }
      final commentsResponse = await client
          .post(
            Uri.parse('https://www.youtube.com/youtubei/v1/next'),
            headers: _headers,
            body: jsonEncode(<String, dynamic>{
              'context': _clientContext,
              'continuation': commentsToken,
            }),
          )
          .timeout(requestTimeout);
      final comments = _captureJson(
        commentsResponse,
        'video comments',
        _validateCommentsResponse,
      );
      saveResponse('testing/comments.json', comments);
    }

    print('9. Fetching video player JSON...');
    if (!shouldFetch('testing/player.json')) {
      skipNote('testing/player.json');
    } else {
      final playerResponse = await client
          .post(
            Uri.parse('https://www.youtube.com/youtubei/v1/player'),
            headers: _playerHeaders,
            body: jsonEncode(<String, dynamic>{
              'context': _playerContext,
              'videoId': _watchNextVideoId,
            }),
          )
          .timeout(requestTimeout);
      final player = _captureJson(
        playerResponse,
        'video player',
        _validatePlayerResponse,
      );
      saveResponse('testing/player.json', player);
    }

    print('10. Fetching home feed JSON...');
    if (!shouldFetch('testing/home_feed.json')) {
      skipNote('testing/home_feed.json');
    } else {
      final homeFeedResponse = await client
          .post(
            Uri.parse('https://www.youtube.com/youtubei/v1/browse'),
            headers: _headers,
            body: jsonEncode(<String, dynamic>{
              'context': _clientContext,
              'browseId': 'FEwhat_to_watch',
            }),
          )
          .timeout(requestTimeout);
      final homeFeed = _captureJson(
        homeFeedResponse,
        'home feed',
        _validateHomeFeedResponse,
      );
      saveResponse('testing/home_feed.json', homeFeed);
    }

    print('11. Fetching playlist browse JSON...');
    if (!shouldFetch('testing/browse_playlist.json')) {
      skipNote('testing/browse_playlist.json');
    } else {
      final browsePlaylistResponse = await client
          .post(
            Uri.parse('https://www.youtube.com/youtubei/v1/browse'),
            headers: _headers,
            body: jsonEncode(<String, dynamic>{
              'context': _clientContext,
              'browseId': 'VLPL4cUxeGkcC9jLYyp2Aoh6hcWuxFDX6PBJ',
            }),
          )
          .timeout(requestTimeout);
      final browsePlaylist = _captureJson(
        browsePlaylistResponse,
        'playlist browse',
        _validateBrowsePlaylistResponse,
      );
      saveResponse('testing/browse_playlist.json', browsePlaylist);
    }

    print('12. Fetching resolve_url JSON...');
    if (!shouldFetch('testing/resolve_url.json')) {
      skipNote('testing/resolve_url.json');
    } else {
      final resolveUrlResponse = await client
          .post(
            Uri.parse(
              'https://www.youtube.com/youtubei/v1/navigation/resolve_url',
            ),
            headers: _headers,
            body: jsonEncode(<String, dynamic>{
              'context': _clientContext,
              'url': 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
            }),
          )
          .timeout(requestTimeout);
      final resolveUrl = _captureJson(
        resolveUrlResponse,
        'resolve url',
        _validateResolveUrlResponse,
      );
      saveResponse('testing/resolve_url.json', resolveUrl);
    }

    print('13. Fetching live directory JSON...');
    if (!shouldFetch('testing/live_directory.json')) {
      skipNote('testing/live_directory.json');
    } else {
      final liveDirectoryResponse = await client
          .post(
            Uri.parse('https://www.youtube.com/youtubei/v1/browse'),
            headers: _headers,
            body: jsonEncode(<String, dynamic>{
              'context': _clientContext,
              'browseId': 'UC4R8DWoMoI7CAwX8_LjQHig',
            }),
          )
          .timeout(requestTimeout);
      final liveDirectory = _captureJson(
        liveDirectoryResponse,
        'live_directory',
        _validateLiveDirectoryResponse,
      );
      saveResponse('testing/live_directory.json', liveDirectory);
    }

    print('14. Fetching music search suggestions JSON...');
    if (!shouldFetch('testing/music_suggest.json')) {
      skipNote('testing/music_suggest.json');
    } else {
      final musicSuggestResponse = await client
          .post(
            Uri.parse(
              'https://music.youtube.com/youtubei/v1/music/'
              'get_search_suggestions',
            ),
            headers: _musicHeaders,
            body: jsonEncode(<String, dynamic>{
              'context': _musicContext,
              'input': 'flut',
            }),
          )
          .timeout(requestTimeout);
      final musicSuggest = _captureJson(
        musicSuggestResponse,
        'music search suggestions',
        _validateMusicSuggestResponse,
      );
      saveResponse('testing/music_suggest.json', musicSuggest);
    }

    print('14b. Fetching trending gaming JSON...');
    if (!shouldFetch('testing/trending_gaming.json')) {
      skipNote('testing/trending_gaming.json');
    } else {
      final trendingGamingResponse = await client
          .post(
            Uri.parse('https://www.youtube.com/youtubei/v1/browse'),
            headers: _headers,
            body: jsonEncode(<String, dynamic>{
              'context': _clientContext,
              'browseId': 'UCOpNcN46UbXVtpKMrmU4Abg',
              'params': 'Egh0cmVuZGluZw==',
            }),
          )
          .timeout(requestTimeout);
      final trendingGaming = _captureJson(
        trendingGamingResponse,
        'trending_gaming',
        _validateTrendingGamingResponse,
      );
      saveResponse('testing/trending_gaming.json', trendingGaming);
    }

    print('14c. Fetching trending podcasts JSON...');
    if (!shouldFetch('testing/trending_podcasts.json')) {
      skipNote('testing/trending_podcasts.json');
    } else {
      final trendingPodcastsResponse = await client
          .post(
            Uri.parse('https://www.youtube.com/youtubei/v1/browse'),
            headers: _headers,
            body: jsonEncode(<String, dynamic>{
              'context': _clientContext,
              'browseId': 'FEpodcasts_destination',
              'params': 'qgcCCAM=',
            }),
          )
          .timeout(requestTimeout);
      final trendingPodcasts = _captureJson(
        trendingPodcastsResponse,
        'trending_podcasts',
        _validateTrendingPodcastsResponse,
      );
      saveResponse('testing/trending_podcasts.json', trendingPodcasts);
    }

    print('15. Fetching music search JSON...');
    if (!shouldFetch('testing/music_search.json')) {
      skipNote('testing/music_search.json');
    } else {
      final musicSearchResponse = await client
          .post(
            Uri.parse('https://music.youtube.com/youtubei/v1/search'),
            headers: _musicHeaders,
            body: jsonEncode(<String, dynamic>{
              'context': _musicContext,
              'query': 'Taylor Swift',
            }),
          )
          .timeout(requestTimeout);
      final musicSearch = _captureJson(
        musicSearchResponse,
        'music search',
        _validateMusicSearchResponse,
      );
      saveResponse('testing/music_search.json', musicSearch);
    }

    print('All YouTube fixtures fetched and saved successfully!');
  } on HttpException catch (error) {
    stderr.writeln('Error fetching YouTube fixtures: ${error.message}');
    exitCode = 1;
  } on FormatException catch (error) {
    stderr.writeln('Error fetching YouTube fixtures: ${error.message}');
    exitCode = 1;
  } on Object catch (error) {
    stderr.writeln('Error fetching YouTube fixtures: ${error.runtimeType}');
    exitCode = 1;
  } finally {
    client.close();
  }
}

/// Channel whose `/videos` tab is captured into `testing/browse.json`.
///
/// The previous capture used `UCwXdFgeE9KYzlDUR7te5Suq`, which by 2026-10-01
/// answers HTTP 200 with an `alerts[].alertRenderer` of type `ERROR`. The
/// validator below rejected it only after the fact, so the failure had already
/// been written to disk by then.
const _browseChannelId = 'UCuAXFkgsw1L7xaCfnd5JJOw';

/// `params` that selects the Videos tab, whose content is a `richGridRenderer`.
const _browseVideosParams = 'EgZ2aWRlb3PyBgQKAjoA';

/// Sample video ID captured into `testing/watch_next.json`.
const _watchNextVideoId = 'dQw4w9WgXcQ';

/// Video whose description body mixes in link-preview cards for other videos
/// (`testing/watch_next_foreign_cards.json`).
const _watchNextForeignCardsVideoId = 'jNQXAC9IVRw';

/// Rejects a browse capture the DTO cannot parse.
///
/// Two shapes pass a naive "is `contents` an object" check and must not be
/// saved: a missing channel answers HTTP 200 with an `ERROR` alert and no
/// content, and a channel that no longer uses the rich grid has no video
/// entries at all.
void _validateBrowseResponse(dynamic json) {
  if (json is! Map<String, dynamic>) {
    throw const FormatException('InnerTube browse response is not an object');
  }
  for (final rawAlert in (json['alerts'] as List? ?? const [])) {
    if (rawAlert is! Map) continue;
    final alert = rawAlert['alertRenderer'];
    if (alert is! Map) continue;
    final type = alert['type'];
    if (type is String && type.isNotEmpty && type != 'OK') {
      throw FormatException(
        'InnerTube browse returned alert type "$type": '
        '${alert['text']}',
      );
    }
  }
  // Count what the parser will actually return, not what the grid holds. A
  // grid of unknown renderers, or one holding only a continuation entry, is
  // non-empty on the wire yet yields no items, so counting raw objects would
  // admit a capture the parser reads as an empty channel.
  final items = NetworkYouTubeBrowseResponse.fromJson(json).items;
  if (items.isEmpty) {
    throw const FormatException(
      'InnerTube browse yields no video items: the capture would record a '
      'channel the parser reads as empty',
    );
  }
}

void _validateHomeFeedResponse(dynamic json) {
  if (json is! Map<String, dynamic>) {
    throw const FormatException(
      'InnerTube home feed response is not an object',
    );
  }
  for (final rawAlert in (json['alerts'] as List? ?? const [])) {
    if (rawAlert is! Map) continue;
    final alert = rawAlert['alertRenderer'];
    if (alert is! Map) continue;
    final type = alert['type'];
    if (type is String && type.isNotEmpty && type != 'OK') {
      throw FormatException(
        'InnerTube home feed returned alert type "$type": '
        '${alert['text']}',
      );
    }
  }
  final contents = json['contents'];
  if (contents is! Map<String, dynamic>) {
    throw const FormatException('InnerTube home feed response has no contents');
  }
}

void _validateBrowsePlaylistResponse(dynamic json) {
  if (json is! Map<String, dynamic>) {
    throw const FormatException(
      'InnerTube playlist browse response is not an object',
    );
  }
  final items = NetworkYouTubePlaylistBrowseResponse.fromJson(json).items;
  if (items.isEmpty) {
    throw const FormatException(
      'InnerTube playlist browse yields no video items',
    );
  }
}

/// Reads the continuation token out of a channel browse response.
String? _continuationTokenFrom(Map<String, dynamic> json) {
  final tabs = json['contents'] is Map
      ? (json['contents']
            as Map<String, dynamic>)['twoColumnBrowseResultsRenderer']
      : null;
  final tabList = tabs is Map ? tabs['tabs'] : null;
  if (tabList is List) {
    for (final rawTab in tabList) {
      if (rawTab is! Map) continue;
      final content = rawTab['tabRenderer'] is Map
          ? (rawTab as Map<String, dynamic>)['tabRenderer']['content']
          : null;
      if (content is! Map) continue;
      final grid = content['richGridRenderer'];
      if (grid is! Map) continue;
      final token = _continuationTokenIn(
        grid as Map<String, dynamic>,
        'contents',
      );
      if (token != null) return token;
    }
  }
  for (final action in json['onResponseReceivedActions'] ?? const <Object>[]) {
    if (action is! Map) continue;
    final append = action['appendContinuationItemsAction'];
    if (append is! Map) continue;
    final token = _continuationTokenIn(
      append as Map<String, dynamic>,
      'continuationItems',
    );
    if (token != null) return token;
  }
  return null;
}

/// Finds the token among a page's items. A rich grid lists them under
/// `contents`; a continuation page carries them under `continuationItems`.
/// The command sits below `continuationEndpoint`, one level under the
/// renderer, which is where the measured responses put it.
String? _continuationTokenIn(Map<String, dynamic> node, String itemsKey) {
  final contents = node[itemsKey];
  if (contents is! List) return null;
  for (final rawItem in contents) {
    if (rawItem is! Map) continue;
    final renderer = rawItem['continuationItemRenderer'];
    if (renderer is! Map) continue;
    final endpoint = (renderer as Map<String, dynamic>)['continuationEndpoint'];
    if (endpoint is! Map) continue;
    final token =
        (endpoint as Map<String, dynamic>)['continuationCommand']?['token'];
    if (token is String) return token;
  }
  return null;
}

/// Rejects a continuation page the parser would read as empty, using the same
/// DTO the channel fixture is checked against.
void _validateBrowseContinuationResponse(Map<String, dynamic> json) {
  final items = NetworkYouTubeBrowseResponse.fromJson(json).items;
  if (items.isEmpty) {
    throw const FormatException(
      'InnerTube browse continuation yields no video items: the capture would '
      'record a page the parser reads as empty',
    );
  }
}

const _headers = <String, String>{
  'Content-Type': 'application/json',
  'User-Agent':
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/116.0.0.0 Safari/537.36',
  'X-YouTube-Client-Name': '1',
  'X-YouTube-Client-Version': '2.20230818.00.00',
};

const _clientContext = <String, dynamic>{
  'client': {
    'clientName': 'WEB',
    'clientVersion': '2.20230818.00.00',
    'hl': 'zh-CN',
    'gl': 'US',
  },
};

/// Context for `watch_next_foreign_cards.json`, captured with `hl=en`.
/// Reusing `_clientContext` (`hl=zh-CN`) would overwrite that regression
/// fixture with a different body on a forced recapture.
const _watchNextForeignCardsContext = <String, dynamic>{
  'client': {
    'clientName': 'WEB',
    'clientVersion': '2.20230818.00.00',
    'hl': 'en',
    'gl': 'US',
  },
};

const _playerHeaders = <String, String>{
  'Content-Type': 'application/json',
  'User-Agent':
      'com.google.ios.youtube/20.10.4 (iPhone16,2; U; CPU iOS 18_3_2 '
      'like Mac OS X;)',
  'X-YouTube-Client-Name': '5',
  'X-YouTube-Client-Version': '20.10.4',
};

/// The WEB client no longer returns direct stream URLs: adaptive formats carry
/// only SABR metadata. The IOS client returns `url` values and an HLS
/// manifest, so the player fixture is captured with it.
const _playerContext = <String, dynamic>{
  'client': {
    'clientName': 'IOS',
    'clientVersion': '20.10.4',
    'deviceMake': 'Apple',
    'deviceModel': 'iPhone16,2',
    'osName': 'iPhone',
    'osVersion': '18.3.2.22D82',
    'hl': 'zh-CN',
    'gl': 'US',
  },
};

const _musicHeaders = <String, String>{
  'Content-Type': 'application/json',
  'User-Agent':
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/116.0.0.0 Safari/537.36',
  'X-YouTube-Client-Name': '67',
  'X-YouTube-Client-Version': '1.20230818.01.00',
};

const _musicContext = <String, dynamic>{
  'client': {
    'clientName': 'WEB_REMIX',
    'clientVersion': '1.20230818.01.00',
    'hl': 'zh-CN',
    'gl': 'US',
  },
};

void _validateResolveUrlResponse(dynamic json) {
  if (json is! Map<String, dynamic>) {
    throw const FormatException('resolve_url response is not an object');
  }
  final response = NetworkYouTubeResolveUrlResponse.fromJson(json);
  if (response.videoId != 'dQw4w9WgXcQ') {
    throw const FormatException(
      'resolve_url did not resolve the watch URL to its videoId',
    );
  }
}

void _validateLiveDirectoryResponse(dynamic json) {
  if (json is! Map<String, dynamic>) {
    throw const FormatException('live directory response is not an object');
  }
  final response = NetworkYouTubeLiveDirectoryResponse.fromJson(json);
  if (response.videos.isEmpty) {
    throw const FormatException('live directory response yields no videos');
  }
}

void _validateTrendingGamingResponse(dynamic json) {
  if (json is! Map<String, dynamic>) {
    throw const FormatException('trending gaming response is not an object');
  }
  final response = NetworkYouTubeTrendingGamingResponse.fromJson(json);
  if (response.videos.isEmpty) {
    throw const FormatException('trending gaming response yields no videos');
  }
}

void _validateTrendingPodcastsResponse(dynamic json) {
  if (json is! Map<String, dynamic>) {
    throw const FormatException('trending podcasts response is not an object');
  }
  final response = NetworkYouTubeTrendingPodcastsResponse.fromJson(json);
  if (response.videos.isEmpty) {
    throw const FormatException('trending podcasts response yields no videos');
  }
}

void _validateMusicSuggestResponse(dynamic json) {
  if (json is! Map<String, dynamic>) {
    throw const FormatException('music suggest response is not an object');
  }
  final response = NetworkYouTubeMusicSearchSuggestions.fromJson(
    json,
    query: 'flut',
  );
  if (response.suggestions.isEmpty) {
    throw const FormatException('music suggest response yields no suggestions');
  }
}

void _validateMusicSearchResponse(dynamic json) {
  if (json is! Map<String, dynamic>) {
    throw const FormatException('music search response is not an object');
  }
  final response = NetworkYouTubeMusicSearchResponse.fromJson(json);
  if (response.items.isEmpty) {
    throw const FormatException('music search response yields no items');
  }
}

_CapturedResponse _captureJson(
  http.Response response,
  String label,
  void Function(dynamic) validate,
) {
  if (response.statusCode < 200 || response.statusCode >= 300) {
    throw HttpException('HTTP ${response.statusCode}');
  }

  final dynamic decoded;
  try {
    decoded = _decodeBody(response.body);
  } on FormatException {
    throw FormatException('$label returned invalid JSON');
  }
  validate(decoded);
  final redacted = _redactTrackingFields(decoded);
  final prefix = response.body.startsWith('window.google.ac.h(')
      ? 'window.google.ac.h('
      : '';
  final suffix = prefix.isEmpty ? '' : ')';
  return _CapturedResponse(
    response,
    utf8.encode('$prefix${jsonEncode(redacted)}$suffix'),
  );
}

const _prohibitedFixtureFields = {
  'trackingParams',
  'clickTrackingParams',
  'visitorData',
  'serviceTrackingParams',
  'trackingParam',
};

dynamic _redactTrackingFields(dynamic value) {
  if (value is Map) {
    return <String, dynamic>{
      for (final entry in value.entries)
        if (!_prohibitedFixtureFields.contains(entry.key))
          entry.key as String: _redactTrackingFields(entry.value),
    };
  }
  if (value is List) {
    return value.map(_redactTrackingFields).toList();
  }
  return value;
}

dynamic _decodeBody(String body) {
  var jsonText = body;
  if (jsonText.startsWith('window.google.ac.h(')) {
    if (!jsonText.endsWith(')')) {
      throw const FormatException('Google suggest response is not closed');
    }
    jsonText = jsonText
        .substring('window.google.ac.h('.length, jsonText.length - 1)
        .trim();
  }
  return jsonDecode(jsonText);
}

void _validateSearchResponse(
  dynamic json, {
  required bool Function(Map<String, dynamic> item) containsItem,
}) {
  if (json is! Map<String, dynamic>) {
    throw const FormatException('InnerTube search response is not an object');
  }
  final contents = json['contents'];
  if (contents is! Map<String, dynamic>) {
    throw const FormatException('InnerTube search response has no contents');
  }
  final twoColumn = contents['twoColumnSearchResultsRenderer'];
  if (twoColumn is! Map<String, dynamic>) {
    throw const FormatException(
      'InnerTube search response has no twoColumnSearchResultsRenderer',
    );
  }
  final primaryContents = twoColumn['primaryContents'];
  if (primaryContents is! Map<String, dynamic>) {
    throw const FormatException(
      'InnerTube search response has no primary contents',
    );
  }
  final sectionList = primaryContents['sectionListRenderer'];
  if (sectionList is! Map<String, dynamic>) {
    throw const FormatException(
      'InnerTube search response has no sectionListRenderer',
    );
  }
  final sections = sectionList['contents'];
  if (sections is! List || sections.isEmpty) {
    throw const FormatException(
      'InnerTube search response has no result sections',
    );
  }
  if (!_itemSectionsContain(sections, containsItem)) {
    throw const FormatException(
      'InnerTube search response has no item matching the expected shape',
    );
  }
}

/// Probes the live search endpoint without writing a fixture.
///
/// `searchChannels` uses content type 2, while the playlist lockups described
/// in the playlist search use content type 3. Keeping both requests in the probe makes the
/// reachability result explicit instead of confusing a playlist-search
/// response with a channel-search response.
Future<void> _probeChannelSearchForLockup(
  http.Client client,
  Duration timeout,
) async {
  const probes = <String, int>{
    'channel search (contentType=2)': 2,
    'playlist search (contentType=3)': 3,
  };

  for (final entry in probes.entries) {
    final response = await client
        .post(
          Uri.parse('https://www.youtube.com/youtubei/v1/search'),
          headers: _headers,
          body: jsonEncode({
            'context': _clientContext,
            'query': 'Flutter',
            'params': YoutubeSearchParams.encode(contentType: entry.value),
          }),
        )
        .timeout(timeout);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw HttpException('${entry.key} returned HTTP ${response.statusCode}');
    }

    final decoded = _decodeBody(response.body);
    print(
      '${entry.key}: HTTP ${response.statusCode}; '
      'channelRenderer=${_countKey(decoded, 'channelRenderer')}; '
      'lockupViewModel=${_countKey(decoded, 'lockupViewModel')}; '
      'playlistLockup=${_countPlaylistLockups(decoded)}',
    );
  }
}

Future<void> _captureSearchChannelFixture(
  http.Client client,
  Duration timeout, {
  required bool force,
}) async {
  const path = 'testing/search_channel.json';
  final file = File(path);
  if (file.existsSync() && !force) {
    print('Skipped (already exists, pass --force to overwrite): $path');
    return;
  }

  final response = await client
      .post(
        Uri.parse('https://www.youtube.com/youtubei/v1/search'),
        headers: _headers,
        body: jsonEncode({
          'context': _clientContext,
          'query': 'Flutter',
          'params': YoutubeSearchParams.encode(contentType: 2),
        }),
      )
      .timeout(timeout);
  final captured = _captureJson(
    response,
    'search channel',
    (json) => _validateSearchResponse(
      json,
      containsItem: _rendererItem('channelRenderer'),
    ),
  );
  file.writeAsBytesSync(captured.bodyBytes);
  print('Saved: $path (HTTP ${captured.response.statusCode})');
}

int _countKey(Object? value, String key) {
  if (value is Map) {
    return value.entries.fold<int>(
      value.containsKey(key) ? 1 : 0,
      (count, entry) => count + _countKey(entry.value, key),
    );
  }
  if (value is List) {
    return value.fold<int>(0, (count, item) => count + _countKey(item, key));
  }
  return 0;
}

int _countPlaylistLockups(Object? value) {
  if (value is Map) {
    final lockup = value['lockupViewModel'];
    final ownCount =
        lockup is Map &&
            (lockup['contentId'] as Object?) is String &&
            (lockup['contentId'] as String).startsWith('PL')
        ? 1
        : 0;
    return value.entries.fold<int>(
      ownCount,
      (count, entry) => count + _countPlaylistLockups(entry.value),
    );
  }
  if (value is List) {
    return value.fold<int>(
      0,
      (count, item) => count + _countPlaylistLockups(item),
    );
  }
  return 0;
}

bool Function(Map<String, dynamic> item) _rendererItem(String renderer) {
  return (item) => item[renderer] is Map;
}

/// Playlist results arrive as `lockupViewModel` with a `PL`-prefixed
/// [contentId], not as `playlistRenderer` (verified against the live
/// InnerTube WEB endpoint on 2026-09-30: 0 occurrences of `playlistRenderer`).
bool _containsPlaylistLockup(Map<String, dynamic> item) {
  final lockup = item['lockupViewModel'];
  if (lockup is! Map) {
    return false;
  }
  final contentId = lockup['contentId'];
  return contentId is String && contentId.startsWith('PL');
}

bool _itemSectionsContain(
  dynamic sections,
  bool Function(Map<String, dynamic> item) containsItem,
) {
  if (sections is! Iterable) {
    return false;
  }
  return sections.any((section) {
    if (section is! Map) {
      return false;
    }
    final itemSection = section['itemSectionRenderer'];
    if (itemSection is! Map) {
      return false;
    }
    final items = itemSection['contents'];
    if (items is! Iterable) {
      return false;
    }
    return items.any((item) => item is Map && containsItem(item.cast()));
  });
}

/// Rejects a watch-next capture the DTO cannot turn into a usable detail.
///
/// 只查结构形状挡不住两类响应：① YouTube 对失效/受限视频返回 HTTP 200 且
/// `results.results.contents` 非空，但里面全是无关 renderer、没有
/// `videoPrimaryInfoRenderer`；② `alerts` 里带 `ERROR` 的告警块。两者都会
/// 通过纯结构检查被写进 fixture，之后 `from_json_test.dart` 读出全 null 的
/// 标题与作者才对上——但那是错误响应，不该成为基线。
///
/// 判据直接用解析器的输出：`title` 与 `owner` 都必须非空，它们正是
/// `videoPrimaryInfoRenderer` / `videoSecondaryInfoRenderer` 唯一能贡献的
/// 两个业务字段。这比逐个 renderer 名字硬编码更贴近「fixture 要能被 DTO
/// 解析出真实内容」这个目的。
void _validateNextResponse(dynamic json) {
  if (json is! Map<String, dynamic>) {
    throw const FormatException('InnerTube next response is not an object');
  }
  final alerts = json['alerts'];
  if (alerts is List && alerts.isNotEmpty) {
    throw const FormatException(
      'InnerTube next response carries alerts, which means YouTube refused '
      'the request; an error response must not become a fixture',
    );
  }
  final parsed = NetworkYouTubeWatchNextResponse.fromJson(json);
  if (parsed.title == null || parsed.title!.isEmpty) {
    throw const FormatException(
      'InnerTube next response has no videoPrimaryInfoRenderer title',
    );
  }
  if (parsed.owner == null) {
    throw const FormatException(
      'InnerTube next response has no videoSecondaryInfoRenderer owner',
    );
  }
}

void _validateCommentsResponse(dynamic json) {
  if (json is! Map<String, dynamic>) {
    throw const FormatException('InnerTube comments response is not an object');
  }
  final items = NetworkYouTubeCommentsResponse.fromJson(json).items;
  if (items.isEmpty) {
    throw const FormatException(
      'InnerTube comments response yields no comment items',
    );
  }
}

void _validatePlayerResponse(dynamic json) {
  if (json is! Map<String, dynamic>) {
    throw const FormatException('InnerTube player response is not an object');
  }
  final playabilityStatus = json['playabilityStatus'];
  if (playabilityStatus is! Map || playabilityStatus['status'] != 'OK') {
    throw FormatException(
      'InnerTube player response is not playable: '
      '${playabilityStatus is Map ? playabilityStatus['status'] : null}',
    );
  }
  if (json['streamingData'] is! Map) {
    throw const FormatException(
      'InnerTube player response has no streamingData',
    );
  }
  final videoDetails = json['videoDetails'];
  if (videoDetails is! Map<String, dynamic>) {
    throw const FormatException(
      'InnerTube player response has no videoDetails',
    );
  }
  final title = videoDetails['title'];
  if (title is! String || title.isEmpty) {
    throw const FormatException(
      'InnerTube player response videoDetails missing title',
    );
  }
  final streamingData = json['streamingData'] as Map;
  final adaptiveFormats = streamingData['adaptiveFormats'];
  final hasDirectUrl =
      adaptiveFormats is List &&
      adaptiveFormats.any(
        (format) =>
            format is Map &&
            format['url'] is String &&
            (format['url'] as String).isNotEmpty,
      );
  final hlsManifestUrl = streamingData['hlsManifestUrl'];
  if (!hasDirectUrl && (hlsManifestUrl is! String || hlsManifestUrl.isEmpty)) {
    throw const FormatException(
      'InnerTube player response has no directly playable adaptive format '
      'or HLS manifest; the WEB client now returns SABR-only formats',
    );
  }
}

void _validateSuggestResponse(dynamic json) {
  if (json is! List || json.length < 2 || json[1] is! List) {
    throw const FormatException('Google suggest response has an invalid shape');
  }
  final suggestions = json[1] as List;
  if (suggestions.isEmpty) {
    throw const FormatException('Google suggest response has no suggestions');
  }
  if (suggestions.any((item) {
    if (item is! List || item.isEmpty) {
      return true;
    }
    final text = item[0];
    return text is! String || text.isEmpty;
  })) {
    throw const FormatException(
      'Google suggest response has an invalid suggestion',
    );
  }
}
