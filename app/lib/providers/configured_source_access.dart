import 'dart:async';

import 'package:data/data.dart';
import 'package:logging/logging.dart';

import '../domain/data_source_config.dart';
import '../domain/effective_source_capabilities.dart';
import '../domain/product_feature.dart';
import 'media_sources_provider.dart';

/// Configuration-aware access to background-owned source instances.
///
/// Unlike the route-scoped source widget, this owns no Flutter lifecycle. A
/// caller opens a short-lived session, uses the effective subscription
/// capabilities and closes it exactly once. Disabled or unknown sources are
/// rejected before the factory runs, so they cannot make remote requests.
final class ConfiguredSourceAccess({
  required final MediaSourceCatalog catalog,
  required final DataSourceConfig config,
}) {
  final _log = Logger('ConfiguredSourceAccess');

  Iterable<MediaSourceDefinition> get definitions => catalog.definitions;

  bool contains(String sourceId) => catalog.find(sourceId) != null;

  ConfiguredSourceOpenResult open(String sourceId) {
    final definition = catalog.find(sourceId);
    if (definition == null) {
      return const ConfiguredSourceUnavailable(
        ConfiguredSourceUnavailableReason.unknownSource,
      );
    }
    final canonicalId = definition.id;
    if (!config.isSourceEnabled(canonicalId)) {
      return const ConfiguredSourceUnavailable(
        ConfiguredSourceUnavailableReason.disabled,
      );
    }

    MediaSource? source;
    try {
      source = definition.create();
      if (source.id != canonicalId) {
        throw StateError('Source factory returned a mismatched ID');
      }
      final effective = resolveEffectiveSourceCapabilities(
        sourceId: canonicalId,
        capabilities: source.capabilities,
        config: config,
      );
      return ConfiguredSourceOpened(
        ConfiguredSourceSession._(source, effective),
      );
    } on Object {
      if (source != null) {
        unawaited(
          Future<void>.sync(source.close)
              .catchError((Object error, StackTrace stackTrace) {
                _log.warning(
                  'Failed to close source $sourceId after open failed',
                  error,
                  stackTrace,
                );
              }),
        );
      }
      rethrow;
    }
  }
}

/// Why [ConfiguredSourceAccess.open] did not create a source.
enum ConfiguredSourceUnavailableReason() {
  unknownSource,
  disabled,
}

sealed class const ConfiguredSourceOpenResult();

final class const ConfiguredSourceUnavailable(
  final ConfiguredSourceUnavailableReason reason,
) extends ConfiguredSourceOpenResult;

final class ConfiguredSourceOpened(final ConfiguredSourceSession session)
    extends ConfiguredSourceOpenResult;

/// One background-owned source plus its effective subscription capabilities.
///
/// [close] is idempotent: the loader's `finally` is the only owner, and a
/// repeated close must not reach the source twice.
final class ConfiguredSourceSession._(
  final MediaSource _source,
  final EffectiveSourceCapabilities effective,
) {
  bool _closed = false;

  String get sourceId => _source.id;

  ChannelCapabilities get _channel => _source.capabilities.channel;

  /// Whether the source declares any subscription channel at all.
  bool get declaresSubscriptionChannel =>
      _channel.videos != null || _channel.articles != null;

  /// The video channel data source allowed by effective capabilities.
  UserVideosRemoteDataSource? get subscriptionVideos =>
      effective.allows(ProductFeature.subscriptionVideos)
      ? _channel.videos
      : null;

  /// The article channel data source allowed by effective capabilities.
  UserArticlesRemoteDataSource? get subscriptionArticles =>
      effective.allows(ProductFeature.subscriptionArticles)
      ? _channel.articles
      : null;

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _source.close();
  }
}
