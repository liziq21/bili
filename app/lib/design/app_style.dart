// ignore_for_file: library_private_types_in_public_api

import 'package:material_ui/material_ui.dart';

import 'app_colors.dart';
import 'brand_palette.dart';
import 'motion.dart';

/// 排版尺度、圆角、间距、动效时长。与颜色无关的部分。
///
/// 颜色一律走 [colors]（R2/R4），本类不持有色值。
@immutable
class AppStyle({
  Size? screenSize,
  final bool disableAnimations = false,
  // Bootstrap value only: AppScaffold replaces it from Theme.of(context) on
  // its first build before themed widgets consume the live $styles singleton.
  final bool isDark = false,
  final ColorScheme? scheme,
}) {
  this {
    if (screenSize == null) {
      scale = 1;
      return;
    }
    final shortestSide = screenSize.shortestSide;
    const tabletXl = 1000;
    const tabletLg = 800;
    if (shortestSide > tabletXl) {
      scale = 1.2;
    } else if (shortestSide > tabletLg) {
      scale = 1.1;
    } else {
      scale = 1;
    }
  }

  late final double scale;

  /// 品牌色板（R1 的唯一来源）。[isDark] 由 `AppScaffold` 从真实的
  /// `Theme.of(context).brightness` 传入（R3：亮度只有这一个来源）。
  ///
  /// [scheme] 是上层 `Theme` 的实际色板：动态色开启时那是系统色板，此时
  /// 按 [BrandPalette.fromScheme] 跟随，让自研 token 与 Material 默认色
  /// 同源（R5）；为 null（默认）时按亮度取品牌色板。关闭动态色时上层色板
  /// 本身即品牌色板，`fromScheme` 原样返回，两条路径等价。
  late final BrandPalette palette = BrandPalette.fromScheme(
    scheme ?? _brand.scheme,
    base: _brand,
  );

  BrandPalette get _brand =>
      BrandPalette.of(isDark ? Brightness.dark : Brightness.light);

  /// The current theme colors for the app
  late final AppColors colors = AppColors(palette);

  /// Rounded edge corner radii
  late final _Corners corners = const _Corners();

  /// Padding and margin values
  late final _Insets insets = _Insets(scale);

  /// 应用栏右侧动作的内边距。
  ///
  /// `AppBar` 把动作按钮贴着屏幕右缘摆放，而 `IconButton` 的图标又在 48px
  /// 触控区内再内缩 12px——图标右缘因此距屏幕只有 12px。标题用 [insets.sm]
  /// （16），返回箭头居中在 56 宽的 leading 槽里也落在 16，三边里只有右侧
  /// 差了 4px，顶栏看起来是歪的（#834 只抹平了两页之间的 8px 差值，右侧本身
  /// 仍偏）。这里按「图标右缘 = 页面内容边距」算出要补的差值：内容边距随布局
  /// 尺度缩放，图标内缩是组件的固定值，所以差值也得跟着算，不能写死 4。
  EdgeInsetsDirectional get appBarActionPadding =>
      EdgeInsetsDirectional.only(end: insets.sm - _appBarIconInset);

  /// 应用栏动作按钮的图标在 48px 触控区内的内缩。
  static const double _appBarIconInset = 12;

  /// Text styles
  late final _Text text = _Text(scale);

  /// Animation Durations
  late final _Times times = _Times(disableAnimations);

  /// SnackBar 的停留时长。
  ///
  /// 刻意与 [times] 分开：动画时长在系统「移除动画」时被压到 1ms，把它当
  /// 停留时长会让提示刚滑出就消失。提示是给人读的，不随动效偏好
  /// 缩放，也不该复用动画令牌。
  final Duration snackBarDuration = const Duration(seconds: 3);

  /// 动效节奏（`Motion.*` 的时长），随 [disableAnimations] 压缩。
  ///
  /// 与 [times] 分工：[times] 是页面级缓动节奏，本组是 `Motion` 的固定
  /// 节奏。二者都必须在系统「移除动画」时归零，否则同一屏内会出现
  /// 「部分动画被抑制、部分完整播放」的不一致。
  late final _Motion motion = _Motion(disableAnimations);
}

