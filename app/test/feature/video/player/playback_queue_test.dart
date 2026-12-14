import 'package:app/feature/video/player/playback_queue.dart';
import 'package:data/data.dart';
import 'package:test/test.dart';

/// [PlaybackQueue] 的纯数据规则。
///
/// 队列顺序、条目身份和待刷新标记都曾经埋在播放控制器里，只能在原生播放器
/// 的编排中顺带验证；抽出来后这些规则可以单独钉住。
void main() {
  MediaStream streamOf(String name) =>
      MediaStream(videoUrl: 'https://cdn.example.com/$name.m4s');

  PlaybackQueueItem itemOf(String name, {String? videoId}) => PlaybackQueueItem(
    stream: streamOf(name),
    videoId: videoId ?? name,
    title: 'title-$name',
  );

  group('PlaybackQueue identity', () {
    test('allocateId hands out distinct increasing ids', () {
      final queue = PlaybackQueue();

      final first = queue.allocateId();
      final second = queue.allocateId();

      expect(first, '0');
      expect(second, '1');
    });

    test('replaceAll keeps a supplied id and assigns one to the rest', () {
      final queue = PlaybackQueue();

      queue.replaceAll([
        itemOf('a').copyWith(id: 'kept'),
        itemOf('b'),
        itemOf('c'),
      ]);

      expect(queue.items.map((item) => item.id), ['kept', '0', '1']);
    });

    test('add appends with a fresh identity', () {
      final queue = PlaybackQueue();
      queue.replaceAll([itemOf('a')]);

      queue.add(itemOf('b'));

      expect(queue.items.map((item) => item.videoId), ['a', 'b']);
      expect(queue.items.map((item) => item.id), ['0', '1']);
    });

    test('withIdentity leaves an existing id alone', () {
      final queue = PlaybackQueue();

      final resolved = queue.withIdentity(itemOf('a').copyWith(id: 'kept'));

      expect(resolved.id, 'kept');
    });

    test('withIdentity treats an empty id as missing', () {
      final queue = PlaybackQueue();

      final resolved = queue.withIdentity(itemOf('a').copyWith(id: ''));

      expect(resolved.id, '0');
    });
  });

  group('PlaybackQueue ordering', () {
    test('move treats the target as the index after removal', () {
      final queue = PlaybackQueue();
      queue.replaceAll([itemOf('a'), itemOf('b'), itemOf('c'), itemOf('d')]);

      queue.move(0, 2);

      expect(queue.items.map((item) => item.videoId), ['b', 'c', 'a', 'd']);
    });

    test('move ignores an index outside the queue', () {
      final queue = PlaybackQueue();
      queue.replaceAll([itemOf('a'), itemOf('b')]);

      queue.move(0, 2);
      queue.move(-1, 0);

      expect(queue.items.map((item) => item.videoId), ['a', 'b']);
    });

    test('removeAt drops the item and reports it', () {
      final queue = PlaybackQueue();
      queue.replaceAll([itemOf('a'), itemOf('b'), itemOf('c')]);

      final removed = queue.removeAt(1);

      expect(removed?.videoId, 'b');
      expect(queue.items.map((item) => item.videoId), ['a', 'c']);
    });

    test('removeAt returns null outside the queue and keeps it unchanged', () {
      final queue = PlaybackQueue();
      queue.replaceAll([itemOf('a')]);

      expect(queue.removeAt(3), isNull);
      expect(queue.length, 1);
    });

    test('streams follow the item order', () {
      final queue = PlaybackQueue();
      queue.replaceAll([itemOf('a'), itemOf('b')]);
      queue.move(0, 1);

      expect(queue.streams.map((stream) => stream.videoUrl), [
        'https://cdn.example.com/b.m4s',
        'https://cdn.example.com/a.m4s',
      ]);
    });

    test('items snapshot is immutable and replaced on mutation', () {
      final queue = PlaybackQueue();
      queue.replaceAll([itemOf('a')]);
      final before = queue.items;

      queue.add(itemOf('b'));

      expect(() => before.add(itemOf('c')), throwsUnsupportedError);
      expect(identical(queue.items, before), isFalse);
    });
  });

  group('PlaybackQueue stream replacement', () {
    test('replaceStream keeps identity and metadata', () {
      final queue = PlaybackQueue();
      queue.replaceAll([itemOf('a')]);
      final id = queue.idAt(0);

      queue.replaceStream(0, streamOf('a-reissued'));

      expect(queue.items.single.id, id);
      expect(queue.items.single.title, 'title-a');
      expect(queue.items.single.stream.videoUrl, contains('a-reissued'));
    });

    test('replaceStream reports a miss outside the queue', () {
      final queue = PlaybackQueue();
      queue.replaceAll([itemOf('a')]);

      expect(queue.replaceStream(1, streamOf('b')), isFalse);
      expect(queue.streams.single.videoUrl, contains('a.m4s'));
    });

    test('updateMetadata keeps identity and ignores a miss', () {
      final queue = PlaybackQueue();
      queue.replaceAll([itemOf('a')]);
      final id = queue.idAt(0);

      queue.updateMetadata(0, title: 'renamed');
      queue.updateMetadata(5, title: 'dropped');

      expect(queue.items.single.id, id);
      expect(queue.items.single.title, 'renamed');
    });
  });

  group('PlaybackQueue lookup', () {
    test('indexOfId finds the item even after a move', () {
      final queue = PlaybackQueue();
      queue.replaceAll([itemOf('a'), itemOf('b')]);
      final idOfA = queue.idAt(0);
      queue.move(0, 1);

      expect(queue.indexOfId(idOfA!), 1);
    });

    test('lastIndexWhereVideoId prefers the later duplicate', () {
      final queue = PlaybackQueue();
      queue.replaceAll([
        itemOf('a', videoId: 'v1'),
        itemOf('b', videoId: 'v2'),
        itemOf('c', videoId: 'v1'),
      ]);

      expect(queue.lastIndexWhereVideoId('v1'), 2);
      expect(queue.lastIndexWhereVideoId('missing'), -1);
    });

    test('streamAt and idAt answer null outside the queue', () {
      final queue = PlaybackQueue();
      queue.replaceAll([itemOf('a')]);

      expect(queue.streamAt(-1), isNull);
      expect(queue.streamAt(1), isNull);
      expect(queue.idAt(1), isNull);
    });
  });

  group('PlaybackQueue stale markers', () {
    test('takeStale reports a marker once', () {
      final queue = PlaybackQueue();
      queue.replaceAll([itemOf('a')]);
      final id = queue.idAt(0)!;

      queue.markStale(id);

      expect(queue.takeStale(id), isTrue);
      expect(queue.takeStale(id), isFalse);
    });

    test('removeAt drops the marker of the removed item', () {
      final queue = PlaybackQueue();
      queue.replaceAll([itemOf('a'), itemOf('b')]);
      final id = queue.idAt(1)!;
      queue.markStale(id);

      queue.removeAt(1);

      expect(queue.takeStale(id), isFalse);
    });

    test('replaceAll clears markers left by the previous queue', () {
      final queue = PlaybackQueue();
      queue.replaceAll([itemOf('a')]);
      final id = queue.idAt(0)!;
      queue.markStale(id);

      queue.replaceAll([itemOf('b')]);

      expect(queue.takeStale(id), isFalse);
    });

    test('unmarkStale forgets a marker without reporting it', () {
      final queue = PlaybackQueue();
      queue.replaceAll([itemOf('a')]);
      final id = queue.idAt(0)!;
      queue.markStale(id);

      queue.unmarkStale(id);

      expect(queue.takeStale(id), isFalse);
    });
  });

  group('PlaybackQueue mode', () {
    test('is inactive until activated', () {
      final queue = PlaybackQueue();

      expect(queue.isActive, isFalse);

      queue.activate();
      expect(queue.isActive, isTrue);

      queue.deactivate();
      expect(queue.isActive, isFalse);
    });
  });
}
