import 'dart:io';
import 'dart:math';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:flutter_test/flutter_test.dart';

/// Feature dependency guard.
///
/// A feature may import another feature only through its public API barrel
/// (`lib/feature/<name>/<name>.dart`). Importing any other file under another
/// feature is an internal dependency and must be registered in
/// `test/architecture/feature_dependency_allowlist.txt` with a reason, a
/// tracking issue, and a date no later than 90 days out.
///
/// Feature-level cycles are detected with strongly connected components. Known
/// cycles are registered in `test/architecture/feature_cycle_allowlist.txt`
/// with the same expiry rules; a new cycle or a new member in a known cycle
/// fails the test.
const _featureRoot = 'lib/feature';
const _importAllowlistPath =
    'test/architecture/feature_dependency_allowlist.txt';
const _cycleAllowlistPath = 'test/architecture/feature_cycle_allowlist.txt';

late List<_CrossFeatureImport> _repositoryImports;

void main() {
  setUpAll(() {
    _repositoryImports = _scanFeatureImports();
  });

  group('feature dependency rules', () {
    test('ignores same-feature imports', () {
      final imports = _crossFeatureImports(
        "import 'video_screen.dart';",
        'lib/feature/video/video_screen.dart',
      );

      expect(imports, isEmpty);
    });

    test('allows another feature public API barrel', () {
      final imports = _crossFeatureImports(
        "import 'package:app/feature/video/video.dart';",
        'lib/feature/live/live_screen.dart',
      );

      expect(imports, hasLength(1));
      expect(_isPublicApi(imports.single), isTrue);
      expect(imports.single.targetFeature, 'video');
    });

    test('flags another feature internal import', () {
      final imports = _crossFeatureImports(
        "import '../video/player/media_playback_controller.dart';",
        'lib/feature/live/live_screen.dart',
      );

      expect(imports, hasLength(1));
      expect(_isPublicApi(imports.single), isFalse);
      expect(imports.single.targetFeature, 'video');
    });

    test('checks every conditional import alternative', () {
      final imports = _crossFeatureImports(
        "import 'stub.dart' if (dart.library.io) '../video/internal.dart';",
        'lib/feature/live/live_screen.dart',
      );

      expect(imports.map((item) => item.uri).toList(), [
        '../video/internal.dart',
      ]);
    });

    test('checks export directives', () {
      final imports = _crossFeatureImports(
        "export '../video/internal.dart';",
        'lib/feature/live/live_screen.dart',
      );

      expect(imports, hasLength(1));
      expect(imports.single.uri, '../video/internal.dart');
    });

    test('flags a cross-feature part directive', () {
      final imports = _crossFeatureImports(
        "part '../video/player/internal.dart';",
        'lib/feature/live/live_screen.dart',
      );

      expect(imports, hasLength(1));
      expect(imports.single.uri, '../video/player/internal.dart');
    });

    test('ignores a same-feature part directive', () {
      final imports = _crossFeatureImports(
        "part 'player/internal.dart';",
        'lib/feature/video/video_screen.dart',
      );

      expect(imports, isEmpty);
    });

    test('decodes percent-encoded path segments', () {
      final imports = _crossFeatureImports(
        "import 'package:app/%66eature/video/player/internal.dart';",
        'lib/feature/live/live_screen.dart',
      );

      expect(imports, hasLength(1));
      expect(
        imports.single.targetPath,
        'lib/feature/video/player/internal.dart',
      );
      expect(_isPublicApi(imports.single), isFalse);
    });

    test('normalizes package:app dot segments', () {
      final imports = _crossFeatureImports(
        "import 'package:app/feature/live/../video/video.dart';",
        'lib/feature/live/live_screen.dart',
      );

      expect(imports, hasLength(1));
      expect(imports.single.targetPath, 'lib/feature/video/video.dart');
      expect(_isPublicApi(imports.single), isTrue);
    });

    test('finds a closed cycle path in a strongly connected component', () {
      final graph = <String, Set<String>>{
        'a': {'b'},
        'b': {'a'},
        'c': {'c'},
      };

      final components = _stronglyConnectedComponents(graph);

      expect(components, [
        ['a', 'b'],
      ]);
      final path = _cyclePath(graph, components.single);
      expect(path.first, path.last);
      expect(path.length, 3);
    });

    test('reports a cycle that contains the current edge', () {
      final graph = <String, Set<String>>{
        'a': {'b'},
        'b': {'a', 'c'},
        'c': {'b'},
      };

      final components = _stronglyConnectedComponents(graph);
      final path = _cyclePathThroughEdge(graph, components.single, 'b', 'c');

      expect(path, ['b', 'c', 'b']);
    });

    test('parses a valid import exception', () {
      final expires = DateTime.now().add(const Duration(days: 30));
      final parsed = _parseImportAllowlistLine(
        'lib/feature/a/a.dart | ../b/b.dart | ${_date(expires)} | reason | #1',
        0,
      );

      expect(parsed.key, 'lib/feature/a/a.dart|../b/b.dart');
      expect(_date(parsed.exception.expires), _date(expires));
      expect(parsed.exception.tracking, '#1');
    });

    test('rejects impossible allowlist dates', () {
      expect(
        () => _parseImportAllowlistLine(
          'lib/feature/a/a.dart | ../b/b.dart | 2027-02-30 | reason | #1',
          0,
        ),
        throwsFormatException,
      );
    });

    test('requires an issue reference in allowlist tracking', () {
      expect(
        () => _parseImportAllowlistLine(
          'lib/feature/a/a.dart | ../b/b.dart | 2027-03-13 | reason | TODO',
          0,
        ),
        throwsFormatException,
      );
    });

    test('rejects allowlist dates beyond 90 days', () {
      final tooLate = DateTime.now().add(const Duration(days: 91));
      expect(
        () => _parseImportAllowlistLine(
          'lib/feature/a/a.dart | ../b/b.dart | ${_date(tooLate)} | reason | #1',
          0,
        ),
        throwsFormatException,
      );
    });

    test('parses a valid cycle edge exception', () {
      final expires = DateTime.now().add(const Duration(days: 30));
      final parsed = _parseCycleAllowlistLine(
        'setting -> video | ${_date(expires)} | reason | #1',
        0,
      );

      expect(parsed.key, 'setting->video');
    });

    test('cycle allowlist requires two distinct features', () {
      expect(
        () => _parseCycleAllowlistLine(
          'video -> video | 2027-03-13 | reason | #1',
          0,
        ),
        throwsFormatException,
      );
    });

    test('reports stale allowlist entries', () {
      final allowlist = <String, _Exception>{
        'a->b': _Exception(DateTime.now(), 'reason', '#1'),
      };

      expect(_staleEntries(allowlist, <String>{}, 'cycle allowlist'), [
        'stale cycle allowlist entry a->b; '
            'remove it or fix the dependency',
      ]);
    });
  });

  test('feature internals are only imported through public APIs or dated exceptions', () {
    final allowlist = _readImportAllowlist();
    final errors = <String>[];
    final used = <String>{};

    for (final import in _repositoryImports) {
      if (_isPublicApi(import)) continue;

      final key = '${import.sourcePath}|${import.uri}';
      final exception = allowlist[key];
      if (exception == null) {
        errors.add(
          '${import.sourcePath}:${import.line} -> ${import.uri} '
          '(${import.sourceFeature} imports ${import.targetFeature} '
          'internals)',
        );
        continue;
      }

      used.add(key);
      if (_isExpired(exception.expires)) {
        errors.add(
          '${import.sourcePath}:${import.line} -> ${import.uri} '
          '(${_expiredMessage('dependency', exception)})',
        );
      }
    }

    errors.addAll(_staleEntries(allowlist, used, 'allowlist'));

    expect(
      errors,
      isEmpty,
      reason:
          'Feature code may import another feature only through '
          'lib/feature/<name>/<name>.dart. Move shared code to a neutral '
          'layer, or register a dated exception in '
          'test/architecture/feature_dependency_allowlist.txt.\n'
          '${errors.join('\n')}',
    );
  });

  test('feature cycles are only the dated known exceptions', () {
    final allowlist = _readCycleAllowlist();
    final graph = _buildFeatureGraph(_repositoryImports);
    final edges = _edgeByPair(_repositoryImports);
    final errors = <String>[];
    final used = <String>{};

    for (final component in _stronglyConnectedComponents(graph)) {
      final members = component.toSet();
      for (final source in component) {
        for (final target
            in (graph[source] ?? const <String>{}).toList()..sort()) {
          if (!members.contains(target)) continue;

          final key = '$source->$target';
          final exception = allowlist[key];
          final edge = edges[key];
          final location = edge == null
              ? ''
              : ' (${edge.sourcePath}:${edge.line} -> ${edge.uri})';
          final path = _cyclePathThroughEdge(
            graph,
            component,
            source,
            target,
          ).join(' -> ');

          if (exception == null) {
            errors.add(
              'unapproved cycle edge $source -> $target$location in '
              '$path (features: ${component.join(', ')})',
            );
            continue;
          }

          used.add(key);
          if (_isExpired(exception.expires)) {
            errors.add(
              '${_expiredMessage('cycle edge $source -> $target', exception)}'
              '$location; cycle: $path',
            );
          }
        }
      }
    }

    errors.addAll(_staleEntries(allowlist, used, 'cycle allowlist'));

    expect(
      errors,
      isEmpty,
      reason:
          'Every directed edge inside a feature-level cycle must be '
          'registered in test/architecture/feature_cycle_allowlist.txt with '
          'a reason and a tracking issue.\n${errors.join('\n')}',
    );
  });
}

