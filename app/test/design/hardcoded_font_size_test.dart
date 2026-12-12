import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 字号只能来自 `$styles.text`（R6）。
///
/// 逐处 `copyWith(fontSize: N)` 的 N 不乘 `AppStyle.scale`：平板（scale
/// 1.1/1.2）上语义层级整体放大，这些字面量原地不动，同一屏出现「标题放大、
/// 标签没放大」（#973）。密集行改用 `labelDense` / `bodyDense` 等 token，
/// 由本测试守住不再退回字面量。
///
/// 两处豁免：
/// - `design/app_style.dart` 是 token 的定义处；
/// - `app.dart` 的启动失败屏用等宽字体输出异常文本，属日志/错误类文案，
///   不参与排版体系。
const _allowed = {'app.dart', 'app_style.dart'};

final _fontSize = RegExp(r'fontSize:\s*[0-9]');

void main() {
  test('app/lib 不含 fontSize 数值字面量', () {
    final offenders = <String>[];

    for (final entity in Directory('lib').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final name = entity.uri.pathSegments.last;
      if (_allowed.contains(name)) continue;

      final lines = entity.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        // 注释里的示例不算。
        if (line.trimLeft().startsWith('//')) continue;
        if (_fontSize.hasMatch(line)) {
          offenders.add('${entity.path}:${i + 1}: ${line.trim()}');
        }
      }
    }

    expect(
      offenders,
      isEmpty,
      reason:
          'Font sizes must come from \$styles.text tokens. Add a token in '
          'app_style.dart instead of overriding fontSize.',
    );
  });
}