class _Text(final double _scale) {
  /// 字体族声明已按 R6 全部移除。
  ///
  /// 移除依据：仓库未声明任何字体资源（`pubspec.yaml` 无 `fonts:` 块，仓库内
  /// 无 `.ttf`/`.otf` 文件）。原先声明的 Tenor / B612Mono / Cinzel /
  /// MaShanZheng / Yeseva / Raleway 六个族在所有平台均无法解析，实际生效的
  /// 均为平台默认字体。保留无法解析的族声明只会使代码与实际渲染不一致。
  ///
  /// 移除后的生效路径：由 `Material` 创建的
  /// `AnimatedDefaultTextStyle(style: theme.textTheme.bodyMedium)` 提供
  /// （`material.dart:476`）。`AppScaffold` 的
  /// `DefaultTextStyle(style: $styles.text.body)` 是整体替换上层样式、不与
  /// 之合并，其自身不含 `fontFamily`；且 `Material` 位于 `AppScaffold` 之下、
  /// 对 `Text` 更近，故该层仅对 `Material` 之外的 widget 生效（Hero 飞行等）。
  /// 实测：主题声明 `fontFamily` 时，`Scaffold` 内未显式指定 `style` 的
  /// `Text` 取到的即主题声明的族。
  ///
  /// [baseKern] 保留 `kern` 特性。依据：在 `flutter_test` 中以 `FontLoader`
  /// 装载 SDK 自带 Roboto、fontSize 40 的条件下逐字形比对 caret 位置，开启
  /// `kern` 使 23 个字形中的 22 个发生位移，最大位移约 15px。`h3` / `title2`
  /// 原先走 Tenor、不带该特性，故保留 [base] 与 [baseKern] 两个基底而不合并
  /// 为一个：任一方向的合并都会改变真实设备上的渲染结果。
  static const TextStyle base = TextStyle();

  static const TextStyle baseKern = TextStyle(
    fontFeatures: [FontFeature.enable('kern')],
  );

  late final TextStyle h3 = _createFont(
    base,
    sizePx: 24,
    heightPx: 36,
    weight: FontWeight.w600,
  );

  late final TextStyle title2 = _createFont(base, sizePx: 14, heightPx: 16.38);

  late final TextStyle body = _createFont(baseKern, sizePx: 16, heightPx: 26);
  late final TextStyle bodyBold = _createFont(
    baseKern,
    sizePx: 16,
    heightPx: 26,
    weight: FontWeight.w600,
  );
  late final TextStyle bodySmall = _createFont(
    baseKern,
    sizePx: 14,
    heightPx: 23,
  );
  late final TextStyle bodySmallBold = _createFont(
    baseKern,
    sizePx: 14,
    heightPx: 23,
    weight: FontWeight.w600,
  );

  late final TextStyle caption = _createFont(
    baseKern,
    sizePx: 14,
    heightPx: 20,
    weight: FontWeight.w500,
  ).copyWith(fontStyle: FontStyle.italic);

  late final TextStyle btn = _createFont(
    baseKern,
    sizePx: 14,
    weight: FontWeight.w500,
    spacingPc: 2,
    heightPx: 14,
  );

  /// 紧凑层级的行高比，取自 `bodySmall`（23/14）。
  static const double _denseLineHeightRatio = 23 / 14;

  /// 紧凑排版层级：详情页区块、卡片、列表条目等密集行使用。
  ///
  /// 与语义样式同源（同基底、同 kern），字号仍乘 [AppStyle.scale]。存在的
  /// 理由：语义层级在平板（`scale` 1.1/1.2）会整体放大，而逐处
  /// `copyWith(fontSize: N)` 的 N 不跟随，同一屏出现「标题放大、标签没放大」
  /// （#973）。角色固定后，密集行不再覆盖字号（R6）。
  ///
  /// 行高沿用 `bodySmall` 的 23/14 比例，按钮沿用 `btn` 的 1:1。迁移前同一
  /// 角色的字号本就不统一（10–14 混杂），收敛后手机上有几处 1px 级变化，
  /// 由 `video_info_view.png` 基线记录；平板上的变化是本次修复的目标。
  late final TextStyle labelDense = _createFont(
    baseKern,
    sizePx: 13,
    heightPx: 13 * _denseLineHeightRatio,
    weight: FontWeight.w600,
  );

