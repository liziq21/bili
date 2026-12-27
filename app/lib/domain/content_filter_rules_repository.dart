import 'dart:async';

import 'package:model/model.dart';

import '../datastore/preferences_data_source.dart';
import 'content_filter_rules.dart';

/// Unified read/write entry for the local content filter rules (#1268).
///
/// Persists rules through the existing preferences mechanism. Read failures
/// and corrupted payloads fall back to [ContentFilterRules.empty]; write
/// failures are returned to the caller so a future settings UI can report them.
final class ContentFilterRulesRepository(
  final PreferencesDataSource _preferences,
) {
  Future<ContentFilterRules> load() async {
    final result = await _preferences.get(PreferencesKey.contentFilterRules);
    return switch (result) {
      Success(:final success) => ContentFilterRules.decode(success),
      Error() => ContentFilterRules.empty,
    };
  }

  /// Emits the current rules and every later persisted change.
  Stream<ContentFilterRules> watch() => _preferences
      .streamOf(PreferencesKey.contentFilterRules)
      .map(ContentFilterRules.decode)
      .distinct();

  Future<Result<void, Exception>> save(ContentFilterRules rules) =>
      _preferences.set(PreferencesKey.contentFilterRules, rules.encode());
}
