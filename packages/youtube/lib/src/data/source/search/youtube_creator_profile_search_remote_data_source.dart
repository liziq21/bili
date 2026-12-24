import 'dart:async';

import 'package:data/data.dart';
import 'package:model/model.dart';
import 'package:ypi/ypi.dart';

import '../../../youtube_utils.dart';
import '../youtube_remote_data_source.dart';
import 'youtube_network_search_mapper.dart';

/// One page's continuation token, keyed by the query it belongs to.
typedef _ContinuationKey = ({String query, int page});

final class YouTubeCreatorProfileSearchRemoteDataSource(
  final YoutubeService _youtubeService,
) extends CreatorProfileSearchRemoteDataSource with YouTubeRemoteDataSource {
  static final RegExp _controlChars = RegExp(r'[\x00-\x1F\x7F]');

  /// YouTube channel IDs are `UC` plus 22 URL-safe characters. The app's
  /// creator-profile repository resolves a channel page by passing the channel
  /// ID as a search query; a text search for an ID does not reliably return
  /// that channel, so ID-shaped queries browse the channel directly.
  static final RegExp _channelIdPattern = RegExp(r'^UC[A-Za-z0-9_-]{22}$');

  @override
  List<SortOption> get sortOptions => const [];

  /// 续页令牌按「关键词 + 页码」归属，且只存在于本实例：另一个来源实例
  /// （另一路由作用域或另一个测试）不得取用这里的令牌。
  final Map<_ContinuationKey, String> _continuationTokens = {};

  /// 每个关键词当前分页链的序号：首屏刷新时推进。晚到的旧响应序号已变，
  /// 不能再写回令牌，否则会把已作废的链接回新链。
  final Map<String, int> _chainEpochs = {};

  @override
  Future<Result<Page<CreatorProfile>, Exception>> searchCreatorProfile(
    String query, {
    int? pageKey,
  }) async {
    try {
      final targetPage = pageKey ?? 1;
      if (targetPage < 1) {
        return Result.error(Exception('pageKey must be positive'));
      }
      final sanitizedQuery = query.replaceAll(_controlChars, '').trim();
      if (sanitizedQuery.isEmpty) {
        return Result.success(
          Page<CreatorProfile>(
            number: targetPage,
            totalPages: targetPage,
            data: const [],
          ),
        );
      }
      if (targetPage == 1 && _channelIdPattern.hasMatch(sanitizedQuery)) {
        final response = await _youtubeService.browseChannel(
          browseId: sanitizedQuery,
        );
        final metadata = response.channelMetadata;
        final header = response.header;
        if (metadata != null || header != null) {
          final avatar = metadata?.avatar ?? header?.avatar;
          return Result.success(
            Page<CreatorProfile>(
              number: 1,
              totalPages: 1,
              data: [
                CreatorProfile(
                  id: metadata?.channelId ?? header!.channelId,
                  name: metadata?.title ?? header?.title ?? '',
                  description: metadata?.description,
                  thumbnailUrl: normalizeYoutubeUrl(
                    avatar == null || avatar.thumbnails.isEmpty
                        ? null
                        : avatar.thumbnails.last.url,
                  ),
                  subscribers: parseYoutubeCount(
                    header?.subscriberCountText?.value,
                  ),
                  handle: _handleFromVanityUrl(metadata?.vanityUrl),
                  profileUrl: buildYoutubeChannelUrl(
                    metadata?.channelId ?? header!.channelId,
                  ),
                ),
              ],
            ),
          );
        }
      }
      final int requestEpoch;
      final String? continuation;
      if (targetPage > 1) {
        requestEpoch = _chainEpochs[sanitizedQuery] ?? 0;
        continuation =
            _continuationTokens[(query: sanitizedQuery, page: targetPage - 1)];
        if (continuation == null || continuation.isEmpty) {
          // 缺少本页的续页令牌：这条分页链已不可达（换了关键词、刷新替换，或
          // 换了来源实例）。省略令牌请求会退回首屏，把第一页当成第 N 页。
          return Result.error(
            PaginationChainBrokenFailure(
              resource: 'youtube.creator-search',
              page: targetPage,
            ),
          );
        }
      } else {
        // 新首屏替换同一关键词的旧链：先推进序号并清掉旧令牌，再发请求。
        requestEpoch = (_chainEpochs[sanitizedQuery] ?? 0) + 1;
        _chainEpochs[sanitizedQuery] = requestEpoch;
        _continuationTokens.removeWhere(
          (key, _) => key.query == sanitizedQuery,
        );
        continuation = null;
      }

      final response = await _youtubeService.searchChannels(
        sanitizedQuery,
        continuation: continuation,
      );

      final nextToken = channelContinuationToken(response);
      if ((_chainEpochs[sanitizedQuery] ?? 0) != requestEpoch) {
        // 本请求在途期间首屏刷新替换了分页链：这一页的结果既不属于新链，
        // 也不是「最后一页」。
        return Result.error(
          PaginationChainBrokenFailure(
            resource: 'youtube.creator-search',
            page: targetPage,
          ),
        );
      }
      // 这一页替换同一关键词的这一页及其之后的令牌，旧分页链不再可达。
      _continuationTokens.removeWhere(
        (key, _) => key.query == sanitizedQuery && key.page >= targetPage,
      );
      if (nextToken != null && nextToken.isNotEmpty) {
        _continuationTokens[(query: sanitizedQuery, page: targetPage)] =
            nextToken;
      }

      final profiles = channelRenderers(response)
          .map(_toCreatorProfile)
          .toList(growable: false);
      final totalPages = nextToken != null && nextToken.isNotEmpty
          ? targetPage + 1
          : targetPage;
      return Result.success(
        Page<CreatorProfile>(
          number: targetPage,
          totalPages: totalPages,
          data: profiles,
        ),
      );
    } catch (error) {
      return Result.error(
        error is Exception ? error : Exception(error.toString()),
      );
    }
  }

  CreatorProfile _toCreatorProfile(NetworkYouTubeChannelRenderer channel) {
    final subscriberText = channel.subscriberCountText?.value;
    final videoText = channel.videoCountText?.value;
    // Search channel renderers put the subscriber count in `videoCountText`
    // and the handle in `subscriberCountText`; `videoCountText` only holds a
    // real video count when `subscriberCountText` is itself a number.
    final hasSubscriberCount =
        subscriberText != null &&
        RegExp(r'^\s*[\d.,]').hasMatch(subscriberText);
    return CreatorProfile(
      id: channel.channelId,
      name: channel.title?.value ?? '',
      thumbnailUrl: normalizeYoutubeUrl(
        channel.thumbnail?.thumbnails.lastOrNull?.url,
      ),
      subscribers: parseYoutubeCount(
        hasSubscriberCount ? subscriberText : videoText,
      ),
      videos: hasSubscriberCount ? parseYoutubeCount(videoText) : null,
      profileUrl: buildYoutubeChannelUrl(channel.channelId),
      handle: hasSubscriberCount ? null : _handleFrom(subscriberText),
    );
  }

  /// 频道句柄形如 `@NASA`；其余文案（订阅数、空值）都不是句柄。
  String? _handleFrom(String? text) {
    final trimmed = text?.trim();
    if (trimmed == null || !trimmed.startsWith('@') || trimmed.length < 2) {
      return null;
    }
    return trimmed;
  }

  /// 从 `vanityChannelUrl` 取路径里的句柄：`http://www.youtube.com/@RickAstleyYT`。
  String? _handleFromVanityUrl(String? url) {
    final trimmed = url?.trim();
    if (trimmed == null) return null;
    final path = Uri.tryParse(trimmed)?.pathSegments;
    if (path == null || path.isEmpty) return null;
    return _handleFrom(path.last);
  }
}

extension _LastOrNull<T> on List<T> {
  T? get lastOrNull => isEmpty ? null : last;
}
