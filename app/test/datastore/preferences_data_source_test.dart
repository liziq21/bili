import 'dart:async';

import 'package:app/datastore/preferences_data_source.dart';
import 'package:app/datastore/preferences_key_set.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:model/model.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

/// 聚合 [PreferencesKey.sourceId] 与 [PreferencesKey.themeConfig] 两个 key，
/// 用于验证 streamOfSet 的聚合语义。
class _SourceAndThemeSet() implements PreferencesKeySet<String> {
  @override
  List<PreferencesKey<Object?>> get keys => [
    PreferencesKey.sourceId,
    PreferencesKey.themeConfig,
  ];

  @override
  String fromJson(Map<String, Object?> json) =>
      '${json['SOURCE_ID'] ?? '-'}/${json['THEME_CONFIG'] ?? '-'}';
}

/// 平台假件：getPreferences 恒抛异常，模拟底层存储读失败。
final class _ThrowingPlatform() extends SharedPreferencesAsyncPlatform {
  @override
  Future<Map<String, Object>> getPreferences(
    GetPreferencesParameters parameters,
    SharedPreferencesOptions options,
  ) async {
    throw Exception('simulated platform read failure');
  }

  @override
  Future<Set<String>> getKeys(
    GetPreferencesParameters parameters,
    SharedPreferencesOptions options,
  ) async {
    throw Exception('simulated platform read failure');
  }

  @override
  Future<String?> getString(
    String key,
    SharedPreferencesOptions options,
  ) async => null;

  @override
  Future<bool?> getBool(String key, SharedPreferencesOptions options) async =>
      null;

  @override
  Future<double?> getDouble(
    String key,
    SharedPreferencesOptions options,
  ) async => null;

  @override
  Future<int?> getInt(String key, SharedPreferencesOptions options) async =>
      null;

  @override
  Future<List<String>?> getStringList(
    String key,
    SharedPreferencesOptions options,
  ) async => null;

  @override
  Future<void> setString(
    String key,
    String value,
    SharedPreferencesOptions options,
  ) async {}

  @override
  Future<void> setBool(
    String key,
    bool value,
    SharedPreferencesOptions options,
  ) async {}

  @override
  Future<void> setDouble(
    String key,
    double value,
    SharedPreferencesOptions options,
  ) async {}

  @override
  Future<void> setInt(
    String key,
    int value,
    SharedPreferencesOptions options,
  ) async {}

  @override
  Future<void> setStringList(
    String key,
    List<String> value,
    SharedPreferencesOptions options,
  ) async {}

  @override
  Future<void> clear(
    ClearPreferencesParameters parameters,
    SharedPreferencesOptions options,
  ) async {}
}

/// 平台假件：第一次 [getBool] 立刻取到快照后阻塞返回，制造「初始读取已经
/// 拿到旧值、却在写入之后才回到数据源」的竞态窗口。
final class _GatedBoolReadPlatform(
  final SharedPreferencesAsyncPlatform _delegate,
) extends SharedPreferencesAsyncPlatform {
  final Completer<void> _started = Completer<void>();
  final Completer<void> _released = Completer<void>();
  bool _gated = false;

  /// 第一次被门控的读取已经取到快照。
  Future<void> get started => _started.future;

  /// 放行被门控的读取，让它带着写入之前的快照返回。
  void release() => _released.complete();

  @override
  Future<bool?> getBool(String key, SharedPreferencesOptions options) async {
    final snapshot = await _delegate.getBool(key, options);
    if (_gated) return snapshot;
    _gated = true;
    _started.complete();
    await _released.future;
    return snapshot;
  }

  @override
  Future<Map<String, Object>> getPreferences(
    GetPreferencesParameters parameters,
    SharedPreferencesOptions options,
  ) => _delegate.getPreferences(parameters, options);

  @override
  Future<Set<String>> getKeys(
    GetPreferencesParameters parameters,
    SharedPreferencesOptions options,
  ) => _delegate.getKeys(parameters, options);

  @override
  Future<String?> getString(String key, SharedPreferencesOptions options) =>
      _delegate.getString(key, options);

  @override
  Future<double?> getDouble(String key, SharedPreferencesOptions options) =>
      _delegate.getDouble(key, options);

  @override
  Future<int?> getInt(String key, SharedPreferencesOptions options) =>
      _delegate.getInt(key, options);

  @override
  Future<List<String>?> getStringList(
    String key,
    SharedPreferencesOptions options,
  ) => _delegate.getStringList(key, options);

  @override
  Future<void> setString(
    String key,
    String value,
    SharedPreferencesOptions options,
  ) => _delegate.setString(key, value, options);

  @override
  Future<void> setBool(
    String key,
    bool value,
    SharedPreferencesOptions options,
  ) => _delegate.setBool(key, value, options);

  @override
  Future<void> setDouble(
    String key,
    double value,
    SharedPreferencesOptions options,
  ) => _delegate.setDouble(key, value, options);

  @override
  Future<void> setInt(
    String key,
    int value,
    SharedPreferencesOptions options,
  ) => _delegate.setInt(key, value, options);

  @override
  Future<void> setStringList(
    String key,
    List<String> value,
    SharedPreferencesOptions options,
  ) => _delegate.setStringList(key, value, options);

  @override
  Future<void> clear(
    ClearPreferencesParameters parameters,
    SharedPreferencesOptions options,
  ) => _delegate.clear(parameters, options);
}

