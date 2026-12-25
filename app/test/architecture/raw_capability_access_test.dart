import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:flutter_test/flutter_test.dart';

/// Raw capability access guard (ADR-0003, #1201).
///
/// Business and UI code must read `EffectiveSourceCapabilities`, never
/// `MediaSource.capabilities`. Only the composition root, diagnostics and
/// support display may inspect the raw declaration. The allowlist below records
/// the few Feature files that legitimately enumerate source metadata.
const _scanRoots = ['lib/feature', 'lib/ui'];

const _allowlist = {
  'lib/feature/home/home_config.dart':
      'Home tab defaults enumerate feed metadata only; runtime availability is '
      'enforced by HomeBloc through EffectiveSourceCapabilities.',
};

void main() {
  test('Feature/UI code does not read raw source capabilities', () {
    final violations = <String>[];
    for (final file in _dartFiles()) {
      final relative = _relative(file.path);
      if (_allowlist.containsKey(relative)) continue;
      for (final line in _capabilityReadLines(
        file.readAsStringSync(),
        relative,
      )) {
        violations.add('$relative:$line');
      }
    }

    expect(
      violations,
      isEmpty,
      reason:
          'Read EffectiveSourceCapabilities instead of raw capabilities. '
          'If this file only enumerates source metadata, add it to the '
          'allowlist with a reason.',
    );
  });

  test('the guard detects a raw capability read', () {
    final lines = _capabilityReadLines(
      'void read(MediaSource source) { source.capabilities; }',
      'sample.dart',
    );

    expect(lines, [1]);
  });

  test('the allowlist has no stale entries', () {
    for (final entry in _allowlist.entries) {
      final lines = _capabilityReadLines(
        File(entry.key).readAsStringSync(),
        entry.key,
      );
      expect(
        lines,
        isNotEmpty,
        reason:
            '${entry.key} no longer reads raw capabilities; remove it from '
            'the allowlist.',
      );
    }
  });
}

Iterable<File> _dartFiles() sync* {
  for (final root in _scanRoots) {
    final directory = Directory(root);
    if (!directory.existsSync()) continue;
    for (final entity in directory.listSync(recursive: true)) {
      if (entity is File && entity.path.endsWith('.dart')) yield entity;
    }
  }
}

String _relative(String path) =>
    path.replaceAll(r'\', '/').replaceFirst(RegExp('^[.]/'), '');

List<int> _capabilityReadLines(String content, String path) {
  final result = parseString(
    content: content,
    path: path,
    throwIfDiagnostics: false,
  );
  final lines = <int>[];
  result.unit.accept(
    _CapabilityReadVisitor(
      (offset) => lines.add(result.lineInfo.getLocation(offset).lineNumber),
    ),
  );
  return lines;
}

class _CapabilityReadVisitor(final void Function(int offset) onRead)
    extends RecursiveAstVisitor<void> {
  @override
  void visitPropertyAccess(PropertyAccess node) {
    if (node.propertyName.name == 'capabilities') {
      onRead(node.propertyName.offset);
    }
    super.visitPropertyAccess(node);
  }

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    if (node.identifier.name == 'capabilities') {
      onRead(node.identifier.offset);
    }
    super.visitPrefixedIdentifier(node);
  }
}
