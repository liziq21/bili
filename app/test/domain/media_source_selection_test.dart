import 'package:app/domain/media_source_selection.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/media_source_fakes.dart';

void main() {
  group('persistMediaSourceSelection', () {
    test('reports saved when the repository accepts the write', () async {
      final userData = RecordingUserDataRepository();

      final result = await persistMediaSourceSelection(
        repository: userData,
        sourceId: 'youtube',
      );

      expect(result, MediaSourceSelectionResult.saved);
      expect(userData.sourceIds, ['youtube']);
    });

    test('reports unavailable when no repository is injected', () async {
      final result = await persistMediaSourceSelection(
        repository: null,
        sourceId: 'youtube',
      );

      expect(result, MediaSourceSelectionResult.unavailable);
    });

    test('reports failed when the repository rejects the write', () async {
      final userData = RecordingUserDataRepository(failOnSetSource: true);

      final result = await persistMediaSourceSelection(
        repository: userData,
        sourceId: 'youtube',
      );

      expect(result, MediaSourceSelectionResult.failed);
    });

    test('reports failed when the repository throws', () async {
      final userData = ThrowingUserDataRepository();

      final result = await persistMediaSourceSelection(
        repository: userData,
        sourceId: 'youtube',
      );

      expect(result, MediaSourceSelectionResult.failed);
      expect(userData.sourceIds, ['youtube']);
    });

    test('lets programming errors propagate', () async {
      final userData = ThrowingUserDataRepository(error: StateError('bad'));

      await expectLater(
        persistMediaSourceSelection(repository: userData, sourceId: 'youtube'),
        throwsA(isA<StateError>()),
      );
      expect(userData.sourceIds, ['youtube']);
    });

    test('serializes writes per repository instance', () async {
      final userData = DeferredUserDataRepository();

      final first = persistMediaSourceSelection(
        repository: userData,
        sourceId: 'a',
      );
      final second = persistMediaSourceSelection(
        repository: userData,
        sourceId: 'b',
      );

      await Future<void>.delayed(Duration.zero);
      // 第二次写入排在第一次之后，第一次完成前不会被调用。
      expect(userData.sourceIds, ['a']);

      userData.completeSource('a');
      expect(await first, MediaSourceSelectionResult.saved);
      await Future<void>.delayed(Duration.zero);
      expect(userData.sourceIds, ['a', 'b']);

      userData.completeSource('b');
      expect(await second, MediaSourceSelectionResult.saved);
    });

    test('a failed write does not block the queued write', () async {
      final userData = DeferredUserDataRepository();

      final first = persistMediaSourceSelection(
        repository: userData,
        sourceId: 'a',
      );
      final second = persistMediaSourceSelection(
        repository: userData,
        sourceId: 'b',
      );

      await Future<void>.delayed(Duration.zero);
      userData.completeSource('a', success: false);
      expect(await first, MediaSourceSelectionResult.failed);

      await Future<void>.delayed(Duration.zero);
      userData.completeSource('b');
      expect(await second, MediaSourceSelectionResult.saved);
      expect(userData.sourceIds, ['a', 'b']);
    });
  });
}
