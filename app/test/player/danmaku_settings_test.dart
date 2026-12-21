import 'package:app/datastore/preferences_data_source.dart';
import 'package:app/player/danmaku/danmaku_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:model/model.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  late PreferencesDataSource preferences;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    preferences = PreferencesDataSource(
      sharedPreferences: SharedPreferencesAsync(),
    );
  });

  tearDown(() => preferences.dispose());

  group('DanmakuDensity', () {
    test('round-trips every preset through its stable string', () {
      for (final density in DanmakuDensity.values) {
        // When 用写入偏好的字符串读回。
        final restored = DanmakuDensity.fromStorage(density.storageValue);

        // Then 读回的就是同一档。
        expect(restored, density);
        expect(density.storageValue, density.name);
      }
    });

    test('falls back to standard for unknown or missing values', () {
      // Then 旧数据损坏、未来版本写入的新档位、以及没有存过都回退标准档。
      expect(DanmakuDensity.fromStorage('ultra'), DanmakuDensity.standard);
      expect(DanmakuDensity.fromStorage(''), DanmakuDensity.standard);
      expect(DanmakuDensity.fromStorage(null), DanmakuDensity.standard);
    });

    test('orders lane and gap scaling monotonically', () {
      // Then 稀疏档轨道最少、间隔最大，密集档相反。
      expect(
        DanmakuDensity.sparse.laneScale,
        lessThan(DanmakuDensity.standard.laneScale),
      );
      expect(
        DanmakuDensity.standard.laneScale,
        lessThan(DanmakuDensity.dense.laneScale),
      );
      expect(
        DanmakuDensity.sparse.gapScale,
        greaterThan(DanmakuDensity.standard.gapScale),
      );
      expect(
        DanmakuDensity.standard.gapScale,
        greaterThan(DanmakuDensity.dense.gapScale),
      );
    });
  });

  group('DanmakuSettings', () {
    test('defaults to the standard density', () {
      expect(const DanmakuSettings().density, DanmakuDensity.standard);
    });

    test('loads the constructor defaults from an empty store', () async {
      // Given 从未保存过弹幕偏好。
      // When 读取配置。
      final settings = await DanmakuSettings.load(preferences);

      // Then 读到的就是构造函数的默认值：偏好键的缺省值不会把默认值覆盖
      // 回旧值（描边半径曾在偏好层固定为 2，使新默认值永远不生效）。
      expect(settings, const DanmakuSettings());
      expect(settings.outlineRadius, 1);
    });

    test('loads legacy preferences without a density key', () async {
      // Given 只有旧版本五个键的偏好。
      await preferences.set(PreferencesKey.danmakuEnabled, false);
      await preferences.set(PreferencesKey.danmakuFontSize, 24.0);

      // When 读取配置。
      final settings = await DanmakuSettings.load(preferences);

      // Then 旧值生效，密度回退标准档。
      expect(settings.enabled, isFalse);
      expect(settings.fontSize, 24);
      expect(settings.density, DanmakuDensity.standard);
    });

    test('loads an unrecognized density as standard', () async {
      // Given 存了一个当前版本不认识的档位字符串。
      await preferences.set(PreferencesKey.danmakuDensity, 'ultra');

      // When 读取配置。
      final settings = await DanmakuSettings.load(preferences);

      // Then 回退标准档，不抛异常。
      expect(settings.density, DanmakuDensity.standard);
    });

    test('saves and reloads every field including density', () async {
      // Given 一份全字段都偏离默认值的配置。
      const settings = DanmakuSettings(
        enabled: false,
        regularDuration: 12,
        opacity: .5,
        fontSize: 26,
        outlineRadius: 1.5,
        density: DanmakuDensity.dense,
      );

      // When 保存后重新读取。
      await settings.save(preferences);
      final restored = await DanmakuSettings.load(preferences);

      // Then 六个字段全部原样读回。
      expect(restored, settings);
    });

    test('writes the standard density when saving defaults', () async {
      // Given 从未保存过弹幕配置。
      expect(
        (await preferences.get(PreferencesKey.danmakuDensity)).successOrNull,
        'standard',
      );

      // When 保存默认配置。
      await const DanmakuSettings().save(preferences);

      // Then 密度键以稳定字符串写入标准档。
      expect(
        (await preferences.get(PreferencesKey.danmakuDensity)).successOrNull,
        'standard',
      );
    });

    test('copyWith overrides only the named fields', () {
      // Given 一份自定义配置。
      const base = DanmakuSettings(
        fontSize: 22,
        density: DanmakuDensity.sparse,
      );

      // When 只改密度。
      final changed = base.copyWith(density: DanmakuDensity.dense);

      // Then 其余字段保持原值。
      expect(changed.density, DanmakuDensity.dense);
      expect(changed.fontSize, 22);
      expect(changed.enabled, base.enabled);
      expect(changed.regularDuration, base.regularDuration);
      expect(changed.opacity, base.opacity);
      expect(changed.outlineRadius, base.outlineRadius);
    });
  });
}

extension<T> on Result<T, Exception> {
  T? get successOrNull => switch (this) {
    Success(:final success) => success,
    Error() => null,
  };
}
