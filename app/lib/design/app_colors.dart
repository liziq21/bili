import 'package:material_ui/material_ui.dart';

import 'brand_palette.dart';
import 'contrast.dart';

/// 按角色命名的颜色访问器（R2）——不含任何外观名（black / white / offWhite /
/// greyMedium / accent1 …）。
///
/// 全部取值来自 [BrandPalette]：Material 角色读 `ColorScheme`，三个
/// `ColorScheme` 无法表达的角色（[scrim] / [onScrim] / [onSurfaceStrong]）
/// 由色板直接携带。**本类不持有任何颜色字面量**（R4）。
@immutable
class const AppColors(final BrandPalette _palette) {
  /// 本组颜色背后的 `ColorScheme`。接线 ThemeData 时必须复用它，否则会
  /// 出现两套独立色板（R4）。
  ColorScheme get scheme => _palette.scheme;

  /// 构造后即可跟随最终生效的 [ColorScheme]（R4）——不需要在两处各维护一份
  /// 色值。
  Color get surface => _palette.scheme.surface;

  /// 面板底：与 [surface] 同源，比页面底略高一层。
  Color get surfaceContainerHighest => _palette.scheme.surfaceContainerHighest;

  /// 导航骨架承载面：比 [surface] 抬升一级、与页面底可辨识的独立色阶。
  ///
  /// 不读 `surfaceContainerLow`：品牌 `ColorScheme` 只显式构造了 [surface]
  /// 与 [surfaceContainerHighest]，其余 `surfaceContainer*` 角色在生成式
  /// `ColorScheme` 中回落到 `surface`，直接画到导航栏上仍是同色。若把该角色
  /// 补进色板，会同时改到 Card / Chip / BottomSheet / Drawer 等所有 M3
  /// 容器，超出导航栏范围。这里改为在 [surface] 上叠一层极淡的 [onSurface]：
  /// 亮色下变深、暗色下变浅，不需要按亮度分支，并随动态色板一起变化（R5）。
  ///
  /// 抬升量不是固定值：动态色板可能只给 [onSurfaceVariant] 留很小的余量，
  /// 固定比例会把它压到 AA 以下。这里从 [_navigationSurfaceMaxPercent] 起
  /// 按 1% 递减，取第一个仍让正文、弱化文字与选中指示器达标的色阶；都不满足
  /// 时退回 [surfaceContainer]——它是 M3 底栏的默认承载面，能保留色板自带的
  /// 边界；只有它连正文都压不住时才退回 [surface]。
  Color get navigationSurface => navigationSurfaceOf(_palette.scheme);

  /// 从当前 [ColorScheme] 派生导航骨架承载面。
  ///
  /// 做成静态方法是为了让 `AppNavigationShell` 直接读
  /// `Theme.of(context).colorScheme`：`$styles` 是全局快照，主题切换时底栏
  /// 若只依赖它可能不会重建，背景会停留在旧主题。
  static Color navigationSurfaceOf(ColorScheme scheme) {
    for (var percent = _navigationSurfaceMaxPercent; percent > 0; percent--) {
      final candidate = Color.lerp(
        scheme.surface,
        scheme.onSurface,
        percent / 100,
      )!;
      if (_keepsNavigationReadable(scheme, candidate)) return candidate;
    }
    final container = scheme.surfaceContainer;
    if (_carriesText(scheme, container)) return container;
    return scheme.surface;
  }

  /// 导航骨架相对 [surface] 的最大抬升量。品牌色板在 6% 下亮 / 暗两套的
  /// [onSurfaceVariant] 仍高于 `Contrast.aaText`，选中指示器压新底色仍高于
  /// `Contrast.aaNonText`；余量更小的动态色板会自动退让。
  static const int _navigationSurfaceMaxPercent = 6;

  static bool _carriesText(ColorScheme scheme, Color background) =>
      Contrast.ratio(scheme.onSurface, background) >= Contrast.aaText &&
      Contrast.ratio(scheme.onSurfaceVariant, background) >= Contrast.aaText;

  static bool _keepsNavigationReadable(ColorScheme scheme, Color background) =>
      _carriesText(scheme, background) &&
      Contrast.ratio(scheme.secondaryContainer, background) >=
          Contrast.aaNonText;

  /// 正文文字。
  Color get onSurface => _palette.scheme.onSurface;

  /// 弱化文字（时间戳、标签）。
  Color get onSurfaceVariant => _palette.scheme.onSurfaceVariant;

  /// 最强前景（浅底上的近黑文字）。见 [BrandPalette.onSurfaceStrong]。
  Color get onSurfaceStrong => _palette.onSurfaceStrong;

  /// 恒深承载面（视频占位底、日志面板、渐变遮罩、时长标签底）。
  Color get scrim => _palette.scrim;

  /// 压在 [scrim] 之上的浅色前景。
  Color get onScrim => _palette.onScrim;

  /// 强调色，容器底与图形用。
  Color get accentFill => _palette.scheme.primary;

  /// 强调色，直接压在 [surface] 上的文字/图标。
  ///
  /// 与 [accentFill] 按 R2.1 分档：文字 4.5:1，图形 3:1。亮色下二者取值
  /// 不同——`accentFill` 只有 4.00:1，够图形不够文字，故 [BrandPalette]
  /// 另带一个 `accentText`（5.12:1）。暗色下 accent 本身已有 8.68:1，
  /// 两档同值。
  Color get accentText => _palette.accentText;

  /// 压在 [accentFill] 之上的前景。
  Color get onAccentFill => _palette.scheme.onPrimary;

  /// 错误**文字**。与 [scheme] 的 `error`（错误图形 / 容器）分档：文字按
  /// 4.5:1 取值，图形按 3:1。压 [surface] 的实际对比度见
  /// `test/design/contrast_test.dart`。
  Color get errorText => _palette.errorText;

  /// 次级强调。
  Color get secondary => _palette.scheme.secondary;

  /// 三级强调。
  Color get tertiary => _palette.scheme.tertiary;

  /// 分隔线与弱图形。
  Color get outline => _palette.scheme.outline;
}
