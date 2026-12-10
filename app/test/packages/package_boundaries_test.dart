import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

/// Dependency guard for the neutral packages.
///
/// `packages/data` and `packages/model` are the pure Dart contract layer shared
/// by the app and every source package. Importing Flutter, an app layer or a
/// concrete source package would invert the dependency direction and make the
/// neutral layer unusable outside a Flutter app (ADR-0001 §4.3).
void main() {
  const neutralPackages = ['data', 'model'];

  for (final package in neutralPackages) {
    group('packages/$package', () {
      test('imports no Flutter, app or concrete source package', () {
        final violations = <String>[];
        for (final directory in ['lib', 'test']) {
          final root = Directory('../packages/$package/$directory');
          if (!root.existsSync()) continue;
          for (final entity in root.listSync(recursive: true)) {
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
        }

        expect(
          violations,
          isEmpty,
          reason:
              'packages/$package must stay Flutter-independent and must not '
              'depend on app/ or a concrete source package.\n'
              '${violations.join('\n')}',
        );
      });

      test('pubspec declares no Flutter SDK dependency', () {
        final pubspec = loadYaml(
          File('../packages/$package/pubspec.yaml').readAsStringSync(),
        );
        expect(pubspec, isA<YamlMap>());
        final map = pubspec as YamlMap;

        for (final section in ['dependencies', 'dev_dependencies']) {
          final dependencies = map[section];
          if (dependencies is! YamlMap) continue;
          for (final entry in dependencies.entries) {
            final value = entry.value;
            expect(
              entry.key,
              isNot(anyOf('flutter', 'flutter_localizations')),
              reason:
                  'packages/$package/$section must not depend on '
                  '${entry.key}',
            );
            expect(
              value is YamlMap ? value['sdk'] : null,
              isNot('flutter'),
              reason:
                  'packages/$package/$section/${entry.key} uses the Flutter '
                  'SDK',
            );
          }
        }
      });
    });
  }
}

class const _ForbiddenRule(final String label);

class const _Violation(
  final String path,
  final String uri,
  final _ForbiddenRule rule,
  final int line,
);

const _forbidden = <String, String>{
  'package:flutter/': 'Flutter SDK',
  'package:flutter_localizations/': 'Flutter localizations SDK',
  'package:flutter_test/': 'Flutter test SDK',
  'package:material_ui/': 'Flutter Material fork',
  'dart:ui': 'Flutter engine',
  'package:app/': 'App layer',
  'package:bilibili/': 'Bilibili source package',
  'package:youtube/': 'YouTube source package',
};

_ForbiddenRule? _ruleFor(String uri) {
  for (final entry in _forbidden.entries) {
    if (uri == entry.key || uri.startsWith(entry.key)) {
      return _ForbiddenRule(entry.value);
    }
  }
  return null;
}

Iterable<_Violation> _forbiddenImports(String source, String path) sync* {
  final result = parseString(
    content: source,
    path: path,
    throwIfDiagnostics: false,
  );
  if (result.errors.isNotEmpty) {
    throw FormatException(
      'Failed to parse $path: ${result.errors.first.message}',
    );
  }

  for (final directive
      in result.unit.directives.whereType<NamespaceDirective>()) {
    final uris = <String>[];
    _addDirectiveUris(uris, directive.uri, directive.configurations);

    final line = result.lineInfo.getLocation(directive.offset).lineNumber;
    for (final uri in uris) {
      final rule = _ruleFor(uri);
      if (rule != null) {
        yield _Violation(path, uri, rule, line);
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
