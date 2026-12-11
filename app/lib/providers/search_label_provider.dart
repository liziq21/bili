import 'package:data/data.dart';
import 'package:flutter/widgets.dart';

import '../feature/search/search_label_resolver.dart';
import 'media_sources_provider.dart';

/// Composition-root implementation of [SearchLabelResolver].
///
/// Dispatch is by canonical source ID through [SourceLocalizationRegistry], so
/// adding a source no longer adds a branch here. An option, group or sort the
/// source does not localize falls back to its neutral, display-safe label;
/// another source's translations are never consulted, and the fallback is never
/// a machine identifier or translation key.
class const MediaSourceSearchLabelResolver(
  final SourceLocalizationRegistry _registry,
) implements SearchLabelResolver {
  @override
  String filterOptionLabel(
    BuildContext context, {
    required String sourceId,
    required String groupKey,
    required FilterOption option,
  }) =>
      _registry
          .adapterFor(sourceId)
          ?.filterOptionLabel(context, groupKey: groupKey, option: option) ??
      option.label;

  @override
  String filterGroupLabel(
    BuildContext context, {
    required String sourceId,
    required FilterGroup group,
  }) =>
      _registry
          .adapterFor(sourceId)
          ?.filterGroupLabel(context, groupKey: group.key) ??
      group.label;

  @override
  String sortLabel(
    BuildContext context, {
    required String sourceId,
    required SortOption option,
  }) =>
      _registry.adapterFor(sourceId)?.sortLabel(context, option) ??
      option.label;
}

/// The resolver the application root registers for the shared search widgets.
final searchLabelResolver = MediaSourceSearchLabelResolver(
  defaultSourceLocalizationRegistry,
);
