import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:flutter_test/flutter_test.dart';

/// 共享模块（`lib/player/`）的依赖护栏。
///
/// 共享模块被多个 Feature 复用，只能向下依赖。它一旦 import 某个 Feature、
/// Routing 或 composition-root Providers，就会形成
/// `feature → shared → feature` 的反向边和潜在循环。
/// `feature_dependency_test.dart` 只扫描 `lib/feature/`，看不到这条边。
const _sharedModules = ['lib/player'];

const _forbiddenPrefixes = <String, String>{
  'lib/feature': 'Feature',
  'lib/routing': 'Routing',
  'lib/providers': 'composition-root Providers',
};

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
          'lib/player/ is shared by several features, so it must not import '
          'lib/feature/, lib/routing/, lib/providers/ or a platform source '
          'package. Move the feature-specific part back into that feature.\n'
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
        'Feature',
        'Routing',
        'composition-root Providers',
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

      expect(violations.single.label, 'Feature');
    });

    test('checks conditional import alternatives', () {
      final violations = _forbiddenImports(
        "import 'stub.dart' if (dart.library.io) '../feature/io.dart';",
        'lib/player/controller.dart',
      ).toList();

      expect(violations.single.uri, '../feature/io.dart');
    });

    test('allows design, l10n, datastore, ui and neutral packages', () {
      final violations = _forbiddenImports(
        "import 'package:data/data.dart';\n"
            "import 'package:media_kit/media_kit.dart';\n"
            "import '../design/design.dart';\n"
            "import '../l10n/localization_file/app_localizations.dart';\n"
            "import '../datastore/preferences_data_source.dart';\n"
            "import '../ui/common/loading_list_scaffold.dart';\n"
            "import '../main.dart';",
        'lib/player/danmaku/settings.dart',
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
  if (decoded.startsWith('package:')) {
    final package = decoded.substring('package:'.length).split('/').first;
    final forbidden = _forbiddenPackages[package];
    if (forbidden != null) return forbidden;
  }

  final target = _normalizeImport(sourcePath, decoded);
  for (final entry in _forbiddenPrefixes.entries) {
    if (target == entry.key || target.startsWith('${entry.key}/')) {
      return entry.value;
    }
  }
  return null;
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
