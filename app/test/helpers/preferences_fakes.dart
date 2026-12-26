import 'dart:async';

import 'package:app/datastore/preferences_data_source.dart';
import 'package:app/datastore/preferences_key_set.dart';
import 'package:model/model.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

/// 把异步偏好平台换成内存实现，并返回绑定其上的数据源。
///
/// 这是 SharedPreferences 官方的测试接缝；调用方在 `setUp` 里重新安装，
/// 每个用例拿到独立的内存存储，不跨用例共享。
PreferencesDataSource useInMemoryPreferences() {
  SharedPreferencesAsyncPlatform.instance =
      InMemorySharedPreferencesAsync.empty();
  return PreferencesDataSource(sharedPreferences: SharedPreferencesAsync());
}

/// 内存版偏好存储：记录读写，可注入延迟与写入失败。
///
/// 用 `PreferencesKey.name` 作键：`PreferencesKey<T>` 的泛型参数不可协变，
/// 无法放进同一个 `Map<PreferencesKey, Object?>` 里做类型安全的读写。
class FakePreferencesDataSource() implements PreferencesDataSource {
  final Map<String, Object?> _values = {};

  /// 按调用顺序记录读取过的键名。
  final List<String> readKeys = [];

  /// 成功写入的 (键名, 值)。
  final List<(String, Object?)> writes = [];

  /// 为 true 时所有写入都返回失败，不落库。
  bool failWrites = false;

  /// 只让这些键的写入失败，模拟部分写入成功。
  final Set<String> failWriteKeys = {};

  /// 为 true 时所有读取都返回失败。
  bool failReads = false;

  /// 非 null 时，写入会等它完成，用于模拟慢写入。
  Completer<void>? writeGate;

  /// 非 null 时，读取 [delayedKey] 会等它完成，用于模拟慢读取。
  Completer<void>? delay;

  /// 需要延迟的键名；配合 [delay] 使用。
  String? delayedKey;

  void seed<T>(PreferencesKey<T> key, T value) => _values[key.name] = value;

  Object? storedValue(String keyName) => _values[keyName];

  @override
  Future<Result<T, Exception>> get<T>(PreferencesKey<T> key) async {
    readKeys.add(key.name);
    if (failReads) return Result.error(Exception('read failed'));
    final pending = delay;
    if (pending != null && delayedKey == key.name) await pending.future;
    final value = _values[key.name];
    return Result.success(value is T ? value : key.defaultValue);
  }

  @override
  Future<Result<void, Exception>> set<T>(
    PreferencesKey<T> prefKey,
    T? value,
  ) async {
    final gate = writeGate;
    if (gate != null) await gate.future;
    if (failWrites || failWriteKeys.contains(prefKey.name)) {
      return Result.error(Exception('write failed'));
    }
    if (value == null) {
      _values.remove(prefKey.name);
    } else {
      _values[prefKey.name] = value;
    }
    writes.add((prefKey.name, value));
    return const Result.success(null);
  }

  @override
  Stream<UserData> get data => const Stream.empty();

  @override
  Stream<T> streamOf<T>(PreferencesKey<T> key) => const Stream.empty();

  @override
  Stream<T> streamOfSet<T>(PreferencesKeySet<T> keySet) => const Stream.empty();

  @override
  void dispose() {}
}