class const _CrossFeatureImport(
  final String sourceFeature,
  final String sourcePath,
  final String targetFeature,
  final String targetPath,
  final String uri,
  final int line,
);

class const _Exception(
  final DateTime expires,
  final String reason,
  final String tracking,
);

Iterable<File> _featureFiles() sync* {
  final root = Directory(_featureRoot);
  if (!root.existsSync()) {
    fail('Missing $_featureRoot');
  }
  for (final entity in root.listSync(recursive: true)) {
    if (entity is File && entity.path.endsWith('.dart')) {
      yield entity;
    }
  }
}

List<_CrossFeatureImport> _scanFeatureImports() {
  final imports = <_CrossFeatureImport>[];
  for (final file in _featureFiles()) {
    final sourcePath = file.path.replaceAll(r'\', '/');
    imports.addAll(_crossFeatureImports(file.readAsStringSync(), sourcePath));
  }
  return imports;
}

List<_CrossFeatureImport> _crossFeatureImports(
  String source,
  String sourcePath,
) {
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

  final sourceFeature = _featureOf(sourcePath);
  if (sourceFeature == null) return const [];

  final imports = <_CrossFeatureImport>[];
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
      final targetPath = _normalizeImport(sourcePath, uri);
      final targetFeature = _featureOf(targetPath);
      if (targetFeature == null || targetFeature == sourceFeature) continue;
      imports.add(
        _CrossFeatureImport(
          sourceFeature,
          sourcePath,
          targetFeature,
          targetPath,
          uri,
          line,
        ),
      );
    }
  }
  return imports;
}

