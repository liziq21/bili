import 'package:bilibili/bilibili.dart';
import 'package:data/data.dart';
import 'package:flutter/widgets.dart';
import 'package:youtube/youtube.dart';

import '../feature/search/search_label_resolver.dart';

/// Composition-root implementation of [SearchLabelResolver].
///
/// This is the only layer allowed to import the concrete source packages, so
/// the per-source dispatch for the shared search widgets lives here. Options
/// the source packages do not localize fall back to their neutral label.
class const MediaSourceSearchLabelResolver() implements SearchLabelResolver {
  @override
  String filterOptionLabel(BuildContext context, FilterOption option) =>
      switch (option) {
        final VideoDurationFilterOption o => o.labelWithL10n(context.biliL10n),
        final UserType o => o.labelWithL10n(context.biliL10n),
        _ => localizedOptionLabel(option, context.youtubeL10n),
      };

  @override
  String filterGroupLabel(BuildContext context, FilterGroup group) =>
      // Bilibili's duration filter carries the same neutral `duration` key as
      // YouTube's, so the key-based title lookup covers both. A picked group is
      // rebuilt as a neutral SingleFilterGroup, which no type match can see.
      localizedGroupLabel(group, context.youtubeL10n);

  @override
  String sortLabel(BuildContext context, SortOption option) => switch (option) {
    final PhotoOrVideoSearchSort o => o.labelWithL10n(context.biliL10n),
    final ArticleSearchSort o => o.labelWithL10n(context.biliL10n),
    final LiveRoomSearchSort o => o.labelWithL10n(context.biliL10n),
    final UserSearchSort o => o.labelWithL10n(context.biliL10n),
    _ => localizedSortLabel(option, context.youtubeL10n),
  };
}

/// The resolver the application root registers for the shared search widgets.
const searchLabelResolver = MediaSourceSearchLabelResolver();
