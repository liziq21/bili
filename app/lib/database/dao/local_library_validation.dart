import 'package:drift/drift.dart';

/// Input checks shared by the local-library DAOs.
///
/// Bookmarks, watch later, subscriptions, playlists, and playlist items all
/// identify media by `(sourceId, originalId)`, so the same identity checks are
/// needed in each domain instead of being copied per DAO.
void requireNonBlank(String value, String name) {
  if (value.trim().isEmpty) {
    throw ArgumentError.value(value, name, 'must not be blank');
  }
}

void requireMediaIdentity(String sourceId, String originalId) {
  requireNonBlank(sourceId, 'sourceId');
  requireNonBlank(originalId, 'originalId');
}

String requireCompanionValue(Value<String> value, String name) {
  if (!value.present) {
    throw ArgumentError('Missing required $name');
  }
  return value.value;
}

void requireCompanionIdentity({
  required Value<String> sourceId,
  required Value<String> originalId,
}) {
  requireMediaIdentity(
    requireCompanionValue(sourceId, 'sourceId'),
    requireCompanionValue(originalId, 'originalId'),
  );
}
