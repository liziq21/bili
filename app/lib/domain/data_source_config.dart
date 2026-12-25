import 'dart:async';
import 'dart:convert';

import 'package:logging/logging.dart';
import 'package:meta/meta.dart';
import 'package:model/model.dart';

import '../datastore/preferences_data_source.dart';
import 'product_feature.dart';

final _log = Logger('DataSourceConfig');

/// User configuration for one source: its master switch plus per-feature and
/// per-feed overrides (ADR-0003 §3.2–3.5).
///
/// A `null` [enabled] or an absent override means "enabled": a newly added
/// source/feature/feed must never be disabled by configuration written before
/// it existed. Unknown ids are retained verbatim in the override maps so a
/// future version of the app can read them back; they have no runtime effect
/// here.
@immutable
// Map.unmodifiable cannot be evaluated in a const constructor.
// ignore: prefer_const_constructors_in_immutables
final class SourceConfig({
  final bool? enabled,
  Map<String, bool> featureOverrides = const {},
  Map<String, Map<String, bool>> feedOverrides = const {},
  Map<String, Object?> unknown = const {},
}) {
  this
    : featureOverrides = Map.unmodifiable(featureOverrides),
      feedOverrides = Map.unmodifiable({
        for (final entry in feedOverrides.entries)
          entry.key: Map<String, bool>.unmodifiable(entry.value),
      }),
      unknown = _freezeMap(unknown);

  factory fromJson(Map<String, Object?> json) {
    final rawEnabled = json['enabled'];
    if (rawEnabled != null && rawEnabled is! bool) {
      throw const FormatException('Source enabled must be a bool');
    }

    final features = <String, bool>{};
    final rawFeatures = json['features'];
    if (rawFeatures != null) {
      if (rawFeatures is! Map) {
        throw const FormatException('Source features must be an object');
      }
      for (final entry in rawFeatures.entries) {
        if (entry.key is! String || entry.value is! bool) {
          throw const FormatException(
            'Source feature entries must map string ids to bools',
          );
        }
        features[entry.key as String] = entry.value as bool;
      }
    }

    final feeds = <String, Map<String, bool>>{};
    final rawFeeds = json['feeds'];
    if (rawFeeds != null) {
      if (rawFeeds is! Map) {
        throw const FormatException('Source feeds must be an object');
      }
      for (final kindEntry in rawFeeds.entries) {
        if (kindEntry.key is! String || kindEntry.value is! Map) {
          throw const FormatException(
            'Source feed kinds must map string ids to objects',
          );
        }
        final kindFeeds = <String, bool>{};
        for (final feedEntry in (kindEntry.value as Map).entries) {
          if (feedEntry.key is! String || feedEntry.value is! bool) {
            throw const FormatException(
              'Source feed entries must map string ids to bools',
            );
          }
          kindFeeds[feedEntry.key as String] = feedEntry.value as bool;
        }
        feeds[kindEntry.key as String] = kindFeeds;
      }
    }

    return SourceConfig(
      enabled: rawEnabled as bool?,
      featureOverrides: features,
      feedOverrides: feeds,
      unknown: _unknownKeys(json, const {'enabled', 'features', 'feeds'}),
    );
  }

  /// Feature id → explicit enabled flag. Absent means enabled.
  final Map<String, bool> featureOverrides;

  /// Feed kind id → feed id → explicit enabled flag. Absent means enabled.
  final Map<String, Map<String, bool>> feedOverrides;

  /// Source-level fields this version does not understand, preserved so a
  /// read-modify-write round trip does not drop a newer app's configuration.
  final Map<String, Object?> unknown;

  bool? featureEnabled(String featureId) => featureOverrides[featureId];

  bool feedEnabled(FeedKind kind, String feedId) =>
      feedOverrides[kind.id]?[feedId] ?? true;

  SourceConfig copyWith({
    bool? enabled,
    Map<String, bool>? featureOverrides,
    Map<String, Map<String, bool>>? feedOverrides,
    Map<String, Object?>? unknown,
  }) => SourceConfig(
    enabled: enabled ?? this.enabled,
    featureOverrides: featureOverrides ?? this.featureOverrides,
    feedOverrides: feedOverrides ?? this.feedOverrides,
    unknown: unknown ?? this.unknown,
  );

  Map<String, Object?> toJson() => {
    ...unknown,
    if (enabled != null) 'enabled': enabled,
    if (featureOverrides.isNotEmpty)
      'features': Map<String, Object?>.from(featureOverrides),
    if (feedOverrides.isNotEmpty)
      'feeds': {
        for (final entry in feedOverrides.entries)
          entry.key: Map<String, Object?>.from(entry.value),
      },
  };
}

