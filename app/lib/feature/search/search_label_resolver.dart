import 'package:data/data.dart';
import 'package:flutter/widgets.dart';

/// Localizes the labels of the shared search sort and filter widgets.
///
/// Those widgets sit above the source packages and are rendered for every
/// source, so they must not import any one of them. The application composition
/// root registers an implementation that dispatches to each source package's
/// localizations by canonical source ID. Without a registered resolver, or when
/// the adapter does not own the requested item, the widgets fall back to the
/// neutral [SortOption.label], [FilterOption.label] and [FilterGroup.label].
/// Those labels are display-safe copy only; a machine identifier, API token or
/// translation key is never a valid fallback (ADR-0001 §4.5).
abstract interface class SearchLabelResolver() {
  /// The localized label of [option] in the active locale.
  ///
  /// [sourceId] scopes the lookup so equal values in two sources resolve to
  /// their own copy. [groupKey] is the option's namespace: option values are
  /// only unique within one source and group, so it is part of the stable
  /// identity even while adapters still dispatch by the option's concrete type.
  String filterOptionLabel(
    BuildContext context, {
    required String sourceId,
    required String groupKey,
    required FilterOption option,
  });

  /// The localized title of [group] in the active locale.
  ///
  /// Groups are resolved by their stable [FilterGroup.key] because a picked
  /// group is rebuilt as a neutral copy that no type match can identify.
  String filterGroupLabel(
    BuildContext context, {
    required String sourceId,
    required FilterGroup group,
  });

  /// The localized label of [option] in the active locale.
  String sortLabel(
    BuildContext context, {
    required String sourceId,
    required SortOption option,
  });
}
