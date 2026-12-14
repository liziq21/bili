import 'source_capabilities.dart';

/// A media source is its identity plus the capabilities it provides.
///
/// It no longer carries a user-facing display name: the source directory keeps
/// a neutral fallback name and the app resolves the localized name by
/// `sourceId` (ADR-0001). It also no longer exposes one nullable getter per
/// capability; those live in [SourceCapabilities], grouped by business domain.
abstract class const MediaSource() {
  String get id;

  SourceCapabilities get capabilities;

  Future<void> close() async {}
}