/// The complete, versioned user data-source configuration (ADR-0003 §3.5).
///
/// This model owns persistence semantics only. It does not intercept requests,
/// build repositories or render UI; the effective-capability projection is a
/// separate concern (#1201).
@immutable
// Map.unmodifiable cannot be evaluated in a const constructor.
// ignore: prefer_const_constructors_in_immutables
final class DataSourceConfig({
  final int version = currentVersion,
  Map<String, SourceConfig> sources = const {},
  Map<String, Object?> unknown = const {},
}) {
  this : sources = Map.unmodifiable(sources), unknown = _freezeMap(unknown);

  factory fromJson(Map<String, Object?> json) {
    final rawVersion = json['version'];
    if (rawVersion != null && rawVersion is! int) {
      throw const FormatException('Data source config version must be an int');
    }

    final rawSources = json['sources'];
    if (rawSources != null && rawSources is! Map) {
      throw const FormatException(
        'Data source config sources must be an object',
      );
    }

    final sources = <String, SourceConfig>{};
    if (rawSources is Map) {
      for (final entry in rawSources.entries) {
        if (entry.key is! String) {
          throw const FormatException(
            'Data source config source ids must be strings',
          );
        }
        if (entry.value is! Map) {
          throw const FormatException(
            'Data source config source entries must be objects',
          );
        }
        sources[entry.key as String] = SourceConfig.fromJson(
          Map<String, Object?>.from(entry.value as Map),
        );
      }
    }

    return DataSourceConfig(
      version: rawVersion as int? ?? currentVersion,
      sources: sources,
      unknown: _unknownKeys(json, const {'version', 'sources'}),
    );
  }

  /// Schema version understood by this build. Bump it when the persisted shape
  /// changes in a way that older builds must not rewrite.
  static const int currentVersion = 1;

  /// Source id → configuration. Unknown source ids are retained so they survive
  /// a round trip, but [isSourceEnabled] still treats an unknown source as
  /// enabled by default.
  final Map<String, SourceConfig> sources;

  /// Top-level fields this version does not understand, preserved verbatim.
  final Map<String, Object?> unknown;

  /// Whether [sourceId] is allowed to make remote requests. Missing config
  /// defaults to enabled.
  bool isSourceEnabled(String sourceId) => sources[sourceId]?.enabled ?? true;

  /// Effective feature state for [sourceId], applying source enablement,
  /// the feature's own override and its parent-feature dependency closure.
  ///
  /// Technical support is *not* checked here; callers combine this with
  /// [ProductFeature.isSupportedBy] when projecting effective capabilities.
  bool isFeatureEnabled(ProductFeature feature, {required String sourceId}) {
    if (!isSourceEnabled(sourceId)) return false;
    if (sources[sourceId]?.featureEnabled(feature.id) == false) return false;
    for (final dependency in feature.dependencies) {
      if (!isFeatureEnabled(dependency, sourceId: sourceId)) return false;
    }
    return true;
  }

  /// Whether the feed identified by `(sourceId, kind, feedId)` may be
  /// requested. A missing feed entry defaults to enabled.
  bool isFeedEnabled({
    required String sourceId,
    required FeedKind kind,
    required String feedId,
  }) {
    if (!isSourceEnabled(sourceId)) return false;
    return sources[sourceId]?.feedEnabled(kind, feedId) ?? true;
  }

  DataSourceConfig withSourceEnabled(String sourceId, bool enabled) {
    final source = sources[sourceId] ?? SourceConfig();
    return _withSource(sourceId, source.copyWith(enabled: enabled));
  }

  DataSourceConfig withFeatureEnabled({
    required String sourceId,
    required ProductFeature feature,
    required bool enabled,
  }) {
    final source = sources[sourceId] ?? SourceConfig();
    return _withSource(
      sourceId,
      source.copyWith(
        featureOverrides: {...source.featureOverrides, feature.id: enabled},
      ),
    );
  }

  DataSourceConfig withFeedEnabled({
    required String sourceId,
    required FeedKind kind,
    required String feedId,
    required bool enabled,
  }) {
    final source = sources[sourceId] ?? SourceConfig();
    final kindFeeds = {...?source.feedOverrides[kind.id], feedId: enabled};
    return _withSource(
      sourceId,
      source.copyWith(
        feedOverrides: {...source.feedOverrides, kind.id: kindFeeds},
      ),
    );
  }

  DataSourceConfig _withSource(String sourceId, SourceConfig source) =>
      DataSourceConfig(
        version: version,
        sources: {...sources, sourceId: source},
        unknown: unknown,
      );

  Map<String, Object?> toJson() => {
    ...unknown,
    'version': version,
    'sources': {
      for (final entry in sources.entries) entry.key: entry.value.toJson(),
    },
  };

  /// Reads the persisted configuration and classifies the outcome.
  ///
  /// A missing preference decodes to an empty configuration, which resolves
  /// every source/feature/feed to enabled.
  static Future<DataSourceConfigLoadResult> load(
    PreferencesDataSource preferences,
  ) async {
    final result = await preferences.get(PreferencesKey.dataSourceConfig);
    return switch (result) {
      Success(:final success) => _decode(success),
      Error(:final error) => DataSourceConfigLoadFailed(error: error),
    };
  }

  /// Loads the configuration, falling back to defaults on any failure.
  ///
  /// Startup paths that must not fail use this; callers that need to surface
  /// diagnostics or preserve an unreadable payload should use [load]. A failed
  /// preference read is never persisted back as defaults.
  static Future<DataSourceConfig> loadOrDefault(
    PreferencesDataSource preferences,
  ) async {
    final result = await load(preferences);
    return switch (result) {
      DataSourceConfigLoaded(:final config) => config,
      DataSourceConfigUnsupportedVersion() ||
      DataSourceConfigCorrupt() ||
      DataSourceConfigLoadFailed() => DataSourceConfig(),
    };
  }

  static DataSourceConfigLoadResult _decode(String raw) {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException catch (error) {
      _log.warning('Malformed data source config JSON; using defaults', error);
      return DataSourceConfigCorrupt(raw: raw, error: error);
    }
    if (decoded is! Map) {
      final error = const FormatException(
        'Data source config must be a JSON object',
      );
      _log.warning(
        'Data source config is not an object; using defaults',
        error,
      );
      return DataSourceConfigCorrupt(raw: raw, error: error);
    }

    final version = decoded['version'];
    if (version is int && version > currentVersion) {
      _log.warning(
        'Data source config version $version is newer than supported '
        '$currentVersion; preserving the stored payload',
      );
      return DataSourceConfigUnsupportedVersion(version: version, raw: raw);
    }

    try {
      return DataSourceConfigLoaded(
        DataSourceConfig.fromJson(Map<String, Object?>.from(decoded)),
      );
    } on Object catch (error) {
      _log.warning('Data source config is invalid; using defaults', error);
      return DataSourceConfigCorrupt(raw: raw, error: error);
    }
  }

  /// Persists this configuration through the shared-preferences abstraction.
  ///
  /// Private so that every write goes through [DataSourceConfigStore], the
  /// single serialized mutation entry point. Refuses to overwrite a payload
  /// written by a newer schema version: that configuration belongs to a future
  /// app and silently replacing it would discard the user's newer choices.
  Future<Result<void, Exception>> _save(
    PreferencesDataSource preferences,
  ) async {
    final existing = await preferences.get(PreferencesKey.dataSourceConfig);
    switch (existing) {
      case Error(:final error):
        return Result.error(error);
      case Success(:final success):
        final storedVersion = _storedVersion(success);
        if (storedVersion != null && storedVersion > currentVersion) {
          return Result.error(
            UnsupportedDataSourceConfigVersionException(
              storedVersion,
              currentVersion,
            ),
          );
        }
    }
    return preferences.set(
      PreferencesKey.dataSourceConfig,
      jsonEncode(toJson()),
    );
  }

  static int? _storedVersion(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final version = decoded['version'];
        if (version is int) return version;
      }
    } on FormatException {
      return null;
    }
    return null;
  }
}

