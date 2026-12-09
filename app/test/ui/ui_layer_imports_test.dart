import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 共享 UI 层（`lib/ui/`）不得依赖 Feature 层（`lib/feature/`）。
///
/// 依赖方向固定为 Feature → UI → Design/Foundation。`ui/` 一旦反向 import
/// `feature/`，共享组件就被绑定到某个具体业务场景，复用与分层调整都会变难
/// （#979）。这条护栏把一次人工排查固化成可持续的检查。
void main() {
  test('shared UI layer never imports from the feature layer', () {
    final offenders = <String>[];
    final directive = RegExp(
      r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''',
      multiLine: true,
    );
    final relativeFeature = RegExp(r'^(?:\.\./)+feature/');

    for (final entity in Directory('lib/ui').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final path = entity.path.replaceAll(r'\', '/');
      for (final match in directive.allMatches(entity.readAsStringSync())) {
        final uri = match.group(1)!;
        if (relativeFeature.hasMatch(uri) ||
            uri.startsWith('package:app/feature/')) {
          offenders.add('$path -> $uri');
        }
      }
    }

    expect(
      offenders,
      isEmpty,
      reason:
          'The shared UI layer (lib/ui/) must not import from lib/feature/. '
          'Move the widget into lib/ui/ or pass a display model instead.',
    );
  });
}
