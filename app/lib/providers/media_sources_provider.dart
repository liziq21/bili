import 'package:bilibili/bilibili.dart';
import 'package:data/data.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import 'package:youtube/youtube.dart';

import '../data/model/media_source_definition.dart';
import 'source_clients.dart';

export '../data/model/media_source_definition.dart';
export 'source_clients.dart';

/// The application-owned catalog of available media sources.
///
/// Concrete source packages are imported only by this composition-root file.
/// The rest of the app consumes this catalog and the abstract [MediaSource]
/// capability interfaces.
@immutable
class MediaSourceCatalog(Iterable<MediaSourceDefinition> definitions)
    extends Equatable {
  this : definitions = List.unmodifiable(definitions) {
    final ids = <String>{};
    for (final definition in this.definitions) {
      if (definition.id.isEmpty ||
          definition.id != normalizeMediaSourceId(definition.id) ||
          !ids.add(definition.id)) {
        throw ArgumentError.value(definition.id, 'id', 'Invalid source ID');
      }
    }
  }

  final List<MediaSourceDefinition> definitions;

  @override
  List<Object?> get props => [definitions];
  MediaSourceDefinition? find(String sourceId) {
    final normalized = normalizeMediaSourceId(sourceId);
    for (final definition in definitions) {
      if (definition.id == normalized) return definition;
    }
    return null;
  }

  /// Resolves a persisted selection. Stale values fall back to the first
  /// definition; an empty catalog returns null instead of a sentinel ID.
  MediaSourceDefinition? resolvePersisted(String? persistedSourceId) {
    if (persistedSourceId != null) {
      final persisted = find(persistedSourceId);
      if (persisted != null) return persisted;
    }
    return definitions.isEmpty ? null : definitions.first;
  }
}

/// Canonical source IDs are trimmed and lower-case at every external boundary.
String normalizeMediaSourceId(String sourceId) => sourceId.trim().toLowerCase();

/// An App-owned adapter that resolves the user-facing copy a source package
/// owns: its display name, search filter/sort labels, feed titles and creator
/// audience-count term.
///
/// Adapters live in the composition root because that is the only layer allowed
/// to import the concrete source packages (ADR-0001 §4.3–§4.4). Every method
/// returns `null` when the source has no copy for the request; the resolver then
/// applies its own fallback instead of borrowing another source's translations.
abstract interface class SourceLocalizationAdapter() {
  /// Canonical source ID this adapter answers for.
  String get sourceId;

  String? sourceName(BuildContext context);

  String? filterOptionLabel(
    BuildContext context, {
    required String groupKey,
    required FilterOption option,
  });

  String? filterGroupLabel(BuildContext context, {required String groupKey});

  String? sortLabel(BuildContext context, SortOption option);

  String? feedTitle(BuildContext context, String feedId);

  /// Labels an already formatted creator audience [count] with this source's
  /// own term, or null when the source has no such copy.
  String? audienceCountLabel(BuildContext context, String count);
}

/// The single registration entry for an integrated source.
///
/// The adapter and its [delegates] are registered together so a source cannot
/// be resolved without its `LocalizationsDelegate` (ADR-0001 §4.1, §4.4).
@immutable
class const SourceLocalizationRegistration({
  required final SourceLocalizationAdapter adapter,
  required final List<LocalizationsDelegate<dynamic>> delegates,
});

/// Dispatches source localization by canonical source ID.
///
/// Registration is explicit and static. A malformed or duplicate ID fails
/// loudly instead of silently overwriting an earlier adapter, and lookups are
/// always scoped to one source so equal keys in two sources stay independent.
class SourceLocalizationRegistry(
  Iterable<SourceLocalizationRegistration> registrations,
) {
  this : registrations = List.unmodifiable(registrations) {
    for (final registration in this.registrations) {
      final id = registration.adapter.sourceId;
      if (id.isEmpty ||
          id != normalizeMediaSourceId(id) ||
          _bySourceId.containsKey(id)) {
        throw ArgumentError.value(
          id,
          'sourceId',
          'Invalid or duplicate source localization registration',
        );
      }
      _bySourceId[id] = registration.adapter;
    }
  }

  final List<SourceLocalizationRegistration> registrations;
  final Map<String, SourceLocalizationAdapter> _bySourceId = {};

  /// The adapter registered for [sourceId], or null when the source is unknown.
  SourceLocalizationAdapter? adapterFor(String sourceId) =>
      _bySourceId[normalizeMediaSourceId(sourceId)];

  /// The `LocalizationsDelegate`s that belong to the registered adapters.
  List<LocalizationsDelegate<dynamic>> get delegates => [
    for (final registration in registrations) ...registration.delegates,
  ];
}

/// Resolves one source's copy for the active locale, then its declared fallback
/// locale. Returns null when neither yields a non-empty translation.
String? _resolveSourceCopy<T>(
  T? active,
  T fallback,
  String? Function(T localizations) copy,
) {
  if (active != null) {
    final value = copy(active);
    if (value != null && value.isNotEmpty) return value;
  }
  final value = copy(fallback);
  return value != null && value.isNotEmpty ? value : null;
}

