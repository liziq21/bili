import 'package:data/data.dart';

/// Bilibili video-duration filter values.
///
/// [value] (the enum name) is the stable identifier used by persistence and the
/// request mapping. [label] is display-safe fallback copy only; localized text
/// comes from the Bilibili ARB through `VideoDurationFilterOptionX`.
enum VideoDurationFilterOption(@override final String label)
    implements FilterOption {
  allDuration('不限'),
  below10Minutes('10分钟以下'),
  tenTo30Minutes('10-30分钟'),
  thirtyTo60Minutes('30-60分钟'),
  above60Minutes('60分钟以上');

  @override
  String get value => name;
}

/// Bilibili user-type filter values.
///
/// [value] is the zero-based index string, so the label must never be used as
/// identity. [label] is display-safe fallback copy only.
enum UserType(@override final String label) implements FilterOption {
  allUsers('全部用户'),
  upMain('UP主'),
  normalUser('普通用户'),
  verifiedUser('认证用户');

  @override
  String get value => '$index';
}

class const VideoDurationFilter() extends SingleFilterGroup {
  this
    : super(
        key: groupKey,
        label: '时长',
        options: VideoDurationFilterOption.values,
        selection: VideoDurationFilterOption.allDuration,
      );

  /// Stable group key; the localized title is resolved by this key so a
  /// neutral `SingleFilterGroup` copy keeps resolving after a pick. [label] is
  /// only the display-safe fallback.
  static const groupKey = 'duration';
}
