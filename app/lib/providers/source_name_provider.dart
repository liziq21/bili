import 'package:flutter/widgets.dart';

import '../l10n/source_name_resolver.dart';
import 'media_sources_provider.dart';

/// Composition-root implementation of [SourceNameResolver].
///
/// This is the only layer allowed to import the concrete source packages, so the
/// per-source dispatch for source names lives behind the shared registry. An
/// unregistered source falls back to the caller's static name instead of
/// borrowing another source's translations.
class const MediaSourceSourceNameResolver(
  final SourceLocalizationRegistry _registry,
) implements SourceNameResolver {
  @override
  String sourceName(
    BuildContext context,
    String sourceId, {
    required String fallback,
  }) => _registry.adapterFor(sourceId)?.sourceName(context) ?? fallback;
}

/// The resolver the application root registers for source names.
final sourceNameResolver = MediaSourceSourceNameResolver(
  defaultSourceLocalizationRegistry,
);
