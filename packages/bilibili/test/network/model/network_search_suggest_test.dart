
import 'package:bpi/bpi.dart';
import 'package:flutter_test/flutter_test.dart';
import '../../support/fixtures.dart';

void main() {
  Map<String, dynamic> loadFake(String key) => loadBpiFixture('${key}.json');

  group('NetworkSearchSuggest model tests', () {
    test('deserializes search_suggest.json correctly', () {
      final json = loadFake('search_suggest');
      final data = (json['data'] ?? json) as Map<String, dynamic>;
      final result = NetworkSearchSuggest.fromJson(data);

      expect(result.tag, isNotEmpty);
    });
  });
}
