import 'package:equatable/equatable.dart';
import 'package:meta/meta.dart';
import 'package:model/model.dart';

import '../../datastore/preferences_data_source.dart';

/// 弹幕密度档位。
///
/// 档位只决定轨道规划的宽松程度，不把 `_maxLanes` / `_laneGap` 这类算法内部
/// 参数暴露给用户：稀疏档压低可用轨道、拉开同轨间隔，密集档反之。两个系数
/// 都朝同一方向单调变化，三档的调度结果因此可比较（稀疏不会比标准更密）。
///
/// 持久化用 [storageValue]（稳定字符串）而不是枚举下标：日后增删档位时，
/// 旧值不会读到另一个档位上。
enum DanmakuDensity(
  /// 可用轨道上限的缩放系数。
  final double laneScale,

  /// 同轨间隔（秒）的缩放系数。
  final double gapScale,
) {
  sparse(.6, 1.6),
  standard(1, 1),
  dense(1.5, .6);

  /// 未保存过、或存的是无法识别的值（旧数据损坏、未来版本的新档位）时
  /// 回退到 [standard]。
  static DanmakuDensity fromStorage(String? value) => values.firstWhere(
    (density) => density.storageValue == value,
    orElse: () => standard,
  );

  /// 写入偏好的稳定字符串。
  String get storageValue => name;
}

@immutable
final class const DanmakuSettings({
  final bool enabled = true,
  final double regularDuration = 8,
  final double opacity = .9,
  final double fontSize = 18,
  final double outlineRadius = 2,
  final DanmakuDensity density = DanmakuDensity.standard,
}) with Equatable {
  @override
  List<Object?> get props => [
    enabled,
    regularDuration,
    opacity,
    fontSize,
    outlineRadius,
    density,
  ];

  DanmakuSettings copyWith({
    bool? enabled,
    double? regularDuration,
    double? opacity,
    double? fontSize,
    double? outlineRadius,
    DanmakuDensity? density,
  }) => DanmakuSettings(
    enabled: enabled ?? this.enabled,
    regularDuration: regularDuration ?? this.regularDuration,
    opacity: opacity ?? this.opacity,
    fontSize: fontSize ?? this.fontSize,
    outlineRadius: outlineRadius ?? this.outlineRadius,
    density: density ?? this.density,
  );

  static Future<DanmakuSettings> load(
    PreferencesDataSource preferences, {
    DanmakuSettings fallback = const DanmakuSettings(),
  }) async {
    return DanmakuSettings(
      enabled: await _read(
        preferences,
        PreferencesKey.danmakuEnabled,
        fallback.enabled,
      ),
      regularDuration: await _read(
        preferences,
        PreferencesKey.danmakuRegularDuration,
        fallback.regularDuration,
      ),
      opacity: await _read(
        preferences,
        PreferencesKey.danmakuOpacity,
        fallback.opacity,
      ),
      fontSize: await _read(
        preferences,
        PreferencesKey.danmakuFontSize,
        fallback.fontSize,
      ),
      outlineRadius: await _read(
        preferences,
        PreferencesKey.danmakuOutlineRadius,
        fallback.outlineRadius,
      ),
      density: DanmakuDensity.fromStorage(
        await _read(
          preferences,
          PreferencesKey.danmakuDensity,
          fallback.density.storageValue,
        ),
      ),
    );
  }

  Future<void> save(PreferencesDataSource preferences) async {
    await Future.wait([
      _set(preferences, PreferencesKey.danmakuEnabled, enabled),
      _set(preferences, PreferencesKey.danmakuRegularDuration, regularDuration),
      _set(preferences, PreferencesKey.danmakuOpacity, opacity),
      _set(preferences, PreferencesKey.danmakuFontSize, fontSize),
      _set(preferences, PreferencesKey.danmakuOutlineRadius, outlineRadius),
      _set(preferences, PreferencesKey.danmakuDensity, density.storageValue),
    ]);
  }

  static Future<T> _read<T>(
    PreferencesDataSource preferences,
    PreferencesKey<T> key,
    T fallback,
  ) async {
    final result = await preferences.get(key);
    return switch (result) {
      Success(:final success) => success,
      Error() => fallback,
    };
  }

  static Future<void> _set<T>(
    PreferencesDataSource preferences,
    PreferencesKey<T> key,
    T value,
  ) async {
    final result = await preferences.set(key, value);
    if (result case Error(:final error)) throw error;
  }
}
