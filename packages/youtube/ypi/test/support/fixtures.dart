import 'dart:convert';
import 'dart:io';

/// Loads a captured YPI JSON fixture from package or workspace test cwd.
String loadYpiFixtureText(String fileName) {
  final candidates = [
    'packages/youtube/ypi/testing/$fileName',
    'testing/$fileName',
  ];
  for (final path in candidates) {
    final file = File(path);
    if (file.existsSync()) return file.readAsStringSync();
  }
  throw StateError('YPI fixture not found: $fileName');
}

Map<String, dynamic> loadYpiFixture(String fileName) =>
    jsonDecode(loadYpiFixtureText(fileName)) as Map<String, dynamic>;
