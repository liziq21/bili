import 'package:flutter/widgets.dart';

/// Resolves a media source's display name in the active locale.
///
/// The name is owned by the source package. The app composition root registers
/// an implementation that dispatches by canonical source ID, so shared UI and
/// Features consume this contract instead of importing a concrete source
/// package or rendering a static catalog name.
abstract interface class SourceNameResolver() {
  /// The display name of [sourceId] in the active locale.
  ///
  /// [fallback] is returned when the source is unregistered or has no name.
  String sourceName(
    BuildContext context,
    String sourceId, {
    required String fallback,
  });
}

/// Used when no resolver is registered: keeps the catalog's static name.
class const FallbackSourceNameResolver() implements SourceNameResolver {
  @override
  String sourceName(
    BuildContext context,
    String sourceId, {
    required String fallback,
  }) => fallback;
}

const fallbackSourceNameResolver = FallbackSourceNameResolver();
