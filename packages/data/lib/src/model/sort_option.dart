/// A neutral search sort option.
///
/// [value] is the stable machine identity used for persistence and request
/// parameters. [label] is only a display-safe fallback when no source
/// localization resolved the option; it must be human-readable copy, never a
/// translation key, an API token or a stable identifier.
abstract class const SortOption(final String label) {
  String get value;

  Map<String, String> toQueryParams();
}
