import 'package:flutter/widgets.dart';

import '../feature/home/feed_title_resolver.dart';
import 'media_sources_provider.dart';

/// Composition-root implementation of [FeedTitleResolver].
///
/// Dispatch is by canonical source ID through [SourceLocalizationRegistry]. The
/// adapter tries the active locale, then the source's declared fallback locale;
/// only when both are missing does the caller's data-layer title win, which
/// keeps the order from ADR-0001 §4.5.
class const MediaSourceFeedTitleResolver(
  final SourceLocalizationRegistry _registry,
) implements FeedTitleResolver {
  @override
  String resolve(
    BuildContext context, {
    required String sourceId,
    required String feedId,
    required String fallback,
  }) => _registry.adapterFor(sourceId)?.feedTitle(context, feedId) ?? fallback;
}

/// The resolver the application root registers for home feed labels.
final feedTitleResolver = MediaSourceFeedTitleResolver(
  defaultSourceLocalizationRegistry,
);
