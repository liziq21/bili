import 'dart:async';

import 'package:app/data/repository/user_data/user_data_repository.dart';
import 'package:data/data.dart';
import 'package:model/model.dart';

export 'package:app/data/repository/user_data/user_data_repository.dart';
export 'package:data/data.dart' show MediaSource;

/// 只声明 id / name 的最小数据源，供源切换相关测试使用。
class const TestMediaSource({
  @override final String id = 'bilibili',
  @override final SourceCapabilities capabilities = const SourceCapabilities(),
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

/// `setSourceId` 直接抛出异常的 UserDataRepository。
///
/// 默认抛 [Exception]，用来验证持久化 helper 会把仓库异常收敛为失败结果；
/// 传入 [error] 可抛 [Error] 验证编程错误不被吞掉。
class ThrowingUserDataRepository({final Object? error})
    implements UserDataRepository {
  final sourceIds = <String>[];

  @override
  Stream<UserData> get data => const Stream.empty();

  @override
  Future<Result<void, Exception>> setSourceId(String sourceId) async {
    sourceIds.add(sourceId);
    throw error ?? Exception('write threw');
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
  final _pending =
      <({String sourceId, Completer<Result<void, Exception>> completer})>[];

  @override
  Stream<UserData> get data => const Stream.empty();

  @override
  Future<Result<void, Exception>> setSourceId(String sourceId) {
    sourceIds.add(sourceId);
    final completer = Completer<Result<void, Exception>>();
    _pending.add((sourceId: sourceId, completer: completer));
    return completer.future;
  }

  bool hasPending(String sourceId) =>
      _pending.any((entry) => entry.sourceId == sourceId);

  /// 完成该来源最早的一次待处理写入，重复来源也能各自完成。
  void completeSource(String sourceId, {bool success = true}) {
    final index = _pending.indexWhere((entry) => entry.sourceId == sourceId);
    if (index < 0) {
      throw StateError('No pending source write for $sourceId');
    }
    final entry = _pending.removeAt(index);
    entry.completer.complete(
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
