import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:flutter_test/flutter_test.dart';

/// 共享 UI 层（`lib/ui/`）的依赖护栏。
///
/// 允许方向：Feature → Shared UI → Design / neutral presentation contracts。
/// 共享 UI 不得反向依赖 Feature、App Repository、Database、Datastore、
/// Routing、composition-root Providers 或平台实现包。历史例外必须登记在
/// `test/ui/shared_ui_boundary_allowlist.txt`，并带原因、跟踪事项和到期日。
void main() {
  test('shared UI keeps the allowed dependency direction', () {
    final allowlist = _readAllowlist();
    final errors = <String>[];
    final used = <String>{};

    for (final entity in Directory('lib/ui').listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final path = entity.path.replaceAll(r'\', '/');
      for (final violation in _forbiddenImports(
        entity.readAsStringSync(),
        path,
      )) {
        final key = '${violation.path}|${violation.uri}';
        final entry = allowlist[key];
        if (entry == null) {
          errors.add(
            '${violation.path}:${violation.line} -> ${violation.uri} '
            '(${violation.rule.label})',
          );
          continue;
        }
        used.add(key);
        final expiresAfter = entry.expires.add(const Duration(days: 1));
        if (DateTime.now().isAfter(expiresAfter)) {
          errors.add(
            '${violation.path}:${violation.line} -> ${violation.uri} '
            '(${violation.rule.label}) exception expired on '
            '${_date(entry.expires)}; ${entry.tracking}',
          );
        }
      }
    }

    for (final entry in allowlist.entries) {
      if (!used.contains(entry.key)) {
        errors.add(
          'stale allowlist entry ${entry.key}; remove it or fix the import',
        );
      }
    }

    expect(
      errors,
      isEmpty,
      reason:
          'Shared UI (lib/ui/) may depend on design/, l10n/, utils/, '
          'Flutter and package:data neutral models only. Move business or '
          'data access into the Feature layer, or register a dated exception '
          'in test/ui/shared_ui_boundary_allowlist.txt.\n${errors.join('\n')}',
    );
  });

  test('normalizes nested relative imports before applying boundary rules', () {
    final violations = _forbiddenImports(
      "import './../../data/repository/example.dart';",
      'lib/ui/live/card.dart',
    ).toList();

    expect(violations, hasLength(1));
    expect(violations.single.uri, './../../data/repository/example.dart');
    expect(violations.single.rule.label, 'App Repository');
  });

  test(
    'normalizes package:app dot segments before applying boundary rules',
    () {
      final violations = _forbiddenImports(
        "import 'package:app/ui/../database/app_database.dart';",
        'lib/ui/card.dart',
      ).toList();

      expect(violations, hasLength(1));
      expect(
        violations.single.uri,
        'package:app/ui/../database/app_database.dart',
      );
      expect(violations.single.rule.label, 'Drift database');
    },
  );

  test('checks every URI in conditional import and export alternatives', () {
    final imported = _forbiddenImports(
      "import 'stub.dart' if (dart.library.io) '../feature/io.dart';",
      'lib/ui/card.dart',
    ).toList();
    final exported = _forbiddenImports(
      "export 'stub.dart' if (dart.library.io) '../database/io.dart';",
      'lib/ui/card.dart',
    ).toList();

    expect(imported.map((violation) => violation.uri).toList(), [
      '../feature/io.dart',
    ]);
    expect(exported.map((violation) => violation.uri).toList(), [
      '../database/io.dart',
    ]);
  });

  test('ignores URIs and semicolons inside directive comments', () {
    final violations = _forbiddenImports(
      "import 'metadata_line.dart' /* IO only; keep the stub for web */ "
          "if (dart.library.io) '../database/app_database.dart';",
      'lib/ui/card.dart',
    ).toList();

    expect(violations.map((violation) => violation.uri).toList(), [
      '../database/app_database.dart',
    ]);
  });

  test('rejects platform package imports', () {
    final violations = _forbiddenImports(
      "import 'package:bilibili/bilibili.dart';\n"
          "import 'package:youtube/youtube.dart';",
      'lib/ui/card.dart',
    ).toList();

    expect(violations.map((violation) => violation.rule.label).toList(), [
      'Bilibili platform package',
      'YouTube platform package',
    ]);
  });

  test('allows neutral models and foundation imports', () {
    final violations = _forbiddenImports(
      "import 'package:data/data.dart';\n"
          "import 'package:flutter/widgets.dart';\n"
          "import 'package:material_ui/material_ui.dart';\n"
          "import 'package:provider/provider.dart';\n"
          "import '../design/design.dart';\n"
          "import '../main.dart';",
      'lib/ui/card.dart',
    );

    expect(violations, isEmpty);
  });

  test('rejects flutter material and cupertino imports', () {
    final violations = _forbiddenImports(
      "import 'package:flutter/material.dart';\n"
          "import 'package:flutter/cupertino.dart';",
      'lib/ui/card.dart',
    ).toList();

    expect(violations.map((violation) => violation.rule.label).toList(), [
      'flutter/material.dart (use material_ui)',
      'flutter/cupertino.dart (use material_ui)',
    ]);
  });

  test('rejects go_router navigation APIs', () {
    final violations = _forbiddenImports(
      "import 'package:go_router/go_router.dart';",
      'lib/ui/card.dart',
    ).toList();

    expect(violations.single.rule.label, 'go_router navigation API');
  });

  test('rejects absolute filesystem paths', () {
    final violations = _forbiddenImports(
      "import '/tmp/bili/app/lib/feature/x.dart';",
      'lib/ui/card.dart',
    ).toList();

    expect(violations.single.rule.label, 'unsupported import URI scheme');
  });

  test('rejects backslash paths', () {
    final violations = _forbiddenImports(
      r"import '..\\..\\feature\\x.dart';",
      'lib/ui/card.dart',
    ).toList();

    expect(violations.single.rule.label, 'unsupported import URI');
  });

  test('rejects absolute file URIs', () {
    final violations = _forbiddenImports(
      "import 'file:///tmp/bili/app/lib/feature/x.dart';",
      'lib/ui/card.dart',
    ).toList();

    expect(violations.single.rule.label, 'unsupported import URI scheme');
  });

  test('rejects package URIs with parent segments', () {
    final violations = _forbiddenImports(
      "import 'package:flutter/../../shared_preferences/shared_preferences.dart';",
      'lib/ui/card.dart',
    ).toList();

    expect(violations.single.rule.label, 'package URI contains parent segment');
  });

  test('rejects unlisted package imports', () {
    final violations = _forbiddenImports(
      "import 'package:shared_preferences/shared_preferences.dart';",
      'lib/ui/card.dart',
    ).toList();

    expect(violations.single.rule.label, 'not an allowed shared UI dependency');
  });

  test('rejects unlisted dart libraries', () {
    final violations = _forbiddenImports(
      "import 'dart:io';",
      'lib/ui/card.dart',
    ).toList();

    expect(violations.single.rule.label, 'not an allowed shared UI dependency');
  });

  test('rejects unlisted app-local imports', () {
    final violations = _forbiddenImports(
      "import '../domain/use_case.dart';",
      'lib/ui/card.dart',
    ).toList();

    expect(violations.single.rule.label, 'not an allowed shared UI dependency');
  });

  test('rejects Drift package imports from neutral layers', () {
    final violations = _forbiddenImports(
      "import 'package:drift/drift.dart';",
      'lib/data/model/x.dart',
    ).toList();

    expect(violations.single.rule.label, 'Drift package');
  });

  test('rejects relative imports that escape lib/', () {
    final violations = _forbiddenImports(
      "import '../../../packages/bilibili/lib/bilibili.dart';",
      'lib/ui/card.dart',
    ).toList();

    expect(violations.single.rule.label, 'relative import escapes lib/');
  });

  test('app data/model stays free of data-access layers', () {
    final violations = <String>[];
    for (final entity in Directory(
      'lib/data/model',
    ).listSync(recursive: true)) {
      if (entity is! File || !entity.path.endsWith('.dart')) continue;
      final path = entity.path.replaceAll(r'\', '/');
      for (final violation in _forbiddenImports(
        entity.readAsStringSync(),
        path,
      )) {
        violations.add(
          '${violation.path}:${violation.line} -> ${violation.uri} '
          '(${violation.rule.label})',
        );
      }
    }

    expect(
      violations,
      isEmpty,
      reason:
          'lib/data/model/ is the neutral model location shared with UI; '
          'keep Drift/Datastore/Repository dependencies in the repository '
          'layer.\n${violations.join('\n')}',
    );
  });

  test('rejects impossible allowlist dates', () {
    expect(
      () => _parseAllowlistLine(
        'lib/ui/a.dart | ../x.dart | 2027-02-30 | reason | #1',
        0,
      ),
      throwsFormatException,
    );
  });

  test('requires an issue reference in allowlist tracking', () {
    expect(
      () => _parseAllowlistLine(
        'lib/ui/a.dart | ../x.dart | 2027-03-09 | reason | TODO',
        0,
      ),
      throwsFormatException,
    );
  });

  test('rejects allowlist dates beyond 90 days', () {
    final tooLate = DateTime.now().add(const Duration(days: 91));
    expect(
      () => _parseAllowlistLine(
        'lib/ui/a.dart | ../x.dart | ${_date(tooLate)} | reason | #1',
        0,
      ),
      throwsFormatException,
    );
  });

  test('parses a valid allowlist line', () {
    final withinWindow = DateTime.now().add(const Duration(days: 30));
    final parsed = _parseAllowlistLine(
      'lib/ui/a.dart | ../x.dart | ${_date(withinWindow)} | reason | #1',
      0,
    );

    expect(parsed.key, 'lib/ui/a.dart|../x.dart');
    expect(_date(parsed.entry.expires), _date(withinWindow));
    expect(parsed.entry.tracking, '#1');
  });
}

class const _ForbiddenRule(final String label);

class const _Violation(
  final String path,
  final String uri,
  final _ForbiddenRule rule,
  final int line,
);

class const _AllowlistEntry(final DateTime expires, final String tracking);

Iterable<_Violation> _forbiddenImports(String source, String sourcePath) sync* {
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

  for (final directive
      in result.unit.directives.whereType<NamespaceDirective>()) {
    final uris = <String>[];
    _addDirectiveUris(uris, directive.uri, directive.configurations);

    final line = result.lineInfo.getLocation(directive.offset).lineNumber;
    for (final uri in uris) {
      final normalized = _normalizeImport(sourcePath, uri);
      final rule =
          _forbiddenRule(normalized) ??
          _unlistedSchemeRule(normalized) ??
          _escapingImportRule(normalized) ??
          _unlistedLibRule(normalized) ??
          _unlistedPackageRule(normalized) ??
          _unlistedDartRule(normalized);
      if (rule != null) {
        yield _Violation(sourcePath, uri, rule, line);
      }
    }
  }
}

void _addDirectiveUris(
  List<String> out,
  StringLiteral uri,
  List<Configuration> configurations,
) {
  final main = uri.stringValue;
  if (main != null) out.add(main);
  for (final configuration in configurations) {
    final alternative = configuration.uri.stringValue;
    if (alternative != null) out.add(alternative);
  }
}

_ForbiddenRule? _forbiddenRule(String path) {
  const rules = <String, String>{
    'lib/feature': 'Feature layer',
    'lib/data/repository': 'App Repository',
    'lib/database': 'Drift database',
    'lib/datastore': 'key-value datastore',
    'lib/routing': 'Routing implementation',
    'lib/providers': 'composition-root Provider',
    'package:bilibili': 'Bilibili platform package',
    'package:youtube': 'YouTube platform package',
    'package:go_router': 'go_router navigation API',
    'package:flutter/material.dart': 'flutter/material.dart (use material_ui)',
    'package:flutter/cupertino.dart':
        'flutter/cupertino.dart (use material_ui)',
    'package:drift': 'Drift package',
    'package:drift_flutter': 'Drift Flutter package',
  };
  for (final entry in rules.entries) {
    if (path == entry.key || path.startsWith('${entry.key}/')) {
      return _ForbiddenRule(entry.value);
    }
  }
  return null;
}

_ForbiddenRule? _unlistedLibRule(String path) {
  if (!path.startsWith('lib/')) return null;
  const allowed = [
    'lib/design',
    'lib/l10n',
    'lib/ui',
    'lib/utils',
    'lib/data/model',
  ];
  if (allowed.any((prefix) => path == prefix || path.startsWith('$prefix/'))) {
    return null;
  }
  if (path == 'lib/main.dart' || path == 'lib/app_scaffold.dart') return null;
  return const _ForbiddenRule('not an allowed shared UI dependency');
}

_ForbiddenRule? _unlistedSchemeRule(String path) {
  if (path.contains('\\')) {
    return const _ForbiddenRule('unsupported import URI');
  }
  if (!path.contains(':')) return null;
  if (path.startsWith('package:') || path.startsWith('dart:')) return null;
  return const _ForbiddenRule('unsupported import URI scheme');
}

_ForbiddenRule? _unlistedPackageRule(String path) {
  if (!path.startsWith('package:')) return null;
  if (path.split('/').contains('..')) {
    return const _ForbiddenRule('package URI contains parent segment');
  }
  const allowed = [
    'package:flutter/',
    'package:material_ui/',
    'package:data/',
    'package:equatable/',
    'package:cached_network_image_ce/',
    'package:flutter_animate/',
    'package:logging/',
    'package:provider/',
    'package:flutter_bloc/',
    'package:meta/',
    'package:collection/',
    'package:intl/',
  ];
  if (allowed.any(path.startsWith)) return null;
  return const _ForbiddenRule('not an allowed shared UI dependency');
}

_ForbiddenRule? _unlistedDartRule(String path) {
  if (!path.startsWith('dart:')) return null;
  const allowed = [
    'dart:async',
    'dart:collection',
    'dart:convert',
    'dart:math',
    'dart:typed_data',
    'dart:ui',
  ];
  if (allowed.contains(path)) return null;
  return const _ForbiddenRule('not an allowed shared UI dependency');
}

_ForbiddenRule? _escapingImportRule(String path) {
  if (path == 'lib' ||
      path.startsWith('lib/') ||
      path.startsWith('package:') ||
      path.startsWith('dart:')) {
    return null;
  }
  return const _ForbiddenRule('relative import escapes lib/');
}

String _normalizeImport(String sourcePath, String uri) {
  const packagePrefix = 'package:app/';
  if (uri.startsWith(packagePrefix)) {
    return _normalizeSegments(const [
      'lib',
    ], uri.substring(packagePrefix.length));
  }
  if (uri.startsWith('/')) return 'file:$uri';
  if (uri.contains(':')) return uri;

  final base = <String>[...sourcePath.split('/')];
  base.removeLast();
  return _normalizeSegments(base, uri);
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

Map<String, _AllowlistEntry> _readAllowlist() {
  final file = File('test/ui/shared_ui_boundary_allowlist.txt');
  if (!file.existsSync()) {
    fail('Missing ${file.path}');
  }

  final entries = <String, _AllowlistEntry>{};
  for (final (index, raw) in file.readAsLinesSync().indexed) {
    final line = raw.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final parsed = _parseAllowlistLine(line, index);
    if (entries.containsKey(parsed.key)) {
      fail('Duplicate allowlist entry on line ${index + 1}: ${parsed.key}');
    }
    entries[parsed.key] = parsed.entry;
  }
  return entries;
}

({String key, _AllowlistEntry entry}) _parseAllowlistLine(
  String raw,
  int index,
) {
  final fields = raw.split('|').map((field) => field.trim()).toList();
  if (fields.length != 5) {
    throw FormatException('Invalid allowlist line ${index + 1}: $raw');
  }
  final [path, uri, expires, reason, tracking] = fields;
  if (path.isEmpty || uri.isEmpty) {
    throw FormatException(
      'Allowlist line ${index + 1} needs a path and import',
    );
  }
  if (reason.isEmpty) {
    throw FormatException('Allowlist line ${index + 1} needs a reason');
  }
  if (!RegExp(r'^#\d+$').hasMatch(tracking)) {
    throw FormatException(
      'Allowlist line ${index + 1} needs a #issue tracking reference: '
      '$tracking',
    );
  }
  final date = DateTime.tryParse(expires);
  if (date == null || _date(date) != expires) {
    throw FormatException(
      'Allowlist line ${index + 1} has invalid date: $expires',
    );
  }
  final maxExpiry = DateTime.now().add(const Duration(days: 90));
  if (date.isAfter(maxExpiry)) {
    throw FormatException(
      'Allowlist line ${index + 1} expires more than 90 days from now: '
      '$expires',
    );
  }
  return (key: '$path|$uri', entry: _AllowlistEntry(date, tracking));
}

String _date(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';
