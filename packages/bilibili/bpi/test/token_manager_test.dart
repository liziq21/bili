import 'package:bpi/src/model/token_model.dart';
import 'package:bpi/src/chopper/token_manager.dart';
import 'package:bpi/src/chopper/token_storage.dart';
import 'package:test/test.dart';

final class MemoryTokenStorage implements TokenStorage {
  final Map<String, String> values = {};

  @override
  Future<void> deleteToken(String key) async {
    values.remove(key);
  }

  @override
  Future<String?> loadToken(String key) async => values[key];

  @override
  Future<void> saveToken(String key, String token) async {
    values[key] = token;
  }
}

void main() {
  final now = DateTime(2026, 8, 30, 12);

  test('refreshes an expired token and persists the new key', () async {
    final storage = MemoryTokenStorage();
    final manager = TokenManager(storage: storage, clock: () => now);
    await manager.updateToken(
      'wbi',
      ApiToken(
        accessToken: 'old',
        expiresAt: now.subtract(const Duration(minutes: 1)),
      ),
    );

    var fetchCount = 0;
    final key = await manager.getOrRefreshWbiKey(
      key: 'wbi',
      fetcher: () async {
        fetchCount++;
        return 'fresh';
      },
    );

    expect(key, 'fresh');
    expect(fetchCount, 1);
    expect(await manager.getAccessToken('wbi'), 'fresh');
  });

  test('deduplicates concurrent refreshes', () async {
    final manager = TokenManager(clock: () => now);
    var fetchCount = 0;

    Future<String> fetcher() async {
      fetchCount++;
      await Future<void>.delayed(Duration.zero);
      return 'fresh';
    }

    final results = await Future.wait([
      manager.getOrRefreshWbiKey(key: 'wbi', fetcher: fetcher),
      manager.getOrRefreshWbiKey(key: 'wbi', fetcher: fetcher),
    ]);

    expect(results, ['fresh', 'fresh']);
    expect(fetchCount, 1);
  });

  group('a failed refresh', () {
    test('surfaces the error to a single caller only once', () async {
      // 单调用方失败时 completer.future 没人 await：修复前 `completeError`
      // 会作为未处理的异步错误让测试失败（#1215）。
      final manager = TokenManager(clock: () => now);

      await expectLater(
        manager.getOrRefreshWbiKey(
          key: 'wbi',
          fetcher: () async => throw StateError('boom'),
        ),
        throwsStateError,
      );

      // 失败不写入 token，下一次调用必须重新取。
      expect(await manager.getAccessToken('wbi'), isNull);
    });

    test('reaches every concurrent caller with the same error', () async {
      final manager = TokenManager(clock: () => now);
      var fetchCount = 0;

      Future<String> fetcher() async {
        fetchCount++;
        await Future<void>.delayed(Duration.zero);
        throw StateError('boom');
      }

      final results = await Future.wait([
        manager
            .getOrRefreshWbiKey(key: 'wbi', fetcher: fetcher)
            .then<Object>((value) => value, onError: (Object error) => error),
        manager
            .getOrRefreshWbiKey(key: 'wbi', fetcher: fetcher)
            .then<Object>((value) => value, onError: (Object error) => error),
      ]);

      expect(fetchCount, 1);
      expect(results, everyElement(isA<StateError>()));
    });

    test('does not poison the lock for the next attempt', () async {
      // 失败路径必须清掉锁：否则后续调用会一直等待一个已完成的 future。
      final manager = TokenManager(clock: () => now);
      var attempts = 0;

      Future<String> fetcher() async {
        attempts++;
        if (attempts == 1) throw StateError('boom');
        return 'fresh';
      }

      await expectLater(
        manager.getOrRefreshWbiKey(key: 'wbi', fetcher: fetcher),
        throwsStateError,
      );
      final key = await manager.getOrRefreshWbiKey(
        key: 'wbi',
        fetcher: fetcher,
      );

      expect(key, 'fresh');
      expect(attempts, 2);
    });
  });

  test('invalidates a token without removing an active refresh lock', () async {
    final manager = TokenManager(clock: () => now);
    final completer = Future<String>.delayed(
      const Duration(milliseconds: 1),
      () => 'fresh',
    );

    final first = manager.getOrRefreshWbiKey(
      key: 'wbi',
      fetcher: () => completer,
    );
    await manager.deleteToken('wbi');

    expect(await first, 'fresh');
  });
}