  /// 紧凑层级的小号标签：回复作者、时长角标等。
  late final TextStyle labelDenseSmall = _createFont(
    baseKern,
    sizePx: 12,
    heightPx: 12 * _denseLineHeightRatio,
    weight: FontWeight.w600,
  );

  /// 紧凑层级的正文：简介、评论内容、条目副标题。
  late final TextStyle bodyDense = _createFont(
    baseKern,
    sizePx: 13,
    heightPx: 13 * _denseLineHeightRatio,
  );

  /// 紧凑层级的元信息：播放量、发布时间、计数。
  late final TextStyle metaDense = _createFont(
    baseKern,
    sizePx: 12,
    heightPx: 12 * _denseLineHeightRatio,
  );

  /// 压在封面之上的角标：来源徽标。
  late final TextStyle badgeDense = _createFont(
    baseKern,
    sizePx: 10,
    heightPx: 10 * _denseLineHeightRatio,
    weight: FontWeight.w600,
  );

  /// 紧凑按钮 / 胶囊标签。
  late final TextStyle buttonDense = _createFont(
    baseKern,
    sizePx: 12,
    weight: FontWeight.w500,
    spacingPc: 2,
    heightPx: 12,
  );

  /// 压在画面之上的小号按钮（清晰度胶囊等）。
  late final TextStyle buttonDenseSmall = _createFont(
    baseKern,
    sizePx: 10,
    weight: FontWeight.w500,
    spacingPc: 2,
    heightPx: 10,
  );

  TextStyle _createFont(
    TextStyle style, {
    required double sizePx,
    double? heightPx,
    double? spacingPc,
    FontWeight? weight,
  }) {
    sizePx *= _scale;
    if (heightPx != null) {
      heightPx *= _scale;
    }
    return style.copyWith(
      fontSize: sizePx,
      height: heightPx != null ? (heightPx / sizePx) : style.height,
      letterSpacing: spacingPc != null
          ? sizePx * spacingPc * 0.01
          : style.letterSpacing,
      fontWeight: weight,
    );
  }
}

@immutable
class const _Times(final bool disableAnimations) {
  final Duration fast = disableAnimations
      ? const Duration(milliseconds: 1)
      : const Duration(milliseconds: 300);
  final Duration med = disableAnimations
      ? const Duration(milliseconds: 1)
      : const Duration(milliseconds: 600);
  final Duration slow = disableAnimations
      ? const Duration(milliseconds: 1)
      : const Duration(milliseconds: 900);
  final Duration extraSlow = disableAnimations
      ? const Duration(milliseconds: 1)
      : const Duration(milliseconds: 1300);
  final Duration pageTransition = disableAnimations
      ? const Duration(milliseconds: 1)
      : const Duration(milliseconds: 200);
}

/// `Motion` 的固定节奏，按 [disableAnimations] 压缩。
///
/// 与 [_Times] 一致，开启「移除动画」时压到 1ms 而非删除动画：零时长会让
/// 部分隐式动画少走一帧，1ms 足以让首帧即达终态。曲线仍取 `Motion.easing*`，
/// 1ms 时长下曲线不影响可见结果。
@immutable
class const _Motion(final bool disableAnimations) {
  final Duration quick = disableAnimations
      ? const Duration(milliseconds: 1)
      : Motion.quick;
  final Duration standard = disableAnimations
      ? const Duration(milliseconds: 1)
      : Motion.standard;
  final Duration slow = disableAnimations
      ? const Duration(milliseconds: 1)
      : Motion.slow;
  final Duration extraSlow = disableAnimations
      ? const Duration(milliseconds: 1)
      : Motion.extraSlow;
}

@immutable
class const _Corners() {
  final double sm = 4;
  final double md = 8;
  final double lg = 32;
}

@immutable
class const _Insets(double scale) {
  this
    : xxs = 4 * scale,
      xs = 8 * scale,
      sm = 16 * scale,
      md = 24 * scale,
      lg = 32 * scale,
      xl = 48 * scale,
      xxl = 56 * scale,
      offset = 80 * scale;

  final double xxs;
  final double xs;
  final double sm;
  final double md;
  final double lg;
  final double xl;
  final double xxl;
  final double offset;
}
