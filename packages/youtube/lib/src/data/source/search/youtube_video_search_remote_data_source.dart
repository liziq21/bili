import 'dart:async';

import 'package:data/data.dart';
import 'package:model/model.dart';
import 'package:ypi/ypi.dart';

import '../../../search/search_filter.dart';
import '../../../search/sort.dart';
import '../../../youtube_utils.dart';
import '../youtube_remote_data_source.dart';
import 'youtube_network_search_mapper.dart';

/// One page's continuation token, keyed by the full query it belongs to.
typedef _ContinuationKey = ({String query, String params, int page});

final class YouTubeVideoSearchRemoteDataSource(
  final YoutubeService _youtubeService,
) extends VideoSearchRemoteDataSource with YouTubeRemoteDataSource {
  static final RegExp _controlChars = RegExp(r'[\x00-\x1F\x7F]');

  @override
  List<FilterGroup> get filters => const [
    YoutubeUploadDateFilterGroup(),
    YoutubeDurationFilterGroup(),
    YoutubeFeatureFilterGroup(),
  ];

  @override
  List<SortOption> get sortOptions => YoutubeSearchSort.values;

  /// 每页续页令牌按「关键词 + 排序/筛选参数 + 页码」归属，且只存在于本实例。
  ///
  /// 只按关键词和页码做键时，同一关键词换了排序或筛选仍会命中上一条分页链的
  /// 令牌；做成静态表时，另一个来源实例（另一路由作用域或另一个测试）也会
  /// 取到这里的令牌。两者都会让第 N 页请求带上不属于它的续页位置。
  final Map<_ContinuationKey, String> _continuationTokens = {};

  /// 每个「关键词 + 参数」当前分页链的序号：首屏刷新时推进。晚到的旧响应
  /// 序号已变，不能再写回令牌，否则会把已作废的链接回新链。
  final Map<({String query, String params}), int> _chainEpochs = {};

  @override
  Future<Result<Page<VideoModel>, Exception>> searchVideo(
    SearchQuery searchQuery,
  ) async {
    try {
      final targetPage = searchQuery.pageKey;
      if (targetPage < 1) {
        return Result.error(Exception('pageKey must be positive'));
      }
      final query = searchQuery.query.replaceAll(_controlChars, '').trim();
      if (query.isEmpty) {
        return Result.success(
          Page<VideoModel>(
            number: targetPage,
            totalPages: targetPage,
            data: const [],
          ),
        );
      }

      int? sort;
      if (searchQuery.sortOption case final YoutubeSearchSort s) {
        sort = s.sortValue;
      }

      int? uploadDate;
      int? duration;
      final features = <int>{};

      for (final filter in searchQuery.filters) {
        switch (filter) {
          case SingleFilterGroup(key: 'upload_date', :final selection):
            uploadDate = youtubeFilterOptionFrom(
              selection,
              YoutubeUploadDateFilterOption.values,
            )?.paramValue;
          case SingleFilterGroup(key: 'duration', :final selection):
            duration = youtubeFilterOptionFrom(
              selection,
              YoutubeDurationFilterOption.values,
            )?.paramValue;
          case MultiFilterGroup(key: 'feature', :final selections):
            for (final selection in selections) {
              final feature = youtubeFilterOptionFrom(
                selection,
                YoutubeFeatureFilterOption.values,
              );
              if (feature != null) {
                features.add(feature.paramValue);
              }
            }
          default:
            break;
        }
      }

      final searchParams = (
        sort: sort,
        uploadDate: uploadDate,
        duration: duration,
        features: features,
      );

      final params = searchParams.encode();
      final chainKey = (query: query, params: params);
      final int requestEpoch;
      final String? continuation;
      if (targetPage > 1) {
        requestEpoch = _chainEpochs[chainKey] ?? 0;
        continuation =
            _continuationTokens[(
              query: query,
              params: params,
              page: targetPage - 1,
            )];
        if (continuation == null || continuation.isEmpty) {
          // 缺少本页的续页令牌：这条分页链已不可达（换了排序/筛选、刷新替换，
          // 或换了来源实例）。省略令牌请求会退回首屏，把第一页当成第 N 页。
          return Result.error(
            PaginationChainBrokenFailure(
              resource: 'youtube.video-search',
              page: targetPage,
            ),
          );
        }
      } else {
        // 新首屏替换同一查询参数的旧链：先推进序号并清掉旧令牌，再发请求。
        requestEpoch = (_chainEpochs[chainKey] ?? 0) + 1;
        _chainEpochs[chainKey] = requestEpoch;
        _continuationTokens.removeWhere(
          (key, _) => key.query == query && key.params == params,
        );
        continuation = null;
      }

      final response = await _youtubeService.searchVideos(
        query,
        params: params,
        continuation: continuation,
      );
      final nextToken = videoContinuationToken(response);
      if ((_chainEpochs[chainKey] ?? 0) != requestEpoch) {
        // 本请求在途期间首屏刷新替换了分页链：这一页的结果既不属于新链，
        // 也不是「最后一页」。
        return Result.error(
          PaginationChainBrokenFailure(
            resource: 'youtube.video-search',
            page: targetPage,
          ),
        );
      }
      // 这一页替换同一查询的这一页及其之后的令牌，旧分页链不再可达。
      _continuationTokens.removeWhere(
        (key, _) =>
            key.query == query &&
            key.params == params &&
            key.page >= targetPage,
      );
      if (nextToken != null && nextToken.isNotEmpty) {
        _continuationTokens[(query: query, params: params, page: targetPage)] =
            nextToken;
      }

      final videos = videoRenderers(response)
          .map(_toVideoModel)
          .toList(growable: false);
      final totalPages = nextToken != null && nextToken.isNotEmpty
          ? targetPage + 1
          : targetPage;
      return Result.success(
        Page<VideoModel>(
          number: targetPage,
          totalPages: totalPages,
          data: videos,
        ),
      );
    } catch (error) {
      return Result.error(
        error is Exception ? error : Exception(error.toString()),
      );
    }
  }

  VideoModel _toVideoModel(NetworkYouTubeVideoRenderer video) {
    return VideoModel(
      id: video.videoId,
      title: video.title?.value ?? '',
      url: buildYoutubeWatchUrl(video.videoId),
      thumbnailUrl: normalizeYoutubeUrl(
        video.thumbnail?.thumbnails.lastOrNull?.url,
      ),
      viewCount: _parseInt(video.viewCountText?.value),
      uploadDate: _parseUploadDate(video.publishedTimeText?.value),
      duration: parseYoutubeDuration(video.lengthText?.value),
      desc: video.descriptionSnippet?.value,
      creatorProfileName: video.owner?.text.value,
      creatorProfileId: video.owner?.browseId,
    );
  }

  int? _parseInt(String? text) {
    if (text == null || text.isEmpty) {
      return null;
    }
    final lower = text.toLowerCase().replaceAll(',', '');
    final numMatch = RegExp(
      r'(\d+(?:\.\d+)?)\s*(K|M)?',
      caseSensitive: false,
    ).firstMatch(lower);
    if (numMatch == null) {
      return null;
    }
    final value = double.tryParse(numMatch.group(1)!) ?? 0.0;
    final suffix = numMatch.group(2)?.toUpperCase();
    switch (suffix) {
      case 'M':
        return (value * 1e6).round();
      case 'K':
        return (value * 1e3).round();
      default:
        return value.round();
    }
  }

  DateTime? _parseUploadDate(String? text) {
    if (text == null || text.isEmpty) {
      return null;
    }
    final direct = DateTime.tryParse(text);
    if (direct != null) {
      return direct;
    }
    final match = RegExp(r'\d+').firstMatch(text.toLowerCase());
    if (match == null) {
      return null;
    }
    final amount = int.tryParse(match.group(0)!) ?? 0;
    final lower = text.toLowerCase();
    if (lower.contains('minute') || lower.contains('分钟')) {
      return DateTime.now().subtract(Duration(minutes: amount));
    }
    if (lower.contains('hour') || lower.contains('小时')) {
      return DateTime.now().subtract(Duration(hours: amount));
    }
    if (lower.contains('day') || lower.contains('天')) {
      return DateTime.now().subtract(Duration(days: amount));
    }
    if (lower.contains('week') || lower.contains('周')) {
      return DateTime.now().subtract(Duration(days: amount * 7));
    }
    if (lower.contains('month') || lower.contains('月')) {
      return DateTime.now().subtract(Duration(days: amount * 30));
    }
    if (lower.contains('year') || lower.contains('年')) {
      return DateTime.now().subtract(Duration(days: amount * 365));
    }
    return null;
  }
}

extension _LastOrNull<T> on List<T> {
  T? get lastOrNull => isEmpty ? null : last;
}
