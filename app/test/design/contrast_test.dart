import 'package:app/design/design.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// G2 对比度门禁（规范 §4/G2）。
///
/// 断言 [BrandPalette] 中所有前景/背景角色对在实际渲染中达到的 WCAG 对比度
/// 不低于规范约定的门槛：正文文字 ≥ [Contrast.aaText]，图形/指示器 ≥
/// [Contrast.aaNonText]。门槛与取值方案见品牌色板注释（P3 方案 B）。
void main() {
  final light = AppColors(BrandPalette.of(Brightness.light));
  final dark = AppColors(BrandPalette.of(Brightness.dark));

  test('light palette clears WCAG AA on all text roles (≥ 4.5:1)', () {
    final scheme = appThemeData(light).colorScheme;
    final surface = light.surface;
    final pairs = [
      ('accentText 压 surface', Contrast.ratio(light.accentText, surface)),
      (
        'onAccentFill 压 accentFill',
        Contrast.ratio(light.onAccentFill, light.accentFill),
      ),
      ('errorText 压 surface', Contrast.ratio(light.errorText, surface)),
      ('onSurface 压 surface', Contrast.ratio(scheme.onSurface, surface)),
      (
        'onSurfaceVariant 压 surface',
        Contrast.ratio(scheme.onSurfaceVariant, surface),
      ),
      (
        'onPrimaryContainer 压 primaryContainer',
        Contrast.ratio(scheme.onPrimaryContainer, scheme.primaryContainer),
      ),
    ];
    for (final (label, r) in pairs) {
      expect(
        r,
        greaterThanOrEqualTo(Contrast.aaText),
        reason: '亮 $label 实际 ${r.toStringAsFixed(2)}:1',
      );
    }
  });

  test('light palette clears WCAG AA on all graphic roles (≥ 3.0:1)', () {
    final scheme = appThemeData(light).colorScheme;
    final surface = light.surface;
    final pairs = [
      ('accentFill 压 surface', Contrast.ratio(light.accentFill, surface)),
      ('primary 压 surface', Contrast.ratio(scheme.primary, surface)),
      ('secondary 压 surface', Contrast.ratio(scheme.secondary, surface)),
      ('outline 压 surface', Contrast.ratio(scheme.outline, surface)),
    ];
    for (final (label, r) in pairs) {
      expect(
        r,
        greaterThanOrEqualTo(Contrast.aaNonText),
        reason: '亮 $label 实际 ${r.toStringAsFixed(2)}:1',
      );
    }
  });

  test(
    'accentText is darker than accentFill, so text clears what graphics cannot',
    () {
      // R2.1 分档的回归守卫：两个角色同值时，accentFill 的 3.0:1 门槛会把
      // 只有 4.0:1 的值放行，文字档就没人管了。此处锁住「亮色下 accentText
      // 必须比 accentFill 深」——分档一旦被合并，这条先于对比度断言报错。
      expect(
        light.accentText.computeLuminance(),
        lessThan(light.accentFill.computeLuminance()),
        reason:
            '亮色 accentText ${light.accentText.toARGB32()} 须深于 '
            'accentFill ${light.accentFill.toARGB32()}',
      );
      // 暗色下 accent 本身 8.68:1，两档同值是有意的。
      expect(dark.accentText, dark.accentFill);
    },
  );

  test('dark palette clears WCAG AA on all text roles (≥ 4.5:1)', () {
    final scheme = appThemeData(dark).colorScheme;
    final surface = dark.surface;
    final pairs = [
      ('accentText 压 surface', Contrast.ratio(dark.accentText, surface)),
      (
        'onAccentFill 压 accentFill',
        Contrast.ratio(dark.onAccentFill, dark.accentFill),
      ),
      ('errorText 压 surface', Contrast.ratio(dark.errorText, surface)),
      ('onSurface 压 surface', Contrast.ratio(scheme.onSurface, surface)),
      (
        'onSurfaceVariant 压 surface',
        Contrast.ratio(scheme.onSurfaceVariant, surface),
      ),
      (
        'onPrimaryContainer 压 primaryContainer',
        Contrast.ratio(scheme.onPrimaryContainer, scheme.primaryContainer),
      ),
    ];
    for (final (label, r) in pairs) {
      expect(
        r,
        greaterThanOrEqualTo(Contrast.aaText),
        reason: '暗 $label 实际 ${r.toStringAsFixed(2)}:1',
      );
    }
  });

  test('dark palette clears WCAG AA on all graphic roles (≥ 3.0:1)', () {
    final scheme = appThemeData(dark).colorScheme;
    final surface = dark.surface;
    final pairs = [
      ('primary 压 surface', Contrast.ratio(scheme.primary, surface)),
      ('secondary 压 surface', Contrast.ratio(scheme.secondary, surface)),
      ('outline 压 surface', Contrast.ratio(scheme.outline, surface)),
    ];
    for (final (label, r) in pairs) {
      expect(
        r,
        greaterThanOrEqualTo(Contrast.aaNonText),
        reason: '暗 $label 实际 ${r.toStringAsFixed(2)}:1',
      );
    }
  });

  test(
    'scrim carries a light foreground above WCAG AA in both brightnesses',
    () {
      for (final (name, c) in [('light', light), ('dark', dark)]) {
        final ratio = Contrast.ratio(c.onScrim, c.scrim);
        expect(
          ratio,
          greaterThanOrEqualTo(Contrast.aaText),
          reason: '$name onScrim 压 scrim 实际 ${ratio.toStringAsFixed(2)}:1',
        );
      }
    },
  );

  test('pressed state layer keeps card text at WCAG AA', () {
    // 卡片（VideoCard / 直播卡片 / 搜索结果）的按压反馈来自 `InkWell`：
    // highlightColor 在按住期间铺满表面，splashColor 的波纹同时在同一表面上
    // 展开，两者会重叠。状态层必须**叠加**在卡片底色之上（R2.5），单层与
    // 叠加两种情形都要满足文本门槛。
    for (final (name, colors) in [('light', light), ('dark', dark)]) {
      final theme = appThemeData(colors);
      final scheme = theme.colorScheme;
      final surface = scheme.surfaceContainerLow;
      final pressed = Color.alphaBlend(theme.highlightColor, surface);
      final rippled = Color.alphaBlend(theme.splashColor, pressed);

      expect(
        theme.highlightColor.a,
        lessThan(1),
        reason: '$name highlight must be translucent, not replace the surface',
      );
      expect(
        theme.splashColor,
        theme.highlightColor,
        reason: '$name splash and highlight share one state layer',
      );
      expect(
        pressed,
        isNot(surface),
        reason: '$name pressed state must tint the surface',
      );

      for (final (label, foreground) in [
        ('onSurface', scheme.onSurface),
        ('onSurfaceVariant', scheme.onSurfaceVariant),
      ]) {
        for (final (state, background) in [
          ('pressed', pressed),
          ('pressed under splash', rippled),
        ]) {
          final ratio = Contrast.ratio(foreground, background);
          expect(
            ratio,
            greaterThanOrEqualTo(Contrast.aaText),
            reason: '$name $state $label actual ${ratio.toStringAsFixed(2)}:1',
          );
        }
      }
    }
  });

  test('navigation surface is visibly raised and still carries text', () {
    // #1080：底栏需要独立于页面底的色阶。断言抬升方向、层级幅度与文字
    // 对比度三条同时成立——只断言「不等于 surface」会把任意偏差都放行。
    for (final (name, colors) in [('light', light), ('dark', dark)]) {
      final scheme = colors.scheme;
      final navigation = colors.navigationSurface;
      final surface = scheme.surface;

      final step = Contrast.ratio(navigation, surface);
      expect(
        step,
        greaterThan(1.05),
        reason: '$name contrast step too weak: ${step.toStringAsFixed(3)}:1',
      );
      expect(
        step,
        lessThan(1.35),
        reason: '$name contrast step too strong: ${step.toStringAsFixed(3)}:1',
      );

      // 抬升方向：亮色下更深、暗色下更浅，与亮度无关地向上抬一层。
      final navigationLuminance = navigation.computeLuminance();
      final surfaceLuminance = surface.computeLuminance();
      expect(
        navigationLuminance,
        scheme.brightness == Brightness.light
            ? lessThan(surfaceLuminance)
            : greaterThan(surfaceLuminance),
        reason: '$name nav surface should sit above the page surface',
      );

      for (final (label, foreground) in [
        ('onSurface', scheme.onSurface),
        ('onSurfaceVariant', scheme.onSurfaceVariant),
      ]) {
        expect(
          Contrast.ratio(foreground, navigation),
          greaterThanOrEqualTo(Contrast.aaText),
          reason: '$name $label falls below AA on the nav surface',
        );
      }
      final indicator = Color.alphaBlend(
        colors.navigationIndicator,
        navigation,
      );
      expect(
        Contrast.ratio(indicator, navigation),
        lessThan(1.6),
        reason: '$name selected indicator is too strong for a soft pill',
      );
      expect(
        Contrast.ratio(colors.navigationSelectedForeground, indicator),
        greaterThanOrEqualTo(Contrast.aaText),
        reason: '$name selected foreground falls below AA on the pill',
      );
    }
  });

  test('navigation surface keeps the highest lift that still clears AA', () {
    final base = BrandPalette.of(Brightness.light);
    final surface = base.scheme.surface;

    // 85% 处的弱化文字：6% 抬升约 4.47:1 不达标，5% 约 4.53:1 达标。
    // 实现应选 5%，而不是直接退回页面底。
    final text = Color.lerp(surface, base.scheme.onSurface, 0.85)!;
    final scheme = base.scheme.copyWith(onSurfaceVariant: text);
    final colors = AppColors(BrandPalette.fromScheme(scheme, base: base));
    final navigation = colors.navigationSurface;
    final fixed = Color.lerp(surface, scheme.onSurface, 0.06)!;

    expect(
      Contrast.ratio(scheme.onSurfaceVariant, fixed),
      lessThan(Contrast.aaText),
      reason: 'precondition: fixed 6% must fall below AA',
    );
    expect(
      Contrast.ratio(scheme.onSurfaceVariant, navigation),
      greaterThanOrEqualTo(Contrast.aaText),
      reason: 'label contrast still below AA after backoff',
    );
    expect(navigation, isNot(surface));
    expect(Contrast.ratio(navigation, surface), greaterThan(1.0));
    expect(
      Contrast.ratio(navigation, surface),
      lessThan(Contrast.ratio(fixed, surface)),
    );
  });

  test(
    'navigation surface falls back to the scheme container, not the page',
    () {
      final base = BrandPalette.of(Brightness.light);
      final surface = base.scheme.surface;

      // 弱化文字在页面底上已不足 4.5:1：抬升只会让亮色底更深、对比更低。
      // 此时应退回色板自带的 surfaceContainer（M3 底栏默认承载面），而不是
      // 把底栏抹成页面底色。
      final weakText = Color.lerp(surface, base.scheme.onSurface, 0.8)!;
      final container = Colors.white;
      final scheme = base.scheme.copyWith(
        surfaceContainer: container,
        onSurfaceVariant: weakText,
      );
      final colors = AppColors(BrandPalette.fromScheme(scheme, base: base));
      final navigation = colors.navigationSurface;

      expect(
        Contrast.ratio(weakText, surface),
        lessThan(Contrast.aaText),
        reason: 'precondition: the page surface cannot carry the weak text',
      );
      expect(navigation, container);
      expect(navigation, isNot(surface));
      expect(
        Contrast.ratio(scheme.onSurfaceVariant, navigation),
        greaterThanOrEqualTo(Contrast.aaText),
      );
    },
  );

  test('navigation theme uses one accent foreground for icon and label', () {
    for (final (name, colors) in [('light', light), ('dark', dark)]) {
      final theme = appThemeData(colors);
      final scheme = theme.colorScheme;
      final selected = colors.navigationSelectedForeground;

      expect(
        theme.navigationBarTheme.indicatorColor,
        colors.navigationIndicator,
        reason: '$name bar indicator must be the shared soft pill',
      );
      expect(
        theme.navigationRailTheme.indicatorColor,
        colors.navigationIndicator,
        reason: '$name rail indicator must match the bar',
      );
      expect(
        theme.navigationBarTheme.backgroundColor,
        colors.navigationSurface,
      );
      expect(
        theme.navigationRailTheme.backgroundColor,
        colors.navigationSurface,
      );

      for (final states in [
        <WidgetState>{WidgetState.selected},
        <WidgetState>{},
      ]) {
        final isSelected = states.contains(WidgetState.selected);
        final expected = isSelected ? selected : scheme.onSurfaceVariant;
        expect(
          theme.navigationBarTheme.iconTheme!.resolve(states)!.color,
          expected,
          reason: '$name bar icon color (selected: $isSelected)',
        );
        expect(
          theme.navigationBarTheme.labelTextStyle!.resolve(states)!.color,
          expected,
          reason: '$name bar label color (selected: $isSelected)',
        );
      }

      expect(theme.navigationRailTheme.selectedIconTheme!.color, selected);
      expect(
        theme.navigationRailTheme.unselectedIconTheme!.color,
        scheme.onSurfaceVariant,
      );
      expect(theme.navigationRailTheme.selectedLabelTextStyle!.color, selected);
      expect(
        theme.navigationRailTheme.unselectedLabelTextStyle!.color,
        scheme.onSurfaceVariant,
      );
    }
  });

  test('navigation roles follow the scheme accent under a dynamic palette', () {
    final base = BrandPalette.of(Brightness.light);
    final scheme = base.scheme.copyWith(primary: base.scheme.tertiary);
    final colors = AppColors(BrandPalette.fromScheme(scheme, base: base));

    expect(colors.navigationIndicator, scheme.primary.withValues(alpha: 0.12));

    final navigation = colors.navigationSurface;
    final pill = Color.alphaBlend(colors.navigationIndicator, navigation);
    expect(Contrast.ratio(pill, navigation), lessThan(1.6));
    expect(
      Contrast.ratio(colors.navigationSelectedForeground, pill),
      greaterThanOrEqualTo(Contrast.aaText),
    );
  });

  test('selected foreground moves away from a mid-tone pill', () {
    // 中灰底：accentText 压 surface 达标，但压胶囊会跌破 AA；此时压暗只会
    // 更低，必须朝更亮的一端调。
    final base = BrandPalette.of(Brightness.dark);
    final scheme = base.scheme.copyWith(
      surface: const Color(0xFF4A4A4A),
      surfaceContainer: const Color(0xFF4A4A4A),
      onSurfaceVariant: const Color(0xFFE0E0E0),
      primary: const Color(0xFF888888),
    );
    final colors = AppColors(BrandPalette.fromScheme(scheme, base: base));
    final pill = Color.alphaBlend(
      colors.navigationIndicator,
      colors.navigationSurface,
    );
    final foreground = colors.navigationSelectedForeground;

    expect(
      Contrast.ratio(colors.accentText, pill),
      lessThan(Contrast.aaText),
      reason: 'precondition: the accent text cannot carry the pill',
    );
    expect(
      Contrast.ratio(foreground, pill),
      greaterThanOrEqualTo(Contrast.aaText),
    );
    expect(
      HSLColor.fromColor(foreground).lightness,
      greaterThan(HSLColor.fromColor(colors.accentText).lightness),
    );
  });

  test('accentText is recomputed for a surface the brand value cannot carry', () {
    // `BrandPalette.fromScheme` 的保证：accentText 压**它将要用的那个** surface
    // 达 4.5:1。系统色板不受我们控制，若它给的 primary/surface 组合让品牌
    // accentText 压不住（这里故意给亮色标记 + 深色底的不匹配组合），必须
    // 重算而不是沿用。
    //
    // 说明范围：对「亮度标记与底色深浅一致」的正常系统色板，沿用品牌
    // accentText 本就够（暗色 #EFA97C 压深底 8.68:1、亮色 #9D4E1A 压近白底
    // 5.94:1），重算是防御性的；本条钉的是那条防御确实生效。
    final base = BrandPalette.of(Brightness.light);
    // error 也要换成压不住这块底色的暗红：沿用品牌 error（亮红）时它在新
    // 底色上已有 5.33:1，断言会在「根本没重算」的情况下照样通过。
    final mismatched = base.scheme.copyWith(
      surface: const Color(0xFF141218),
      error: const Color(0xFF5B1F1A),
    );

    // 前提：不匹配时品牌值确实不达标，否则本测试证明不了任何东西。
    expect(
      Contrast.ratio(base.accentText, mismatched.surface),
      lessThan(Contrast.aaText),
      reason: '探针前提：品牌 accentText 压该底色应不达标',
    );
    expect(
      Contrast.ratio(mismatched.error, mismatched.surface),
      lessThan(Contrast.aaText),
      reason: '探针前提：原始 error 压该底色应不达标',
    );

    final derived = BrandPalette.fromScheme(mismatched, base: base);
    expect(
      Contrast.ratio(derived.accentText, mismatched.surface),
      greaterThanOrEqualTo(Contrast.aaText),
      reason:
          '重算后实际 '
          '${Contrast.ratio(derived.accentText, mismatched.surface).toStringAsFixed(2)}:1',
    );
    // errorText 走同一条重算路径，同样必须压住新底色。
    expect(
      Contrast.ratio(derived.errorText, mismatched.surface),
      greaterThanOrEqualTo(Contrast.aaText),
      reason:
          '重算后实际 '
          '${Contrast.ratio(derived.errorText, mismatched.surface).toStringAsFixed(2)}:1',
    );
    // 其余角色照旧跟随/沿用：色板角色取新的，承载面角色取品牌的。
    expect(derived.scheme.primary, mismatched.primary);
    expect(derived.scrim, base.scrim);
    expect(derived.onSurfaceStrong, base.onSurfaceStrong);
  });

  test(
    'accentText picks the workable direction when primary is at a bound',
    () {
      // 白色 primary 配中灰 #999999 surface：单方向调整会判定"底色不算浅"
      // 而走提亮方向，白色提不亮 → 返回白色，仅 2.85:1；黑色压同一底色
      // 7.37:1。fallback 改为「取黑白中对比度更高者」才拿得到达标色。
      final scheme = BrandPalette.of(Brightness.light).scheme
          .copyWith(primary: Colors.white, surface: const Color(0xFF999999));

      expect(
        Contrast.ratio(Colors.white, scheme.surface),
        lessThan(Contrast.aaText),
        reason: '前提：白色压该底色 2.85:1 不达标',
      );

      final derived = BrandPalette.fromScheme(
        scheme,
        base: BrandPalette.of(Brightness.light),
      );
      final ratio = Contrast.ratio(derived.accentText, scheme.surface);
      expect(
        ratio,
        greaterThanOrEqualTo(Contrast.aaText),
        reason: '实际 ${ratio.toStringAsFixed(2)}:1',
      );
      // 与白色同值即说明 fallback 仍按"底色深就退回白"取值。
      expect(derived.accentText, isNot(Colors.white));
    },
  );

  test('accentText keeps the system hue instead of collapsing to black', () {
    // 两方向循环的职责：primary 接近白但不是纯白时，压暗方向能找到一个
    // 保留色相的达标色；单方向会一路提亮撞上界，fallback 只能给纯黑，
    // 把系统色相丢掉。
    final scheme = BrandPalette.of(Brightness.light).scheme.copyWith(
      primary: const Color(0xFFFFF0F0),
      surface: const Color(0xFF999999),
    );
    final derived = BrandPalette.fromScheme(
      scheme,
      base: BrandPalette.of(Brightness.light),
    );

    expect(
      Contrast.ratio(derived.accentText, scheme.surface),
      greaterThanOrEqualTo(Contrast.aaText),
      reason:
          '实际 '
          '${Contrast.ratio(derived.accentText, scheme.surface).toStringAsFixed(2)}:1',
    );
    // 纯黑是 fallback 的产物，说明压暗方向没被尝试。
    expect(derived.accentText, isNot(Colors.black));
    // 纯黑/纯白饱和度为 0；保留色相则大于 0。
    expect(
      HSLColor.fromColor(derived.accentText).saturation,
      greaterThan(0.0),
      reason: '应保留 primary 的色相，实际 ${derived.accentText.toARGB32()}',
    );
  });
}
