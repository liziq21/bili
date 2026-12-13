import 'dart:async';

import 'package:data/data.dart';
import 'package:model/model.dart';
import 'package:ypi/ypi.dart';

import '../../../youtube_utils.dart';
import '../youtube_remote_data_source.dart';
import 'youtube_network_search_mapper.dart';

final class const YouTubeCreatorProfileSearchRemoteDataSource(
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

  static final Map<String, String> _continuationTokens = {};

  @override
  Future<Result<Page<CreatorProfile>, Exception>> searchCreatorProfile(
    String query, {
    int? pageKey,
  }) async {
    try {
      final targetPage = pageKey ?? 1;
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
      final continuationKey = '$sanitizedQuery:$targetPage';
      final previousContinuationKey = '$sanitizedQuery:${targetPage - 1}';
      final continuation = targetPage > 1
          ? _continuationTokens[previousContinuationKey]
          : null;

      final response = await _youtubeService.searchChannels(
        sanitizedQuery,
        continuation: continuation,
      );

      final nextToken = channelContinuationToken(response);
      if (nextToken != null && nextToken.isNotEmpty) {
        _continuationTokens[continuationKey] = nextToken;
      }

      final profiles = channelRenderers(response)
          .map(_toCreatorProfile)
          .toList(growable: false);
      final totalPages = nextToken == null || nextToken.isEmpty
          ? targetPage
          : targetPage + 1;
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
