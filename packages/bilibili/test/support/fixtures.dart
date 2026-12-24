import 'dart:convert';
import 'dart:io';

/// Resolves a captured BPI fixture from package or workspace test cwd.
File resolveBpiFixtureFile(String fileName) {
  final candidates = [
    'packages/bilibili/bpi/testing/$fileName',
    'bpi/testing/$fileName',
    'testing/$fileName',
  ];
  for (final path in candidates) {
    final file = File(path);
    if (file.existsSync()) return file;
  }
  return File(candidates.first);
}

/// Loads a captured BPI JSON fixture.
Map<String, dynamic> loadBpiFixture(String fileName) {
  final file = resolveBpiFixtureFile(fileName);
  if (!file.existsSync()) {
    throw StateError('BPI fixture not found: ${file.path}');
  }
  return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
}
