import 'dart:async';
import 'dart:ui' show SemanticsAction;

import 'package:app/app_scaffold.dart';
import 'package:app/datastore/preferences_data_source.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/player/danmaku/danmaku_settings.dart';
import 'package:app/player/danmaku/danmaku_settings_sheet.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:model/model.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/preferences_fakes.dart';

/// 打开面板的宿主：面板只从播放器界面进入，测试用同样的入口打开。
Widget _host(PreferencesDataSource preferences, {bool provide = true}) {
  final app = MaterialApp(
    locale: const Locale('zh'),
    localizationsDelegates: const [
      ...AppLocalizations.localizationsDelegates,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: AppScaffold(
      child: Scaffold(
        body: Center(
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () => unawaited(showDanmakuSettingsSheet(context)),
              child: Text('open sheet'),
            ),
          ),
        ),
      ),
    ),
  );
  return provide
      ? Provider<PreferencesDataSource>.value(value: preferences, child: app)
      : app;
}

Future<void> _openSheet(WidgetTester tester) async {
  await tester.tap(find.text('open sheet'));
  await tester.pumpAndSettle();
}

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

  testWidgets('renders every danmaku control with the persisted values', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    // When 打开面板。
    await tester.pumpWidget(_host(preferences));
    await _openSheet(tester);

    // Then 开关、四个滑块、三档密度与恢复默认都在，且读到默认值。
    final l10n = AppLocalizations.of(
      tester.element(find.byType(DanmakuSettingsSheet)),
    )!;
    expect(find.text(l10n.danmakuSettingsTitle), findsOneWidget);
    expect(find.byType(SwitchListTile), findsOneWidget);
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isTrue,
    );
    expect(find.byType(Slider), findsNWidgets(4));
    expect(find.text(l10n.fontSize), findsOneWidget);
    expect(find.text(l10n.danmakuDensity), findsOneWidget);
    for (final label in [
      l10n.danmakuDensitySparse,
      l10n.danmakuDensityStandard,
      l10n.danmakuDensityDense,
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text(l10n.danmakuRestoreDefaults), findsOneWidget);
    final segmented = tester.widget<SegmentedButton<DanmakuDensity>>(
      find.byType(SegmentedButton<DanmakuDensity>),
    );
    expect(segmented.selected, {DanmakuDensity.standard});
  });

  testWidgets('persists the danmaku switch immediately', (tester) async {
    // Given 面板已打开。
    await tester.pumpWidget(_host(preferences));
    await _openSheet(tester);

    // When 关闭弹幕。
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();

    // Then 偏好已落盘，面板同步显示关闭。
    expect((await DanmakuSettings.load(preferences)).enabled, isFalse);
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isFalse,
    );
  });

  testWidgets('persists the chosen density preset', (tester) async {
    // Given 面板已打开，密度是默认的标准档。
    await tester.pumpWidget(_host(preferences));
    await _openSheet(tester);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(DanmakuSettingsSheet)),
    )!;

    // When 选密集档。
    await tester.tap(find.text(l10n.danmakuDensityDense));
    await tester.pumpAndSettle();

    // Then 偏好写入稳定字符串，面板选中项跟着变。
    expect(
      (await DanmakuSettings.load(preferences)).density,
      DanmakuDensity.dense,
    );
    expect(
      (await preferences.get(PreferencesKey.danmakuDensity)).successOrNull,
      'dense',
    );
    final segmented = tester.widget<SegmentedButton<DanmakuDensity>>(
      find.byType(SegmentedButton<DanmakuDensity>),
    );
    expect(segmented.selected, {DanmakuDensity.dense});
  });

  testWidgets('explains what the selected density preset changes', (
    tester,
  ) async {
    // Given 面板已打开，默认是标准档。
    await tester.pumpWidget(_host(preferences));
    await _openSheet(tester);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(DanmakuSettingsSheet)),
    )!;
    expect(find.text(l10n.danmakuDensityStandardHint), findsOneWidget);

    // When 切到稀疏档。
    await tester.tap(find.text(l10n.danmakuDensitySparse));
    await tester.pumpAndSettle();

    // Then 说明文字跟着换成稀疏档的含义，标准档说明消失。
    expect(find.text(l10n.danmakuDensitySparseHint), findsOneWidget);
    expect(find.text(l10n.danmakuDensityStandardHint), findsNothing);
    expect(find.text(l10n.danmakuDensityDenseHint), findsNothing);
  });

  testWidgets('previews a slider drag and writes only when it ends', (
    tester,
  ) async {
    // Given 面板已打开，字号滑块停在默认的 18。
    await tester.pumpWidget(_host(preferences));
    await _openSheet(tester);
    final fontSlider = find.byType(Slider).first;

    // When 按住拖动但还没松手。
    final gesture = await tester.startGesture(tester.getCenter(fontSlider));
    await gesture.moveBy(const Offset(60, 0));
    await tester.pump();

    // Then 面板内预览已经变化，存储里仍是旧值。
    final previewed = tester.widget<Slider>(fontSlider).value;
    expect(previewed, isNot(18));
    expect((await DanmakuSettings.load(preferences)).fontSize, 18);

    // When 松手。
    await gesture.up();
    await tester.pumpAndSettle();

    // Then 落盘的就是松手时的值，一次拖动只写一次。
    expect((await DanmakuSettings.load(preferences)).fontSize, previewed);
  });

  testWidgets('flushes the preview when the sheet closes mid-drag', (
    tester,
  ) async {
    // Given 面板已打开。
    await tester.pumpWidget(_host(preferences));
    await _openSheet(tester);
    final fontSlider = find.byType(Slider).first;

    // When 拖动到一半直接关掉面板（不触发 onChangeEnd）。
    final gesture = await tester.startGesture(tester.getCenter(fontSlider));
    await gesture.moveBy(const Offset(60, 0));
    await tester.pump();
    final previewed = tester.widget<Slider>(fontSlider).value;
    Navigator.of(tester.element(find.byType(DanmakuSettingsSheet))).pop();
    await tester.pumpAndSettle();

    // Then 面板关闭时补写了预览值，用户下次打开看到的还是刚才的字号。
    expect((await DanmakuSettings.load(preferences)).fontSize, previewed);
    await gesture.cancel();
  });

  testWidgets('restores every danmaku default', (tester) async {
    // Given 存了一组偏离默认值的配置。
    await const DanmakuSettings(
      enabled: false,
      regularDuration: 14,
      opacity: .4,
      fontSize: 28,
      outlineRadius: .5,
      density: DanmakuDensity.dense,
    ).save(preferences);
    await tester.pumpWidget(_host(preferences));
    await _openSheet(tester);

    // When 点恢复默认。
    final l10n = AppLocalizations.of(
      tester.element(find.byType(DanmakuSettingsSheet)),
    )!;
    await tester.tap(find.text(l10n.danmakuRestoreDefaults));
    await tester.pumpAndSettle();

    // Then 六个字段全部回到默认值，面板同步。
    expect(await DanmakuSettings.load(preferences), const DanmakuSettings());
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isTrue,
    );
    final segmented = tester.widget<SegmentedButton<DanmakuDensity>>(
      find.byType(SegmentedButton<DanmakuDensity>),
    );
    expect(segmented.selected, {DanmakuDensity.standard});
  });

  testWidgets('reports a failed save and falls back to the stored value', (
    tester,
  ) async {
    // Given 偏好存储写不进去。
    final failing = FakePreferencesDataSource()..failWrites = true;
    await tester.pumpWidget(_host(failing));
    await _openSheet(tester);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(DanmakuSettingsSheet)),
    )!;

    // When 关闭弹幕。
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();

    // Then 失败提示画在面板里（SnackBar 会被面板挡住），开关回退到已落盘的
    // 值：面板不能显示一个没写进去的配置。
    expect(
      find.descendant(
        of: find.byType(DanmakuSettingsSheet),
        matching: find.text(l10n.danmakuSettingsSaveFailed),
      ),
      findsOneWidget,
    );
    expect(find.byType(SnackBar), findsNothing);
    expect(
      tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
      isTrue,
    );

    // When 存储恢复后再改一次。
    failing.failWrites = false;
    await tester.tap(find.byType(SwitchListTile));
    await tester.pumpAndSettle();

    // Then 提示消失，说明失败状态跟着下一次成功写入清掉。
    expect(find.text(l10n.danmakuSettingsSaveFailed), findsNothing);
  });

  testWidgets(
    'shows what actually landed when only part of the write succeeds',
    (tester) async {
      // Given 透明度写不进去，其余键可以正常落盘。
      final partial = FakePreferencesDataSource()
        ..failWriteKeys.add(PreferencesKey.danmakuOpacity.name)
        ..seed(PreferencesKey.danmakuOpacity, .4);
      await tester.pumpWidget(_host(partial));
      await _openSheet(tester);
      final l10n = AppLocalizations.of(
        tester.element(find.byType(DanmakuSettingsSheet)),
      )!;

      // When 关闭弹幕：开关写成功，同一次提交里的透明度写失败。
      await tester.tap(find.byType(SwitchListTile));
      await tester.pumpAndSettle();

      // Then 面板按实际落盘结果回填：开关是新值，透明度仍是存储里的旧值，
      // 而不是拿提交前的快照把两个都回滚。
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isFalse,
      );
      expect(find.text('40%'), findsOneWidget);
      expect(find.text(l10n.danmakuSettingsSaveFailed), findsOneWidget);
    },
  );

  testWidgets('merges slider title, value and adjust actions into one node', (
    tester,
  ) async {
    // Given 面板已打开。
    await tester.pumpWidget(_host(preferences));
    await _openSheet(tester);
    final l10n = AppLocalizations.of(
      tester.element(find.byType(DanmakuSettingsSheet)),
    )!;
    final semantics = tester.ensureSemantics();
    await tester.pump();

    // When 读取时长滑块（字号之后的第二个滑块）的语义节点。
    final data = tester
        .getSemantics(find.byType(Slider).at(1))
        .getSemanticsData();

    // Then 标题、当前值与增减动作合并在同一个节点上，标题只播报一次。
    expect(data.label, l10n.regularDanmakuDuration);
    expect(data.value, l10n.secondsValue('8.0'));
    expect(data.hasAction(SemanticsAction.increase), isTrue);
    expect(data.hasAction(SemanticsAction.decrease), isTrue);
    expect(find.bySemanticsLabel(l10n.regularDanmakuDuration), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('renders without a preferences provider', (tester) async {
    // When 在没有偏好存储的环境里打开面板。
    await tester.pumpWidget(_host(preferences, provide: false));
    await _openSheet(tester);

    // Then 控件仍然渲染（只是无法落盘），不抛异常。
    expect(find.byType(DanmakuSettingsSheet), findsOneWidget);
    expect(find.byType(SwitchListTile), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

extension<T> on Result<T, Exception> {
  T? get successOrNull => switch (this) {
    Success(:final success) => success,
    Error() => null,
  };
}
