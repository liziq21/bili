import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// 共享 UI 层（`lib/ui/`）的依赖护栏。
///
/// 允许方向：Feature → Shared UI → Design / neutral presentation contracts。
/// 共享 UI 不得反向依赖 Feature、App Repository、Database、Datastore、
/// Routing 或 composition-root Providers。历史例外必须登记在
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
            '${violation.path} -> ${violation.uri} '
            '(${violation.rule.label})',
          );
          continue;
        }
        used.add(key);
        final expiresAfter = entry.expires.add(const Duration(days: 1));
        if (DateTime.now().isAfter(expiresAfter)) {
          errors.add(
            '${violation.path} -> ${violation.uri} '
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

  test('allows neutral models and foundation imports', () {
    final violations = _forbiddenImports(
      "import 'package:data/data.dart';\n"
          "import '../design/design.dart';\n"
          "import '../main.dart';",
      'lib/ui/card.dart',
    );

    expect(violations, isEmpty);
  });
}

final _directive = RegExp(
  r'''^\s*(?:import|export)\s+([\s\S]*?);''',
  multiLine: true,
);
final _uri = RegExp('''['"]([^'"]+)['"]''');

class const _ForbiddenRule(final String label);

class const _Violation(
  final String path,
  final String uri,
  final _ForbiddenRule rule,
);

class const _AllowlistEntry(final DateTime expires, final String tracking);

Iterable<_Violation> _forbiddenImports(String source, String sourcePath) sync* {
  for (final directive in _directive.allMatches(source)) {
    final body = directive.group(1)!;
    for (final match in _uri.allMatches(body)) {
      final uri = match.group(1)!;
      final rule = _forbiddenRule(_normalizeImport(sourcePath, uri));
      if (rule != null) {
        yield _Violation(sourcePath, uri, rule);
      }
    }
  }
}

_ForbiddenRule? _forbiddenRule(String path) {
  const rules = <String, String>{
    'feature': 'Feature layer',
    'data/repository': 'App Repository',
    'database': 'Drift database',
    'datastore': 'key-value datastore',
    'routing': 'Routing implementation',
    'providers': 'composition-root Provider',
  };
  for (final entry in rules.entries) {
    final prefix = 'lib/${entry.key}';
    if (path == prefix || path.startsWith('$prefix/')) {
      return _ForbiddenRule(entry.value);
    }
  }
  return null;
}

String _normalizeImport(String sourcePath, String uri) {
  const packagePrefix = 'package:app/';
  if (uri.startsWith(packagePrefix)) {
    return 'lib/${uri.substring(packagePrefix.length)}';
  }
  if (uri.startsWith('package:') || uri.startsWith('dart:')) return uri;

  final segments = <String>[...sourcePath.split('/')];
  segments.removeLast();
  for (final segment in uri.split('/')) {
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
    final fields = line.split('|').map((field) => field.trim()).toList();
    if (fields.length != 5) {
      fail('Invalid allowlist line ${index + 1}: $raw');
    }
    final [path, uri, expires, reason, tracking] = fields;
    if (reason.isEmpty || tracking.isEmpty) {
      fail('Allowlist line ${index + 1} needs a reason and tracking issue');
    }
    final date = DateTime.tryParse(expires);
    if (date == null) {
      fail('Allowlist line ${index + 1} has invalid date: $expires');
    }
    final key = '$path|$uri';
    if (entries.containsKey(key)) {
      fail('Duplicate allowlist entry on line ${index + 1}: $key');
    }
    entries[key] = _AllowlistEntry(date, tracking);
  }
  return entries;
}

String _date(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';
