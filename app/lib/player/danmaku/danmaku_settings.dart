import 'package:equatable/equatable.dart';
import 'package:meta/meta.dart';
import 'package:model/model.dart';

import '../../datastore/preferences_data_source.dart';

/// 弹幕密度档位。
///
/// 档位只决定轨道规划的宽松程度，不把轨道上限 / 同轨间隔这类算法内部参数
/// 暴露给用户：稀疏档压低可用轨道、拉开同轨间隔，密集档反之。两个系数朝同一
/// 方向变化，因此「同屏能同时容纳多少条」随档位单调不减。
///
/// 密度衡量的是同屏容量，不是一段时间里排入的总条数：一条很长的弹幕本来就
/// 会占用轨道更久（长弹幕跑得更快，必须等它离场前不会追上前面那条才能放行），
/// 总条数取决于流里长短弹幕的构成，不宜作为档位定义。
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

  /// 描边半径，以 [fontSize] 为基准；绘制时按弹幕最终字号等比缩放。
  ///
  /// 默认 1.0 对应 18px 字号下 2px 描边（1px 外环）：#857 要求亮画面仍可读，
  /// 实测 1px 外环已能闭合白色填充与亮背景之间的边界（轮廓无缺口），
  /// 4px 的旧默认在同样字号下形成厚重黑边（#1218）。
  final double outlineRadius = 1,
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