class const BilibiliLocalizationAdapter() implements SourceLocalizationAdapter {
  // Must match the source's ARB template language (ADR-0001 §4.5.4).
  static const _fallbackLocale = Locale('zh');
  static final BilibiliLocalizations _fallback = lookupBilibiliLocalizations(
    _fallbackLocale,
  );

  @override
  String get sourceId => 'bilibili';

  String? _resolve(
    BuildContext context,
    String? Function(BilibiliLocalizations localizations) copy,
  ) => _resolveSourceCopy(BilibiliLocalizations.of(context), _fallback, copy);

  @override
  String? sourceName(BuildContext context) =>
      _resolve(context, (l10n) => l10n.sourceName);

  @override
  String? filterOptionLabel(
    BuildContext context, {
    required String groupKey,
    required FilterOption option,
  }) => _resolve(
    context,
    (l10n) => bilibiliOptionLabel(groupKey, option.value, l10n),
  );

  @override
  String? filterGroupLabel(BuildContext context, {required String groupKey}) =>
      _resolve(context, (l10n) => l10n.filterGroupTitle(groupKey));

  @override
  String? sortLabel(BuildContext context, SortOption option) =>
      _resolve(context, (l10n) => bilibiliSortLabel(option.value, l10n));

  @override
  String? feedTitle(BuildContext context, String feedId) =>
      _resolve(context, (l10n) => l10n.feedTitle(feedId));

  @override
  String? audienceCountLabel(BuildContext context, String count) =>
      _resolve(context, (l10n) => l10n.followersCount(count));
}

class const YoutubeLocalizationAdapter() implements SourceLocalizationAdapter {
  // Must match the source's ARB template language (ADR-0001 §4.5.4).
  static const _fallbackLocale = Locale('zh');
  static final YoutubeLocalizations _fallback = lookupYoutubeLocalizations(
    _fallbackLocale,
  );

  @override
  String get sourceId => 'youtube';

  String? _resolve(
    BuildContext context,
    String? Function(YoutubeLocalizations localizations) copy,
  ) => _resolveSourceCopy(YoutubeLocalizations.of(context), _fallback, copy);

  @override
  String? sourceName(BuildContext context) =>
      _resolve(context, (l10n) => l10n.sourceName);

  @override
  String? filterOptionLabel(
    BuildContext context, {
    required String groupKey,
    required FilterOption option,
  }) => _resolve(
    context,
    (l10n) => youtubeOptionLabel(groupKey, option.value, l10n),
  );

  @override
  String? filterGroupLabel(BuildContext context, {required String groupKey}) =>
      _resolve(context, (l10n) => l10n.filterGroupTitle(groupKey));

  @override
  String? sortLabel(BuildContext context, SortOption option) =>
      _resolve(context, (l10n) => youtubeSortLabel(option.value, l10n));

  @override
  String? feedTitle(BuildContext context, String feedId) =>
      _resolve(context, (l10n) => l10n.feedTitle(feedId));

  @override
  String? audienceCountLabel(BuildContext context, String count) =>
      _resolve(context, (l10n) => l10n.subscribersCount(count));
}

/// Every integrated source's localization registration, in one list.
///
/// The resolver registry and `MaterialApp.localizationsDelegates` are both
/// derived from this list so an adapter can never be registered without its
/// delegates (ADR-0001 §4.4).
const defaultSourceLocalizationRegistrations = <SourceLocalizationRegistration>[
  SourceLocalizationRegistration(
    adapter: BilibiliLocalizationAdapter(),
    delegates: [BilibiliLocalizations.delegate],
  ),
  SourceLocalizationRegistration(
    adapter: YoutubeLocalizationAdapter(),
    delegates: [YoutubeLocalizations.delegate],
  ),
];

final defaultSourceLocalizationRegistry = SourceLocalizationRegistry(
  defaultSourceLocalizationRegistrations,
);

/// The service localization delegates used by the application shell.
final sourceLocalizationsDelegates =
    defaultSourceLocalizationRegistry.delegates;

/// Default source factories bound to the clients the app root owns.
///
/// Each definition closes over the client of its own source, so a created
/// source instance receives its transport through the constructor instead of
/// reading a mutable global. Call once at startup, after [SourceClients] exist.
MediaSourceCatalog createDefaultMediaSourceCatalog(SourceClients clients) =>
    MediaSourceCatalog([
      MediaSourceDefinition(
        id: 'bilibili',
        fallbackName: 'Bilibili',
        create: () => Bili(client: clients.bilibili),
        linkResolver: const BiliLinkResolver(),
      ),
      MediaSourceDefinition(
        id: 'youtube',
        fallbackName: 'YouTube',
        create: () => YouTube(httpClient: clients.youtube),
        linkResolver: const YoutubeLinkResolver(),
      ),
    ]);

/// Convenience access to the immutable source catalog registered in context.
extension MediaSourceCatalogContextX on BuildContext {
  MediaSourceCatalog get mediaSourceCatalog => watch<MediaSourceCatalog>();

  /// The source definitions available for selectors and labels.
  List<MediaSourceDefinition> get mediaSourceDefinitions =>
      mediaSourceCatalog.definitions;
}
