import 'package:alchemist/alchemist.dart';
import 'package:app/feature/not_found/not_found_screen.dart';
import 'package:app/l10n/localization_file/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'golden_font.dart';

/// 主操作落点由路由层注入；golden 只验证渲染，故 no-op。
void _noop() {}

void main() {
  group('NotFoundScreen golden', () {
    goldenTest(
      'renders sanitized variants',
      fileName: 'not_found_screen',
      // bili 用 material_ui 这个 fork，自带 MaterialApp/ThemeData；alchemist
      // 内置脚手架用的是 Flutter material，树必须用 fork 的 app 包，否则
      // MaterialLocalizations 找不到。
      pumpWidget: (tester, widget) async {
        await loadGoldenFont();
        await tester.pumpWidget(
          MaterialApp(
            theme: goldenTestTheme(),
            home: Scaffold(body: Center(child: widget)),
          ),
        );
        await tester.pump();
      },
      builder: () => GoldenTestGroup(
        columns: 1,
        // NotFoundScreen 自带 Scaffold+AppBar，需要宽度上界；竖排三个场景。
        scenarioConstraints: const BoxConstraints(
          maxWidth: 360,
          maxHeight: 600,
        ),
        children: [
          GoldenTestScenario(
            name: 'plain uri and path',
            child: NotFoundScreen(
              uri: 'https://example.com/missing',
              path: '/missing',
              // 基线烤的是英文文案；注入英文实现而不是装配 l10n delegate。
              l10n: AppLocalizationsEn(),
              // 主操作落点由路由层注入；这里只看渲染，故 no-op。
              onGoHome: _noop,
            ),
          ),
          // query 参数值必须被遮蔽成 REDACTED：这是 404 页防凭据外泄的唯一
          // 手段，遮蔽失效会直接体现在像素上（token 明文出现）。
          GoldenTestScenario(
            name: 'query params redacted',
            child: NotFoundScreen(
              uri: 'https://example.com/missing?token=[REDACTED]',
              path: '/missing',
              l10n: AppLocalizationsEn(),
              onGoHome: _noop,
            ),
          ),
          // 控制字符被 sanitize 剥掉后不应换行或留出空段。
          GoldenTestScenario(
            name: 'control characters stripped',
            child: NotFoundScreen(
              uri: 'https://example.com/missing\n',
              path: '/missing\nnested',
              l10n: AppLocalizationsEn(),
              onGoHome: _noop,
            ),
          ),
        ],
      ),
    );
  });
}