/// 平台假件：门控写入 `slow` 的落盘时机，制造「后调用的写入先完成」的窗口。
final class _GatedStringWritePlatform() extends InMemorySharedPreferencesAsync {
  this : super.empty();

  final Completer<void> _started = Completer<void>();
  final Completer<void> _released = Completer<void>();

  /// 被门控的写入已经开始，但还没有落盘。
  Future<void> get started => _started.future;

  /// 放行被门控的写入。
  void release() => _released.complete();

  @override
  Future<bool> setString(
    String key,
    String value,
    SharedPreferencesOptions options,
  ) async {
    if (value == 'slow' && !_started.isCompleted) {
      _started.complete();
      await _released.future;
    }
    return super.setString(key, value, options);
  }
}

/// 平台假件：可在运行中打开 [getPreferences] 的失败，用于验证刷新失败后的
/// 缓存失效与重新读取。
final class _ToggleableReadFailurePlatform()
    extends InMemorySharedPreferencesAsync {
  this : super.empty();

  bool failReads = false;

  @override
  Future<Map<String, Object>> getPreferences(
    GetPreferencesParameters parameters,
    SharedPreferencesOptions options,
  ) async {
    if (failReads) throw Exception('simulated platform read failure');
    return super.getPreferences(parameters, options);
  }
}

/// 平台假件：门控第一次 [getPreferences] 的返回时机，并可开关后续读取的失败，
/// 用于验证「在途初始读取被写入作废后仍能重新读取」。
final class _GatedReadPlatform() extends InMemorySharedPreferencesAsync {
  this : super.empty();

  bool failReads = false;
  bool _gated = false;
  final Completer<void> _started = Completer<void>();
  final Completer<void> _released = Completer<void>();

  /// 被门控的读取已经发出请求。
  Future<void> get started => _started.future;

  /// 放行被门控的读取。
  void release() => _released.complete();

  @override
  Future<Map<String, Object>> getPreferences(
    GetPreferencesParameters parameters,
    SharedPreferencesOptions options,
  ) async {
    if (!_gated) {
      _gated = true;
      _started.complete();
      await _released.future;
    }
    if (failReads) throw Exception('simulated platform read failure');
    return super.getPreferences(parameters, options);
  }
}