/// Classified outcome of [DataSourceConfig.load].
sealed class const DataSourceConfigLoadResult();

/// Configuration decoded successfully.
final class const DataSourceConfigLoaded(final DataSourceConfig config)
    extends DataSourceConfigLoadResult;

/// The stored payload was written by a newer schema version. [raw] is the
/// original text so callers can preserve it and surface diagnostics instead of
/// overwriting it.
final class const DataSourceConfigUnsupportedVersion({
  required final int version,
  required final String raw,
}) extends DataSourceConfigLoadResult;

/// The stored payload could not be decoded. [raw] is the original text.
final class const DataSourceConfigCorrupt({
  required final String raw,
  required final Object error,
}) extends DataSourceConfigLoadResult;

/// Reading the preference itself failed. This is distinct from [corruption]:
/// callers must not treat it as an empty configuration and overwrite the
/// user's stored settings with defaults.
final class const DataSourceConfigLoadFailed({required final Exception error})
    extends DataSourceConfigLoadResult;

/// Serialized read-modify-write entry point for the configuration.
///
/// Persisting a whole JSON document means concurrent independent
/// load-modify-save calls could clobber each other. Every mutation goes through
/// [update], which chains calls so each one observes the previous write. The
/// chain is shared by all stores created with the same [preferences] instance
/// (keyed by identity), so constructing a second store does not break
/// serialization.
final class DataSourceConfigStore(final PreferencesDataSource preferences) {
  static final _tails = Expando<Future<void>>('DataSourceConfigStore.tail');

