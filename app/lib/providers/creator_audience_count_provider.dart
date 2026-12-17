import 'package:flutter/widgets.dart';

import '../l10n/creator_audience_count_resolver.dart';
import 'media_sources_provider.dart';

/// Composition-root implementation of [CreatorAudienceCountResolver].
///
/// Dispatch is by canonical source ID through [SourceLocalizationRegistry]. An
/// unregistered source, or one that has no term of its own, keeps the bare
/// formatted count instead of borrowing another platform's copy.
class const MediaSourceCreatorAudienceCountResolver(
  final SourceLocalizationRegistry _registry,
) implements CreatorAudienceCountResolver {
  @override
  String audienceCountLabel(
    BuildContext context, {
    required String? sourceId,
    required String count,
  }) {
    if (sourceId == null) return count;
    return _registry.adapterFor(sourceId)?.audienceCountLabel(context, count) ??
        count;
  }
}

/// The resolver the application root registers for audience counts.
final creatorAudienceCountResolver = MediaSourceCreatorAudienceCountResolver(
  defaultSourceLocalizationRegistry,
);
