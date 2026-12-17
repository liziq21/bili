import 'package:flutter/widgets.dart';

/// Resolves the label for a creator's audience count in the active locale.
///
/// The term belongs to the source package: YouTube counts subscribers, Bilibili
/// counts followers. The app composition root registers an implementation that
/// dispatches by canonical source ID, so shared UI never branches on a concrete
/// source and never borrows another platform's vocabulary.
abstract interface class CreatorAudienceCountResolver() {
  /// Labels the already formatted [count] with the term [sourceId] uses.
  ///
  /// Falls back to the bare [count] when the source is unknown or has no term:
  /// a number with no unit claims nothing about the platform, which is better
  /// than naming every unregistered source after one of them.
  String audienceCountLabel(
    BuildContext context, {
    required String? sourceId,
    required String count,
  });
}

/// Used when no resolver is registered: keeps the formatted count only.
class const FallbackCreatorAudienceCountResolver()
    implements CreatorAudienceCountResolver {
  @override
  String audienceCountLabel(
    BuildContext context, {
    required String? sourceId,
    required String count,
  }) => count;
}

const fallbackCreatorAudienceCountResolver =
    FallbackCreatorAudienceCountResolver();