  Future<DataSourceConfigLoadResult> load() =>
      DataSourceConfig.load(preferences);

  /// Applies [mutate] to the current configuration and saves the result.
  ///
  /// A corrupt payload recovers from defaults; an unsupported future version or
  /// a failed preference read is reported as an error and left untouched.
  Future<Result<DataSourceConfig, Exception>> update(
    DataSourceConfig Function(DataSourceConfig current) mutate,
  ) {
    final tail = _tails[preferences] ?? Future<void>.value();
    final result = tail.then((_) => _runUpdate(mutate));
    _tails[preferences] = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  Future<Result<DataSourceConfig, Exception>> _runUpdate(
    DataSourceConfig Function(DataSourceConfig current) mutate,
  ) async {
    final loadResult = await DataSourceConfig.load(preferences);
    final DataSourceConfig current;
    switch (loadResult) {
      case DataSourceConfigLoaded(:final config):
        current = config;
      case DataSourceConfigCorrupt():
        current = DataSourceConfig();
      case DataSourceConfigUnsupportedVersion(:final version):
        return Result.error(
          UnsupportedDataSourceConfigVersionException(
            version,
            DataSourceConfig.currentVersion,
          ),
        );
      case DataSourceConfigLoadFailed(:final error):
        return Result.error(error);
    }

    final DataSourceConfig next;
    try {
      next = mutate(current);
    } on Object catch (error) {
      return Result.error(error is Exception ? error : Exception('$error'));
    }

    final saveResult = await next._save(preferences);
    return switch (saveResult) {
      Success() => Result.success(next),
      Error(:final error) => Result.error(error),
    };
  }
}

Map<String, Object?> _unknownKeys(
  Map<String, Object?> json,
  Set<String> knownKeys,
) => {
  for (final entry in json.entries)
    if (!knownKeys.contains(entry.key)) entry.key: entry.value,
};

Map<String, Object?> _freezeMap(Map<String, Object?> source) =>
    Map.unmodifiable({
      for (final entry in source.entries) entry.key: _freezeJson(entry.value),
    });

Object? _freezeJson(Object? value) {
  if (value is Map) {
    return Map<String, Object?>.unmodifiable({
      for (final entry in value.entries)
        if (entry.key is String) entry.key as String: _freezeJson(entry.value),
    });
  }
  if (value is List) {
    return List<Object?>.unmodifiable([
      for (final item in value) _freezeJson(item),
    ]);
  }
  return value;
}
