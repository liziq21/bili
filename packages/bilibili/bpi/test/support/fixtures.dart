import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';

/// Loads a captured JSON fixture from the package's `testing/` directory.
///
/// `bpi` tests run with the package directory as the working directory, so the
/// path stays relative. The fixture name is passed at each call site so the
/// expected payload remains visible next to the endpoint assertions instead of
/// being hidden behind a shared constant.
Map<String, dynamic> loadJsonFixture(String fileName) {
  final file = File('testing/$fileName');
  expect(
    file.existsSync(),
    isTrue,
    reason: 'Fixture file testing/$fileName should exist',
  );
  return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
}
