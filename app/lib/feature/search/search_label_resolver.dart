import 'package:data/data.dart';
import 'package:flutter/widgets.dart';

/// Localizes the labels of the shared search sort and filter widgets.
///
/// Those widgets sit above the source packages and are rendered for every
/// source, so they must not import any one of them. The application composition
/// root registers an implementation that dispatches to each source package's
/// localizations; without a registered resolver the widgets fall back to the
/// neutral [SortOption.label], [FilterOption.label] and [FilterGroup.label].
abstract interface class SearchLabelResolver() {
  /// The localized label of [option] in the active locale.
  String filterOptionLabel(BuildContext context, FilterOption option);

  /// The localized title of [group] in the active locale.
  String filterGroupLabel(BuildContext context, FilterGroup group);

  /// The localized label of [option] in the active locale.
  String sortLabel(BuildContext context, SortOption option);
}
