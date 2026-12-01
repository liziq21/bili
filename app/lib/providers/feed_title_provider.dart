import 'package:bilibili/bilibili.dart';
import 'package:flutter/widgets.dart';
import 'package:youtube/youtube.dart';

import '../feature/home/feed_title_resolver.dart';

/// Composition-root implementation of [FeedTitleResolver].
///
/// This is the only layer allowed to import the concrete source packages, so the
/// per-source dispatch for feed titles lives here. A feed the source package does
/// not localize falls back to the data layer's own title.
class const MediaSourceFeedTitleResolver() implements FeedTitleResolver {
  @override
  String resolve(
    BuildContext context, {
    required String sourceId,
    required String feedId,
    required String fallback,
  }) => switch (sourceId) {
    'bilibili' => context.biliL10n.feedTitle(feedId) ?? fallback,
    'youtube' => context.youtubeL10n.feedTitle(feedId) ?? fallback,
    _ => fallback,
  };
}

/// The resolver the application root registers for home feed labels.
const feedTitleResolver = MediaSourceFeedTitleResolver();
