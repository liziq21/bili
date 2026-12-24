import 'dart:convert';

import 'package:bpi/bpi.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fixtures.dart';

void main() {
  Map<String, dynamic> loadFake(String key) {
    final file = resolveBpiFixtureFile('$key.json');
    expect(
      file.existsSync(),
      isTrue,
      reason: 'Search suggest fake file should exist at ${file.path}',
    );
    return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  }

  group('NetworkSearchSuggest model tests', () {
    test('deserializes search_suggest.json correctly', () {
      final json = loadFake('search_suggest');
      final data = (json['data'] ?? json) as Map<String, dynamic>;
      final result = NetworkSearchSuggest.fromJson(data);

      expect(result.tag, isNotEmpty);
    });
  });
}
