import 'package:app/domain/paged_request.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('RequestGeneration', () {
    test('starts empty and hands out increasing generations', () {
      final generation = RequestGeneration();

      expect(generation.current, 0);

      final first = generation.begin();
      final second = generation.begin();

      expect(first, 1);
      expect(second, 2);
      expect(generation.current, second);
    });

    test('only the newest generation is current', () {
      final generation = RequestGeneration();
      final stale = generation.begin();
      final fresh = generation.begin();

      expect(generation.isCurrent(fresh), isTrue);
      expect(generation.isCurrent(stale), isFalse);
    });

    test('starting a generation invalidates the previous one', () {
      final generation = RequestGeneration();
      final inFlight = generation.begin();
      expect(generation.isCurrent(inFlight), isTrue);

      generation.begin();

      expect(generation.isCurrent(inFlight), isFalse);
    });
  });

  group('hasNextSourcePage', () {
    test('treats totalPages as an inclusive reachable upper bound', () {
      expect(hasNextSourcePage(pageKey: 1, totalPages: 1), isFalse);
      expect(hasNextSourcePage(pageKey: 1, totalPages: 2), isTrue);
      expect(hasNextSourcePage(pageKey: 2, totalPages: 2), isFalse);
      expect(hasNextSourcePage(pageKey: 3, totalPages: 2), isFalse);
    });

    test('never offers a page before the first one', () {
      expect(hasNextSourcePage(pageKey: 0, totalPages: 2), isFalse);
      expect(hasNextSourcePage(pageKey: -1, totalPages: 2), isFalse);
    });
  });
}
