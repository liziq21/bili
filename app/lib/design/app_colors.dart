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
  /// 按 1% 递减，取第一个仍让正文与弱化文字达标的色阶；都不满足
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
      if (_carriesText(scheme, candidate)) return candidate;
    }
    final container = scheme.surfaceContainer;
    if (_carriesText(scheme, container)) return container;
    return scheme.surface;
  }

  /// 导航骨架相对 [surface] 的最大抬升量。品牌色板在 6% 下亮 / 暗两套的
  /// [onSurfaceVariant] 仍高于 `Contrast.aaText`；余量更小的动态色板会自动
  /// 退让。
  static const int _navigationSurfaceMaxPercent = 6;

  /// 导航选中胶囊：在底栏承载面上叠一层低透明度的 [ColorScheme.primary]。
  ///
  /// 用半透明色而不是不透明容器，让胶囊随底栏承载面与动态色板一起变化，
  /// 并保持「低明度柔和」而不是高亮实心色块（R12）。
  Color get navigationIndicator => navigationIndicatorOf(_palette.scheme);

  /// 从当前 [ColorScheme] 派生导航选中胶囊。
  static Color navigationIndicatorOf(ColorScheme scheme) =>
      scheme.primary.withValues(alpha: _navigationIndicatorOpacity);

  /// 压在选中胶囊上的选中前景（图标与文字共用同一色，R12）。
  ///
  /// 取 [accentText] 的同一色相；胶囊叠加会降低它的对比度，亮色下
  /// `accentText` 压 `surface` 只有 5.12:1，因此必要时朝远离胶囊底色的
  /// 方向调整明度，直到压在胶囊的混合底色上仍达 [Contrast.aaText]。
  /// 有余量时原值返回。
  Color get navigationSelectedForeground => navigationSelectedForegroundOf(
    _palette.scheme,
    accentText: _palette.accentText,
  );

  /// 从当前 [ColorScheme] 与文本强调色派生选中前景。
  static Color navigationSelectedForegroundOf(
    ColorScheme scheme, {
    required Color accentText,
  }) {
    // 与 indicatorColor 的合成等价：primary 以同一透明度叠在承载面上。
    // 用 Color.lerp 而不是 Color.alphaBlend，G1 只放行 token 插值类静态方法。
    final background = Color.lerp(
      navigationSurfaceOf(scheme),
      scheme.primary,
      _navigationIndicatorOpacity,
    )!;
    if (Contrast.ratio(accentText, background) >= Contrast.aaText) {
      return accentText;
    }
    // 朝远离背景亮度的一端调，而不是固定压暗：暗色胶囊上压暗只会更低。
    final hsl = HSLColor.fromColor(accentText);
    final lighter = hsl.withLightness(1).toColor();
    final darker = hsl.withLightness(0).toColor();
    final towardLight =
        Contrast.ratio(lighter, background) >
        Contrast.ratio(darker, background);
    final direction = towardLight ? 1.0 : -1.0;
    for (var step = 1; step <= 100; step++) {
      final lightness = (hsl.lightness + direction * step / 100).clamp(
        0.0,
        1.0,
      );
      final candidate = hsl.withLightness(lightness).toColor();
      if (Contrast.ratio(candidate, background) >= Contrast.aaText) {
        return candidate;
      }
      if (lightness == 0.0 || lightness == 1.0) break;
    }
    // 一端总能达标；万一取整后两端都不达标，返回对比度更高的一端。
    return towardLight ? lighter : darker;
  }

  /// 导航选中胶囊相对底栏承载面的叠加比例。足够看清胶囊边界，又不会盖成
  /// 高亮实心色块。
  static const double _navigationIndicatorOpacity = 0.12;

  static bool _carriesText(ColorScheme scheme, Color background) =>
      Contrast.ratio(scheme.onSurface, background) >= Contrast.aaText &&
      Contrast.ratio(scheme.onSurfaceVariant, background) >= Contrast.aaText;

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
