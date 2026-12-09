import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// UI 层（`lib/ui/`）不得依赖 Feature 层（`lib/feature/`）。
///
/// 依赖方向是 Feature → UI → Design/Foundation：`ui/` 里的组件被多个 feature
/// 复用，一旦它反过来 import 某个 feature 的内部实现，复用方就被钉死在那条
/// feature 的目录结构上（#979 的 `LiveRoomCard` 曾直接依赖
/// `feature/live/widgets/live_cover_badges.dart`）。纯展示组件应下沉到 `ui/`，
/// 业务决策留在 feature 里，通过参数或展示模型传进来。
///
/// 只看 import/export 指令行，不看注释：注释里提到 `feature/` 不应触发失败。
/// 传递依赖不在判据内：`$styles` 经 `main.dart` 重新导出，而 `main.dart` 还
/// import 了 feature/providers，所以 UI 组件应直接从 `app_scaffold.dart` 取
/// `$styles`，不要把启动装配链带进来。
const _uiRoot = 'lib/ui';

void main() {
  group('UI 层依赖方向', () {
    test('lib/ui 不得依赖 lib/feature', () {
      final dir = Directory(_uiRoot);
      if (!dir.existsSync()) {
        fail(
          '找不到 $_uiRoot 目录（工作目录 ${Directory.current.path}）。'
          '门禁必须以包根为工作目录运行。',
        );
      }

      final dartFiles =
          dir
              .listSync(recursive: true)
              .whereType<File>()
              .where((f) => f.path.endsWith('.dart'))
              .toList()
            ..sort((a, b) => a.path.compareTo(b.path));
      if (dartFiles.isEmpty) fail('$_uiRoot 下没有 .dart 文件，扫描没有覆盖任何代码。');

      final offenders = <String>[];
      for (final file in dartFiles) {
        final path = file.path.replaceAll(r'\', '/');
        for (final line in file.readAsLinesSync()) {
          final directive = line.trimLeft();
          if (!directive.startsWith('import ') &&
              !directive.startsWith('export ')) {
            continue;
          }
          if (directive.contains('/feature/') ||
              directive.contains('package:app/feature/')) {
            offenders.add('$path: $directive');
          }
        }
      }

      expect(
        offenders,
        isEmpty,
        reason:
            'UI layer must not depend on the Feature layer. Move the shared '
            'presentation widget down into app/lib/ui/ and keep business '
            'decisions in the feature, passing them in as parameters. '
            'Offending imports:\n${offenders.join('\n')}',
      );
    });
  });
}
