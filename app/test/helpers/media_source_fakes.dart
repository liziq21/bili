import 'dart:async';

import 'package:app/data/repository/user_data/user_data_repository.dart';
import 'package:data/data.dart';
import 'package:model/model.dart';

export 'package:app/data/repository/user_data/user_data_repository.dart';
export 'package:data/data.dart' show MediaSource;

/// 只声明 id / name 的最小数据源，供源切换相关测试使用。
class const TestMediaSource({
  @override final String id = 'bilibili',
  @override final String name = 'Bilibili',
}) extends MediaSource;

/// 记录 `setSourceId` 调用的 UserDataRepository，其余写操作直接成功。
class RecordingUserDataRepository({final bool failOnSetSource = false})
    implements UserDataRepository {
  final sourceIds = <String>[];

  @override
  Stream<UserData> get data => const Stream.empty();

  @override
  Future<Result<void, Exception>> setSourceId(String sourceId) async {
    sourceIds.add(sourceId);
    if (failOnSetSource) {
      return Result.error(Exception('write failed'));
    }
    return const Result.success(null);
  }

  @override
  Future<Result<void, Exception>> setThemeConfig(
    ThemeConfig themeConfig,
  ) async => const Result.success(null);

  @override
  Future<Result<void, Exception>> setDynamicColorPreference(
    bool useDynamicColor,
  ) async => const Result.success(null);

  @override
  Future<Result<void, Exception>> setFontScale(double fontScale) async =>
      const Result.success(null);
}

/// 写入完成时机由测试控制的 UserDataRepository。
///
/// 每次 `setSourceId` 立即登记一个 pending completer，测试用 [completeSource]
/// 决定成功/失败与完成顺序，用来验证连续换源时的并发行为。
class DeferredUserDataRepository() implements UserDataRepository {
  final sourceIds = <String>[];
  final _pending = <String, Completer<Result<void, Exception>>>{};

  @override
  Stream<UserData> get data => const Stream.empty();

  @override
  Future<Result<void, Exception>> setSourceId(String sourceId) {
    sourceIds.add(sourceId);
    final completer = Completer<Result<void, Exception>>();
    _pending[sourceId] = completer;
    return completer.future;
  }

  bool hasPending(String sourceId) => _pending.containsKey(sourceId);

  void completeSource(String sourceId, {bool success = true}) {
    final completer = _pending.remove(sourceId);
    if (completer == null) {
      throw StateError('No pending source write for $sourceId');
    }
    completer.complete(
      success
          ? const Result.success(null)
          : Result.error(Exception('write failed')),
    );
  }

  @override
  Future<Result<void, Exception>> setThemeConfig(
    ThemeConfig themeConfig,
  ) async => const Result.success(null);

  @override
  Future<Result<void, Exception>> setDynamicColorPreference(
    bool useDynamicColor,
  ) async => const Result.success(null);

  @override
  Future<Result<void, Exception>> setFontScale(double fontScale) async =>
      const Result.success(null);
}
