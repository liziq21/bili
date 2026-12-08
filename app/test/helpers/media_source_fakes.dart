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