/// 让已排队的微任务与零延迟异步读取全部落地。
Future<void> _settle() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late InMemorySharedPreferencesAsync inMemory;
  late PreferencesDataSource ds;

  setUp(() {
    inMemory = InMemorySharedPreferencesAsync.empty();
    SharedPreferencesAsyncPlatform.instance = inMemory;
    ds = PreferencesDataSource(sharedPreferences: SharedPreferencesAsync());
  });

  tearDown(() {
    ds.dispose();
  });

  group('PreferencesKey values and defaults', () {
    test('returns null when a nullable String key is unset', () async {
      final Result<String?, Exception> result = await ds.get(
        PreferencesKey.sourceId,
      );

      expect(result.isSuccess(), isTrue);
      expect((result as Success<String?, Exception>).success, isNull);
    });

    test('reads back the value written to a nullable String key', () async {
      await ds.set(PreferencesKey.sourceId, 'bilibili');

      final Result<String?, Exception> result = await ds.get(
        PreferencesKey.sourceId,
      );

      expect(result.isSuccess(), isTrue);
      expect((result as Success<String?, Exception>).success, 'bilibili');
    });

    test('falls back to the declared true default for bool', () async {
      // useDynamicColor 的默认值是 true，读默认值而不是 false 才能让首次启动
      // 进入动态取色。
      final result = await ds.get(PreferencesKey.useDynamicColor);

      expect((result as Success<bool, Exception>).success, isTrue);
    });

    test('falls back to the declared default for String', () async {
      final result = await ds.get(PreferencesKey.themeConfig);

      expect((result as Success<String, Exception>).success, 'FOLLOW_SYSTEM');
    });

    test('returns an error when the stored value has the wrong type', () async {
      final invalidData = InMemorySharedPreferencesAsync.withData({
        'USE_DYNAMIC_COLOR': 'true',
      });
      SharedPreferencesAsyncPlatform.instance = invalidData;

      final dataSource = PreferencesDataSource(
        sharedPreferences: SharedPreferencesAsync(),
      );
      addTearDown(dataSource.dispose);

      final result = await dataSource.get(PreferencesKey.useDynamicColor);

      expect(result, isA<Error<bool, Exception>>());
      expect(
        (result as Error<bool, Exception>).error.toString(),
        contains('String'),
      );
    });

    test('returns an error instead of writing a mismatched value', () async {
      final dynamic key = PreferencesKey.useDynamicColor;
      final dynamic value = 'true';

      final result = await ds.set(key, value);

      expect(result, isA<Error<void, Exception>>());
      final readBack = await ds.get(PreferencesKey.useDynamicColor);
      expect((readBack as Success<bool, Exception>).success, isTrue);
    });

    test('reads back false after writing false to a bool key', () async {
      await ds.set(PreferencesKey.useDynamicColor, false);

      final result = await ds.get(PreferencesKey.useDynamicColor);

      expect((result as Success<bool, Exception>).success, isFalse);
    });

    test('does not cross values between bool and String keys', () async {
      // 若 set 的类型分发把 bool 落到 String 分支，或 get 的类型判定把
      // SOURCE_ID 当成 bool 读，读回值会互换。
      await ds.set(PreferencesKey.themeConfig, 'DARK');
      await ds.set(PreferencesKey.useDynamicColor, false);

      final theme = await ds.get(PreferencesKey.themeConfig);
      final dynamicColor = await ds.get(PreferencesKey.useDynamicColor);

      expect((theme as Success<String, Exception>).success, 'DARK');
      expect((dynamicColor as Success<bool, Exception>).success, isFalse);
    });

    test('treats writing null as removal and falls back to default', () async {
      await ds.set(PreferencesKey.useDynamicColor, false);
      await ds.set(PreferencesKey.useDynamicColor, null);

      final result = await ds.get(PreferencesKey.useDynamicColor);

      expect((result as Success<bool, Exception>).success, isTrue);
    });
  });

  group('data stream', () {
    test('emits UserData after a write', () async {
      // 订阅时 onListen 会先读一次并发出当时的快照，所以要跳过第一次、
      // 取写入后的那次发射。
      final values = <String?>[];
      final sub = ds.data.listen((d) => values.add(d.sourceId));

      await ds.set(PreferencesKey.sourceId, 'bilibili');
      await Future<void>.delayed(Duration.zero);

      await sub.cancel();
      expect(values, [null, 'bilibili']);
    });

    test('emits default UserData when nothing was written', () async {
      final emitted = ds.data.first;

      final data = await emitted;
      expect(data.sourceId, isNull);
      expect(data.useDynamicColor, isTrue);
    });

    test('shares one broadcast stream across repeated data access', () async {
      // 每个订阅者都收到同一批事件，说明底层 controller 是共享的；判据用
      // 订阅行为而不是 stream 对象的标识——同一 controller 的 .stream 每次
      // 访问都会返回新的包装器，identical 恒为 false。
      final a = <String?>[];
      final b = <String?>[];
      final subA = ds.data.listen((d) => a.add(d.sourceId));
      final subB = ds.data.listen((d) => b.add(d.sourceId));

      await ds.set(PreferencesKey.sourceId, 'bilibili');
      await Future<void>.delayed(Duration.zero);

      await subA.cancel();
      await subB.cancel();
      expect(a, isNotEmpty);
      expect(b, a);
    });
  });

  group('streamOf caching and updates', () {
    test('delivers the same events to two subscribers of one key', () async {
      final a = <bool>[];
      final b = <bool>[];
      final subA = ds.streamOf(PreferencesKey.useDynamicColor).listen(a.add);
      final subB = ds.streamOf(PreferencesKey.useDynamicColor).listen(b.add);

      await ds.set(PreferencesKey.useDynamicColor, false);
      await Future<void>.delayed(Duration.zero);

      await subA.cancel();
      await subB.cancel();
      expect(a, [true, false]);
      expect(b, a);
    });

    test('delivers the new value to an existing subscriber', () async {
      final values = <bool>[];
      final sub = ds
          .streamOf(PreferencesKey.useDynamicColor)
          .listen(values.add);

      await ds.set(PreferencesKey.useDynamicColor, false);
      await Future<void>.delayed(Duration.zero);

      await sub.cancel();
      expect(values, [
        true,
        false,
      ], reason: 'default first, then the written value');
    });

    test('keeps streams of different keys independent', () async {
      final sourceValues = <String?>[];
      final themeValues = <String>[];
      final sub1 = ds
          .streamOf(PreferencesKey.sourceId)
          .listen(sourceValues.add);
      final sub2 = ds
          .streamOf(PreferencesKey.themeConfig)
          .listen(themeValues.add);

      await ds.set(PreferencesKey.sourceId, 'bilibili');
      await Future<void>.delayed(Duration.zero);

      await sub1.cancel();
      await sub2.cancel();
      expect(sourceValues.last, 'bilibili');
      expect(themeValues.last, 'FOLLOW_SYSTEM');
    });

    test(
      're-reads current value when subscribing again after cancel',
      () async {
        final sub = ds.streamOf(PreferencesKey.useDynamicColor).listen((_) {});
        await sub.cancel();

        await ds.set(PreferencesKey.useDynamicColor, false);

        // 重新订阅必须读到 false（当前值）而不是默认值 true。
        final again = ds.streamOf(PreferencesKey.useDynamicColor);
        final value = await again.first;

        expect(value, isFalse);
      },
    );
  });

  group('streamOfSet aggregation', () {
    test('emits a new aggregate when any member key is written', () async {
      final values = <String>[];
      final sub = ds.streamOfSet(_SourceAndThemeSet()).listen(values.add);

      await ds.set(PreferencesKey.sourceId, 'bilibili');
      await Future<void>.delayed(Duration.zero);

      await sub.cancel();
      expect(values.last, contains('bilibili'));
    });

    test(
      'delivers the same aggregate to two subscribers of one keySet',
      () async {
        final a = <String>[];
        final b = <String>[];
        final subA = ds.streamOfSet(_SourceAndThemeSet()).listen(a.add);
        final subB = ds.streamOfSet(_SourceAndThemeSet()).listen(b.add);

        await ds.set(PreferencesKey.sourceId, 'bilibili');
        await Future<void>.delayed(Duration.zero);

        await subA.cancel();
        await subB.cancel();
        expect(a, isNotEmpty);
        expect(b, a);
      },
    );
  });

  group('multi-subscriber initial value', () {
    test(
      'replays the current value to a subscriber that joins later',
      () async {
        // Given a first subscriber that already received the persisted value.
        final first = <bool>[];
        final initial = Completer<void>();
        final firstSub = ds.streamOf(PreferencesKey.useDynamicColor).listen((
          value,
        ) {
          first.add(value);
          if (!initial.isCompleted) initial.complete();
        });
        await initial.future;
        expect(first, [true]);

        // When a second subscriber joins the same key.
        final late = <bool>[];
        final lateSub = ds
            .streamOf(PreferencesKey.useDynamicColor)
            .listen(late.add);
        await _settle();

        // Then it gets the current value too, and both keep receiving updates.
        expect(late, [true]);

        await ds.set(PreferencesKey.useDynamicColor, false);
        await _settle();

        await firstSub.cancel();
        await lateSub.cancel();
        expect(first, [true, false]);
        expect(late, [true, false]);
      },
    );

    test(
      'replays the current aggregate to a late key-set subscriber',
      () async {
        // 同一个 keySet 实例才是同一个缓存键；每次 new 一个实例会各自建流。
        final keySet = _SourceAndThemeSet();
        final first = <String>[];
        final initial = Completer<void>();
        final firstSub = ds.streamOfSet(keySet).listen((value) {
          first.add(value);
          if (!initial.isCompleted) initial.complete();
        });
        await initial.future;
        expect(first, ['-/-']);

        final late = <String>[];
        final lateSub = ds.streamOfSet(keySet).listen(late.add);
        await _settle();
        expect(late, ['-/-']);

        await ds.set(PreferencesKey.sourceId, 'bilibili');
        await _settle();

        await firstSub.cancel();
        await lateSub.cancel();
        expect(late, ['-/-', 'bilibili/-']);
      },
    );

    test('replays the latest UserData to a late data subscriber', () async {
      final first = <String?>[];
      final initial = Completer<void>();
      final firstSub = ds.data.listen((data) {
        first.add(data.sourceId);
        if (!initial.isCompleted) initial.complete();
      });
      await initial.future;
      expect(first, [null]);

      final late = <String?>[];
      final lateSub = ds.data.listen((data) => late.add(data.sourceId));
      await _settle();
      expect(late, [null]);

      await firstSub.cancel();
      await lateSub.cancel();
    });

    test('an in-flight initial read cannot overwrite a newer write', () async {
      // Given an initial read that already captured the pre-write value but has
      // not returned to the data source yet.
      final gated = _GatedBoolReadPlatform(
        InMemorySharedPreferencesAsync.empty(),
      );
      SharedPreferencesAsyncPlatform.instance = gated;
      final dataSource = PreferencesDataSource(
        sharedPreferences: SharedPreferencesAsync(),
      );
      addTearDown(dataSource.dispose);

      final values = <bool>[];
      final sub = dataSource
          .streamOf(PreferencesKey.useDynamicColor)
          .listen(values.add);
      await gated.started;

      // When a write lands while that read is still blocked.
      await dataSource.set(PreferencesKey.useDynamicColor, false);
      await _settle();
      expect(values, [false]);

      // Then the stale snapshot is dropped instead of overriding the write.
      gated.release();
      await _settle();

      await sub.cancel();
      expect(values, [false]);
    });
  });

  group('write ordering', () {
    test('concurrent writes land and publish in call order', () async {
      // Given a store whose first write is still blocked on the platform.
      final platform = _GatedStringWritePlatform();
      SharedPreferencesAsyncPlatform.instance = platform;
      final dataSource = PreferencesDataSource(
        sharedPreferences: SharedPreferencesAsync(),
      );
      addTearDown(dataSource.dispose);

      final values = <String?>[];
      final sub = dataSource
          .streamOf(PreferencesKey.sourceId)
          .listen(values.add);
      await _settle();

      // When a second write is issued behind the blocked one and both land.
      final first = dataSource.set(PreferencesKey.sourceId, 'slow');
      final second = dataSource.set(PreferencesKey.sourceId, 'fast');
      await platform.started;
      platform.release();
      expect((await first).isError(), isFalse);
      expect((await second).isError(), isFalse);
      await _settle();

      await sub.cancel();

      // Then the later call wins, in the stream and in the store.
      expect(values, [null, 'slow', 'fast']);
      final stored = await dataSource.get(PreferencesKey.sourceId);
      expect(stored.getOrThrow(), 'fast');
    });

    test('a write queued before dispose still precedes a later one', () async {
      final platform = _GatedStringWritePlatform();
      SharedPreferencesAsyncPlatform.instance = platform;
      final dataSource = PreferencesDataSource(
        sharedPreferences: SharedPreferencesAsync(),
      );
      addTearDown(dataSource.dispose);

      // Given one write blocked on the platform and another queued behind it.
      final slow = dataSource.set(PreferencesKey.sourceId, 'slow');
      final queued = dataSource.set(PreferencesKey.sourceId, 'old');
      await platform.started;

      // When the source is disposed and a new write is issued on the same key.
      dataSource.dispose();
      final fresh = dataSource.set(PreferencesKey.sourceId, 'new');
      platform.release();
      await Future.wait([slow, queued, fresh]);

      // Then the queued write is not lost from the ordering: the newest wins.
      final stored = await dataSource.get(PreferencesKey.sourceId);
      expect(stored.getOrThrow(), 'new');
    });
  });

  group('refresh failure', () {
    test('a data refresh failure is delivered and not replayed', () async {
      final platform = _ToggleableReadFailurePlatform();
      SharedPreferencesAsyncPlatform.instance = platform;
      final dataSource = PreferencesDataSource(
        sharedPreferences: SharedPreferencesAsync(),
      );
      addTearDown(dataSource.dispose);

      final values = <String?>[];
      final errors = <Object>[];
      final sub = dataSource.data.listen(
        (data) => values.add(data.sourceId),
        onError: errors.add,
      );
      await _settle();
      expect(values, [null]);

      // When the write lands but the aggregate refresh read fails.
      platform.failReads = true;
      final result = await dataSource.set(PreferencesKey.sourceId, 'bilibili');
      await _settle();

      // Then the failure reaches the subscriber instead of being swallowed.
      expect(errors, hasLength(1));

      // And a subscriber joining afterwards re-reads instead of replaying the
      // pre-failure snapshot.
      platform.failReads = false;
      final late = await dataSource.data.first;
      expect(late.sourceId, 'bilibili');
      await sub.cancel();
      expect(result.isError(), isFalse);
    });

    test(
      'recovers after a failed refresh discards the in-flight read',
      () async {
        final platform = _GatedReadPlatform();
        SharedPreferencesAsyncPlatform.instance = platform;
        final dataSource = PreferencesDataSource(
          sharedPreferences: SharedPreferencesAsync(),
        );
        addTearDown(dataSource.dispose);

        final values = <String?>[];
        final errors = <Object>[];
        final sub = dataSource.data.listen(
          (data) => values.add(data.sourceId),
          onError: errors.add,
        );
        await platform.started;

        // 初始读取还在路上时写入成功，但这次刷新读取失败。
        platform.failReads = true;
        await dataSource.set(PreferencesKey.sourceId, 'bilibili');
        await _settle();
        expect(errors, hasLength(1));
        expect(values, isEmpty);

        // 放行被作废的读取后，数据源应重新读取并给出当前值。
        platform.failReads = false;
        platform.release();
        await _settle();

        expect(values, ['bilibili']);
        await sub.cancel();
      },
    );

    test(
      'every affected key-set is invalidated when a refresh fails',
      () async {
        final platform = _ToggleableReadFailurePlatform();
        SharedPreferencesAsyncPlatform.instance = platform;
        final dataSource = PreferencesDataSource(
          sharedPreferences: SharedPreferencesAsync(),
        );
        addTearDown(dataSource.dispose);

        // _SourceAndThemeSet 没有重写相等性，两个实例是两个独立的缓存条目。
        final firstSet = _SourceAndThemeSet();
        final secondSet = _SourceAndThemeSet();
        final firstErrors = <Object>[];
        final secondErrors = <Object>[];
        final subA = dataSource
            .streamOfSet(firstSet)
            .listen((_) {}, onError: firstErrors.add);
        final subB = dataSource
            .streamOfSet(secondSet)
            .listen((_) {}, onError: secondErrors.add);
        await _settle();
        expect(firstErrors, isEmpty);
        expect(secondErrors, isEmpty);

        platform.failReads = true;
        final result = await dataSource.set(
          PreferencesKey.sourceId,
          'bilibili',
        );
        await _settle();

        // 每个受影响的集合都要收到错误并失效缓存，而不是只有第一个。
        expect(result.isError(), isTrue);
        expect(firstErrors, hasLength(1));
        expect(secondErrors, hasLength(1));

        platform.failReads = false;
        final late = await dataSource.streamOfSet(secondSet).first;
        expect(late, 'bilibili/-');
        await subA.cancel();
        await subB.cancel();
      },
    );

    test('a key-set refresh failure is delivered and not replayed', () async {
      final platform = _ToggleableReadFailurePlatform();
      SharedPreferencesAsyncPlatform.instance = platform;
      final dataSource = PreferencesDataSource(
        sharedPreferences: SharedPreferencesAsync(),
      );
      addTearDown(dataSource.dispose);

      final keySet = _SourceAndThemeSet();
      final values = <String>[];
      final errors = <Object>[];
      final sub = dataSource
          .streamOfSet(keySet)
          .listen(values.add, onError: errors.add);
      await _settle();
      expect(values, ['-/-']);

      platform.failReads = true;
      final result = await dataSource.set(PreferencesKey.sourceId, 'bilibili');
      await _settle();

      // 写入成功但聚合读取失败：订阅者收到错误，set 也报告失败。
      expect(errors, hasLength(1));
      expect(result.isError(), isTrue);

      platform.failReads = false;
      final late = await dataSource.streamOfSet(keySet).first;
      expect(late, 'bilibili/-');
      await sub.cancel();
    });
  });

  group('dispose', () {
    test('closes single-value and key-set streams', () async {
      var keyDone = false;
      var keySetDone = false;
      final keySub = ds
          .streamOf(PreferencesKey.useDynamicColor)
          .listen((_) {}, onDone: () => keyDone = true);
      final keySetSub = ds
          .streamOfSet(_SourceAndThemeSet())
          .listen((_) {}, onDone: () => keySetDone = true);
      await _settle();

      ds.dispose();
      await _settle();

      expect(keyDone, isTrue);
      expect(keySetDone, isTrue);
      await keySub.cancel();
      await keySetSub.cancel();
    });

    test('does not close a stream created after dispose', () async {
      final before = ds.streamOf(PreferencesKey.useDynamicColor).listen((_) {});
      await _settle();
      ds.dispose();

      await ds.set(PreferencesKey.useDynamicColor, false);

      // 重新订阅必须读到当前值，且不会被上一次 dispose 的关闭影响。
      final value = await ds.streamOf(PreferencesKey.useDynamicColor).first;
      expect(value, isFalse);
      await before.cancel();
    });

    test(
      'disposing while the initial read is in flight raises no error',
      () async {
        final gated = _GatedBoolReadPlatform(
          InMemorySharedPreferencesAsync.empty(),
        );
        SharedPreferencesAsyncPlatform.instance = gated;
        final dataSource = PreferencesDataSource(
          sharedPreferences: SharedPreferencesAsync(),
        );
        final sub = dataSource
            .streamOf(PreferencesKey.useDynamicColor)
            .listen((_) {});
        await gated.started;

        dataSource.dispose();
        gated.release();
        await _settle();

        await sub.cancel();
      },
    );

    test('closes the global data stream', () async {
      var dataDone = false;
      final values = <String?>[];
      final sub = ds.data.listen(
        (data) => values.add(data.sourceId),
        onDone: () => dataDone = true,
      );
      await _settle();
      expect(values, [null]);

      ds.dispose();
      await _settle();

      expect(dataDone, isTrue);
      await sub.cancel();
    });

    test('rebuilds a usable data stream after dispose', () async {
      // 必须先访问 data 把流建出来并持有订阅：否则 dispose 时 _dataStream
      // 本就是 null，「置空」与否无观测差异，这条用例就成假绿。
      final before = ds.data.listen((_) {});
      await _settle();

      ds.dispose();
      await _settle();

      // dispose 只置空引用、不置新值，所以重取应重新读盘并发射当前数据。
      final value = await ds.data.first;
      expect(value.sourceId, isNull);
      expect(value.useDynamicColor, isTrue);
      await before.cancel();
    });

    test('still receives writes on the rebuilt stream after dispose', () async {
      final before = ds.data.listen((_) {});
      await _settle();
      ds.dispose();
      await _settle();

      final values = <String?>[];
      final sub = ds.data.listen((d) => values.add(d.sourceId));

      await ds.set(PreferencesKey.sourceId, 'bilibili');
      await Future<void>.delayed(Duration.zero);

      await sub.cancel();
      await before.cancel();
      // 若 dispose 未置空 _dataStream，这里拿到的是已关闭的流，永远收不到写入。
      expect(values, [null, 'bilibili']);
    });

    test('can be called repeatedly without throwing', () async {
      ds.dispose();

      expect(ds.dispose, returnsNormally);
      expect(ds.dispose, returnsNormally);
    });
    test(
      'propagates a read failure as a stream error instead of hanging',
      () async {
        // UserData.fromJson or _pref.getAll() throwing inside the
        // onListen callback must surface as a stream error; previously the
        // exception was swallowed and AppBloc stayed on Loading forever.
        SharedPreferencesAsyncPlatform.instance = _ThrowingPlatform();
        final failing = PreferencesDataSource(
          sharedPreferences: SharedPreferencesAsync(),
        );

        await expectLater(failing.data.first, throwsA(isA<Object>()));

        failing.dispose();
      },
    );
  });
}
