import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:flutter_test/flutter_test.dart';

/// 共享模块（`lib/player/`）的依赖护栏。
///
/// 共享模块被多个 Feature 复用，只能向下依赖：它不得 import 某个 Feature、
/// Routing 或 composition-root Providers，否则会形成
/// `feature → shared → feature` 的反向边和潜在循环。
/// `feature_dependency_test.dart` 只扫描 `lib/feature/`，看不到这条边。
///
/// 应用内目标按允许清单判定，与 `app/docs/ui-boundaries.md` 的
/// `player/` 允许依赖一致；具体平台来源包单独拒绝。
const _sharedModules = ['lib/player'];

/// 共享模块允许依赖的应用内目录，模块自身也在其中。
const _allowedAppPrefixes = {
  'lib/player',
  'lib/ui',
  'lib/design',
  'lib/l10n',
  'lib/datastore',
  'lib/data/model',
};

/// 共享模块允许依赖的单个应用内文件（`$styles` 等入口约定）。
const _allowedAppFiles = {'lib/main.dart'};

const _forbiddenPackages = <String, String>{
  'bilibili': 'Bilibili platform package',
  'youtube': 'YouTube platform package',
};

void main() {
  test('shared modules only depend downwards', () {
    final errors = <String>[];
    for (final module in _sharedModules) {
      final root = Directory(module);
      if (!root.existsSync()) fail('Missing $module');
      final files = root
          .listSync(recursive: true)
          .whereType<File>()
          .where((file) => file.path.endsWith('.dart'))
          .toList();
      if (files.isEmpty) fail('$module has no Dart files');
      for (final file in files) {
        final path = file.path.replaceAll(r'\', '/');
        for (final violation in _forbiddenImports(
          file.readAsStringSync(),
          path,
        )) {
          errors.add(
            '$path:${violation.line} -> ${violation.uri} (${violation.label})',
          );
        }
      }
    }

    expect(
      errors,
      isEmpty,
      reason:
          'lib/player/ is shared by several features, so it may only import '
          'lib/player/, lib/ui/, lib/design/, lib/l10n/, lib/datastore/, '
          'lib/data/model/ and lib/main.dart from the app. Move the '
          'feature-specific or data-access part back into that layer.\n'
          '${errors.join('\n')}',
    );
  });

  group('import scanning', () {
    test('flags feature, routing and provider imports', () {
      final violations = _forbiddenImports(
        "import '../feature/live/live_screen.dart';\n"
            "import '../routing/navigation_callbacks.dart';\n"
            "import '../providers/media_sources_provider.dart';",
        'lib/player/controller.dart',
      ).toList();

      expect(violations.map((violation) => violation.label).toList(), [
        'app-local dependency outside the allowlist: '
            'lib/feature/live/live_screen.dart',
        'app-local dependency outside the allowlist: '
            'lib/routing/navigation_callbacks.dart',
        'app-local dependency outside the allowlist: '
            'lib/providers/media_sources_provider.dart',
      ]);
    });

    test('flags data access modules outside the allowlist', () {
      final violations = _forbiddenImports(
        "import '../database/app_database.dart';\n"
            "import '../data/repository/local_library_repository.dart';",
        'lib/player/controller.dart',
      ).toList();

      expect(violations.map((violation) => violation.label).toList(), [
        'app-local dependency outside the allowlist: '
            'lib/database/app_database.dart',
        'app-local dependency outside the allowlist: '
            'lib/data/repository/local_library_repository.dart',
      ]);
    });

    test('flags platform source packages', () {
      final violations = _forbiddenImports(
        "import 'package:bilibili/bilibili.dart';\n"
            "import 'package:youtube/youtube.dart';",
        'lib/player/controller.dart',
      ).toList();

      expect(violations.map((violation) => violation.label).toList(), [
        'Bilibili platform package',
        'YouTube platform package',
      ]);
    });

    test('flags package:app imports that reach a feature', () {
      final violations = _forbiddenImports(
        "import 'package:app/player/../feature/video/video_screen.dart';",
        'lib/player/controller.dart',
      ).toList();

      expect(
        violations.single.label,
        'app-local dependency outside the allowlist: '
        'lib/feature/video/video_screen.dart',
      );
    });

    test('flags relative imports that escape lib', () {
      final violations = _forbiddenImports(
        "import '../../../packages/bilibili/lib/bilibili.dart';",
        'lib/player/controller.dart',
      ).toList();

      expect(violations.single.label, startsWith('relative import escapes'));
    });

    test('checks conditional import alternatives', () {
      final violations = _forbiddenImports(
        "import 'stub.dart' if (dart.library.io) '../feature/io.dart';",
        'lib/player/controller.dart',
      ).toList();

      expect(violations.single.uri, '../feature/io.dart');
    });

    test('allows the documented app-local dependencies', () {
      final violations = _forbiddenImports(
        "import '../design/design.dart';\n"
            "import '../l10n/localization_file/app_localizations.dart';\n"
            "import '../datastore/preferences_data_source.dart';\n"
            "import '../ui/common/loading_list_scaffold.dart';\n"
            "import '../data/model/media_source_definition.dart';\n"
            "import '../main.dart';\n"
            "import 'danmaku/danmaku_painter.dart';",
        'lib/player/settings.dart',
      );

      expect(violations, isEmpty);
    });

    test('allows external packages and dart libraries', () {
      final violations = _forbiddenImports(
        "import 'dart:async';\n"
            "import 'package:data/data.dart';\n"
            "import 'package:flutter/widgets.dart';\n"
            "import 'package:media_kit/media_kit.dart';",
        'lib/player/settings.dart',
      );

      expect(violations, isEmpty);
    });
  });
}

class const _ImportViolation(
  final String uri,
  final int line,
  final String label,
);

Iterable<_ImportViolation> _forbiddenImports(
  String source,
  String sourcePath,
) sync* {
  final result = parseString(
    content: source,
    path: sourcePath,
    throwIfDiagnostics: false,
  );
  if (result.errors.isNotEmpty) {
    throw FormatException(
      'Failed to parse $sourcePath: ${result.errors.first.message}',
    );
  }

  for (final directive in result.unit.directives) {
    final uris = <String>[];
    if (directive is NamespaceDirective) {
      uris.addAll(_directiveUris(directive));
    } else if (directive is PartDirective) {
      final uri = directive.uri.stringValue;
      if (uri != null) uris.add(uri);
    } else {
      continue;
    }

    final line = result.lineInfo.getLocation(directive.offset).lineNumber;
    for (final uri in uris) {
      final label = _labelFor(uri, sourcePath);
      if (label != null) {
        yield _ImportViolation(uri, line, label);
      }
    }
  }
}

String? _labelFor(String uri, String sourcePath) {
  final decoded = _decodePath(uri);
  if (decoded.startsWith('dart:')) return null;
  if (decoded.startsWith('package:')) {
    final package = decoded.substring('package:'.length).split('/').first;
    final forbidden = _forbiddenPackages[package];
    if (forbidden != null) return forbidden;
    if (package != 'app') return null;
  }

  final target = _normalizeImport(sourcePath, decoded);
  if (!target.startsWith('lib/')) {
    return 'relative import escapes lib/: $target';
  }
  if (_allowedAppFiles.contains(target)) return null;
  if (_allowedAppPrefixes.any(
    (prefix) => target == prefix || target.startsWith('$prefix/'),
  )) {
    return null;
  }
  return 'app-local dependency outside the allowlist: $target';
}

List<String> _directiveUris(NamespaceDirective directive) {
  final uris = <String>[];
  final main = directive.uri.stringValue;
  if (main != null) uris.add(main);
  for (final configuration in directive.configurations) {
    final alternative = configuration.uri.stringValue;
    if (alternative != null) uris.add(alternative);
  }
  return uris;
}

String _normalizeImport(String sourcePath, String uri) {
  const packagePrefix = 'package:app/';
  if (uri.startsWith(packagePrefix)) {
    return _normalizeSegments(['lib'], uri.substring(packagePrefix.length));
  }
  if (uri.startsWith('/') || uri.contains(':')) return uri;

  final base = sourcePath.split('/')..removeLast();
  return _normalizeSegments(base, uri);
}

String _decodePath(String path) {
  return path
      .split('/')
      .map((segment) {
        try {
          return Uri.decodeComponent(segment);
        } on ArgumentError {
          return segment;
        } on FormatException {
          return segment;
        }
      })
      .join('/');
}

String _normalizeSegments(List<String> base, String relative) {
  final segments = <String>[...base];
  for (final segment in relative.split('/')) {
    if (segment.isEmpty || segment == '.') continue;
    if (segment == '..') {
      if (segments.isNotEmpty) segments.removeLast();
    } else {
      segments.add(segment);
    }
  }
  return segments.join('/');
}
