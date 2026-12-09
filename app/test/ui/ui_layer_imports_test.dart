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
      for (final match in _directive.allMatches(entity.readAsStringSync())) {
        final uri = match.group(1)!;
        final rule = _forbiddenRule(uri);
        if (rule == null) continue;

        final key = '$path|$uri';
        final entry = allowlist[key];
        if (entry == null) {
          errors.add('$path -> $uri (${rule.label})');
          continue;
        }
        used.add(key);
        final expiresAfter = entry.expires.add(const Duration(days: 1));
        if (DateTime.now().isAfter(expiresAfter)) {
          errors.add(
            '$path -> $uri (${rule.label}) exception expired on '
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
}

final _directive = RegExp(
  r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''',
  multiLine: true,
);

class _ForbiddenRule {
  const _ForbiddenRule(this.label);

  final String label;
}

_ForbiddenRule? _forbiddenRule(String uri) {
  const rules = <String, String>{
    'feature': 'Feature layer',
    'data/repository': 'App Repository',
    'database': 'Drift database',
    'datastore': 'key-value datastore',
    'routing': 'Routing implementation',
    'providers': 'composition-root Provider',
  };
  for (final entry in rules.entries) {
    final segment = RegExp.escape(entry.key);
    if (RegExp('^(?:\\.\\./)+${segment}/').hasMatch(uri) ||
        uri.startsWith('package:app/${entry.key}/')) {
      return _ForbiddenRule(entry.value);
    }
  }
  return null;
}

class _AllowlistEntry {
  const _AllowlistEntry({required this.expires, required this.tracking});

  final DateTime expires;
  final String tracking;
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
    entries['$path|$uri'] = _AllowlistEntry(expires: date, tracking: tracking);
  }
  return entries;
}

String _date(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';
