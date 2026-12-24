import 'package:test/test.dart';

import 'fixtures.dart';

void main() {
  test('loads a captured JSON fixture from the testing directory', () {
    final json = loadJsonFixture('popular.json');

    expect(json['code'], 0);
    expect(json['data'], isA<Map<String, dynamic>>());
  });

  test('reports the missing file name when the fixture is absent', () {
    expect(
      () => loadJsonFixture('missing_fixture.json'),
      throwsA(
        isA<TestFailure>().having(
          (failure) => '${failure.message}',
          'message',
          contains('testing/missing_fixture.json'),
        ),
      ),
    );
  });
}