Map<String, Set<String>> _buildFeatureGraph(List<_CrossFeatureImport> imports) {
  final graph = <String, Set<String>>{};
  for (final import in imports) {
    graph
        .putIfAbsent(import.sourceFeature, () => <String>{})
        .add(import.targetFeature);
    graph.putIfAbsent(import.targetFeature, () => <String>{});
  }
  return graph;
}

Map<String, _CrossFeatureImport> _edgeByPair(
  List<_CrossFeatureImport> imports,
) {
  final edges = <String, _CrossFeatureImport>{};
  for (final import in imports) {
    edges.putIfAbsent(
      '${import.sourceFeature}->${import.targetFeature}',
      () => import,
    );
  }
  return edges;
}

bool _isPublicApi(_CrossFeatureImport import) =>
    import.targetPath ==
    '$_featureRoot/${import.targetFeature}/${import.targetFeature}.dart';

String? _featureOf(String path) {
  const prefix = '$_featureRoot/';
  if (!path.startsWith(prefix)) return null;
  final rest = path.substring(prefix.length);
  final slash = rest.indexOf('/');
  if (slash <= 0) return null;
  return rest.substring(0, slash);
}

String _normalizeImport(String sourcePath, String uri) {
  final decoded = _decodePath(uri);
  const packagePrefix = 'package:app/';
  if (decoded.startsWith(packagePrefix)) {
    return _normalizeSegments(['lib'], decoded.substring(packagePrefix.length));
  }
  if (decoded.startsWith('/') || decoded.contains(':')) return decoded;

  final base = sourcePath.split('/')..removeLast();
  return _normalizeSegments(base, decoded);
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

List<List<String>> _stronglyConnectedComponents(
  Map<String, Set<String>> graph,
) {
  var nextIndex = 0;
  final indices = <String, int>{};
  final lowLinks = <String, int>{};
  final stack = <String>[];
  final onStack = <String>{};
  final components = <List<String>>[];

  void visit(String node) {
    indices[node] = nextIndex;
    lowLinks[node] = nextIndex;
    nextIndex++;
    stack.add(node);
    onStack.add(node);

    for (final next in (graph[node] ?? const <String>{}).toList()..sort()) {
      if (!indices.containsKey(next)) {
        visit(next);
        lowLinks[node] = min(lowLinks[node]!, lowLinks[next]!);
      } else if (onStack.contains(next)) {
        lowLinks[node] = min(lowLinks[node]!, indices[next]!);
      }
    }

    if (lowLinks[node] != indices[node]) return;

    final component = <String>[];
    while (true) {
      final member = stack.removeLast();
      onStack.remove(member);
      component.add(member);
      if (member == node) break;
    }
    if (component.length > 1) {
      component.sort();
      components.add(component);
    }
  }

  for (final node in graph.keys.toList()..sort()) {
    if (!indices.containsKey(node)) visit(node);
  }
  return components;
}

List<String> _cyclePath(
  Map<String, Set<String>> graph,
  List<String> component,
) {
  final allowed = component.toSet();

  for (final start in component) {
    final path = <String>[start];
    final visited = <String>{start};

    bool visit(String node) {
      for (final next in (graph[node] ?? const <String>{}).toList()..sort()) {
        if (!allowed.contains(next)) continue;
        if (next == start) {
          path.add(start);
          return true;
        }
        if (!visited.add(next)) continue;
        path.add(next);
        if (visit(next)) return true;
        path.removeLast();
        visited.remove(next);
      }
      return false;
    }

    if (visit(start)) return path;
  }

  return [...component, component.first];
}

List<String> _cyclePathThroughEdge(
  Map<String, Set<String>> graph,
  List<String> component,
  String source,
  String target,
) {
  final allowed = component.toSet();
  final path = <String>[target];
  final visited = <String>{target};

  bool visit(String node) {
    if (node == source) return true;
    for (final next in (graph[node] ?? const <String>{}).toList()..sort()) {
      if (!allowed.contains(next) || !visited.add(next)) continue;
      path.add(next);
      if (visit(next)) return true;
      path.removeLast();
      visited.remove(next);
    }
    return false;
  }

  if (!visit(target)) return _cyclePath(graph, component);
  return [source, ...path];
}

Map<String, _Exception> _readImportAllowlist() =>
    _readAllowlist(_importAllowlistPath, _parseImportAllowlistLine);

Map<String, _Exception> _readCycleAllowlist() =>
    _readAllowlist(_cycleAllowlistPath, _parseCycleAllowlistLine);

Map<String, _Exception> _readAllowlist(
  String path,
  ({String key, _Exception exception}) Function(String raw, int index) parse,
) {
  final file = File(path);
  if (!file.existsSync()) {
    fail('Missing $path');
  }

  final entries = <String, _Exception>{};
  for (final (index, raw) in file.readAsLinesSync().indexed) {
    final line = raw.trim();
    if (line.isEmpty || line.startsWith('#')) continue;
    final parsed = parse(line, index);
    if (entries.containsKey(parsed.key)) {
      fail('Duplicate allowlist entry on line ${index + 1}: ${parsed.key}');
    }
    entries[parsed.key] = parsed.exception;
  }
  return entries;
}

({String key, _Exception exception}) _parseImportAllowlistLine(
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
  return (
    key: '$path|$uri',
    exception: _parseExceptionFields(expires, reason, tracking, index),
  );
}

({String key, _Exception exception}) _parseCycleAllowlistLine(
  String raw,
  int index,
) {
  final fields = raw.split('|').map((field) => field.trim()).toList();
  if (fields.length != 4) {
    throw FormatException('Invalid cycle allowlist line ${index + 1}: $raw');
  }
  final [edge, expires, reason, tracking] = fields;
  final parts = edge.split('->').map((part) => part.trim()).toList();
  if (parts.length != 2 ||
      parts.any((part) => part.isEmpty) ||
      parts[0] == parts[1]) {
    throw FormatException(
      'Cycle allowlist line ${index + 1} needs source -> target',
    );
  }
  return (
    key: '${parts[0]}->${parts[1]}',
    exception: _parseExceptionFields(expires, reason, tracking, index),
  );
}

_Exception _parseExceptionFields(
  String expires,
  String reason,
  String tracking,
  int index,
) {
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
  return _Exception(date, reason, tracking);
}

List<String> _staleEntries(
  Map<String, _Exception> allowlist,
  Set<String> used,
  String label,
) => [
  for (final key in allowlist.keys)
    if (!used.contains(key))
      'stale $label entry $key; remove it or fix the dependency',
];

bool _isExpired(DateTime expires) =>
    DateTime.now().isAfter(expires.add(const Duration(days: 1)));

String _expiredMessage(String label, _Exception exception) =>
    '$label exception expired on ${_date(exception.expires)}; '
    '${exception.tracking}';

String _date(DateTime value) =>
    '${value.year.toString().padLeft(4, '0')}-'
    '${value.month.toString().padLeft(2, '0')}-'
    '${value.day.toString().padLeft(2, '0')}';
