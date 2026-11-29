import 'package:app/app_scaffold.dart';
import 'package:app/datastore/preferences_data_source.dart';
import 'package:app/domain/sleep_timer_action.dart';
import 'package:app/feature/setting/app_settings.dart';
import 'package:app/feature/setting/player_settings_screen.dart';
import 'package:app/feature/setting/sleep_timer_duration_dialog.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/l10n/localization_file/app_localizations_en.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:model/model.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

Widget _buildScreen(
  PreferencesDataSource preferences, {
  Locale locale = const Locale('zh'),
}) {
  return Provider<PreferencesDataSource>.value(
    value: preferences,
    child: MaterialApp(
      locale: locale,
      localizationsDelegates: const [
        ...AppLocalizations.localizationsDelegates,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: const AppScaffold(child: PlayerSettingsScreen()),
    ),
  );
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

  testWidgets('renders player settings with persisted defaults', (
    tester,
  ) async {
    await tester.pumpWidget(_buildScreen(preferences));
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(PlayerSettingsScreen));
    final l10n = AppLocalizations.of(context)!;

    expect(find.widgetWithText(AppBar, l10n.settingsPlayer), findsOneWidget);
    expect(find.text(l10n.playerDefaultQuality), findsOneWidget);
    expect(find.text(l10n.playerDefaultSpeed), findsOneWidget);
    expect(find.text(l10n.playerSleepTimerDefault), findsOneWidget);
    expect(find.byType(SwitchListTile), findsNWidgets(4));
    expect(find.text(l10n.playerQualityAuto), findsOneWidget);
    expect(find.text('1x'), findsOneWidget);
    expect(find.text(l10n.playerSleepTimerOff), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text(l10n.playerSleepTimerAction),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text(l10n.playerSleepTimerAction), findsOneWidget);
    expect(find.text(l10n.sleepTimerActionNowLabel), findsOneWidget);
  });

  testWidgets('changes player values and writes them to preferences', (
    tester,
  ) async {
    await tester.pumpWidget(_buildScreen(preferences));
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(PlayerSettingsScreen));
    final l10n = AppLocalizations.of(context)!;

    await tester.tap(find.byType(SwitchListTile).first);
    await tester.pump();
    final gestures = await GestureSettings.load(preferences);
    expect(gestures.seekEnabled, isFalse);

    await tester.tap(find.text(l10n.playerDefaultQuality));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.playerQualityHeight('1080')));
    await tester.pumpAndSettle();

    await tester.tap(find.text(l10n.playerDefaultSpeed));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1.5x'));
    await tester.pumpAndSettle();

    await tester.tap(find.text(l10n.playerSleepTimerDefault));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.minutesValue('30')));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text(l10n.playerSleepTimerAction),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text(l10n.playerSleepTimerAction));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.sleepTimerAfterCurrentTitle));
    await tester.pumpAndSettle();

    final settings = await PlayerSettings.load(preferences);
    expect(settings.preferredQualityHeight, 1080);
    expect(settings.preferredQualityStreamId, isNull);
    expect(settings.playbackRate, 1.5);
    expect(settings.sleepTimerDefaultMinutes, 30);
    expect(settings.sleepTimerDefaultAction, SleepTimerAction.afterCurrent);
  });

  testWidgets('persists the close-player default action', (tester) async {
    await tester.pumpWidget(_buildScreen(preferences));
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(PlayerSettingsScreen));
    final l10n = AppLocalizations.of(context)!;

    await tester.scrollUntilVisible(
      find.text(l10n.playerSleepTimerAction),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.text(l10n.playerSleepTimerAction));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.sleepTimerActionExitPlayerLabel));
    await tester.pumpAndSettle();

    final settings = await PlayerSettings.load(preferences);
    expect(settings.sleepTimerDefaultAction, SleepTimerAction.exitPlayer);
    expect(
      await preferences.get(PreferencesKey.sleepTimerDefaultAction),
      isA<Success<String?, Exception>>().having(
        (r) => r.success,
        'value',
        'exitPlayer',
      ),
    );
  });

  testWidgets('migrates the legacy after-current boolean', (tester) async {
    await preferences.set(PreferencesKey.sleepTimerDefaultAfterCurrent, true);

    final settings = await PlayerSettings.load(preferences);

    expect(settings.sleepTimerDefaultAction, SleepTimerAction.afterCurrent);
  });

  testWidgets('saves a custom sleep timer duration', (tester) async {
    await tester.pumpWidget(_buildScreen(preferences));
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(PlayerSettingsScreen));
    final l10n = AppLocalizations.of(context)!;

    await tester.tap(find.text(l10n.playerSleepTimerDefault));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text(l10n.sleepTimerCustom),
      100,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(find.text(l10n.sleepTimerCustom));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '37');
    await tester.tap(find.text(l10n.confirm));
    await tester.pumpAndSettle();

    final settings = await PlayerSettings.load(preferences);
    expect(settings.sleepTimerDefaultMinutes, 37);
    expect(find.text(l10n.sleepTimerCustomValue('37')), findsOneWidget);
  });

  testWidgets(
    'shows the whole invalid-duration message at a large text scale',
    (tester) async {
      final l10n = AppLocalizationsEn();
      await tester.pumpWidget(
        MaterialApp(
          locale: const Locale('en'),
          // 缩放必须装在 MaterialApp 内部：MaterialApp 会用 View 的
          // MediaQuery 覆盖祖先那层，装在外面等于没装。
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(3)),
            child: child!,
          ),
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Center(
              child: SleepTimerDurationDialog(
                title: l10n.sleepTimerCustomTitle,
                minutesLabel: l10n.sleepTimerMinutesHint,
                invalidDurationMessage: l10n.sleepTimerInvalidDuration,
                cancelLabel: l10n.dialogCancel,
                confirmLabel: l10n.confirm,
                minMinutes: 1,
                maxMinutes: 1440,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text(l10n.confirm));
      await tester.pumpAndSettle();

      // Given a 3x text scale, then the validation message wraps instead of
      // being cut off with an ellipsis.
      final paragraph = tester.renderObject<RenderParagraph>(
        find.text(l10n.sleepTimerInvalidDuration),
      );
      expect(paragraph.didExceedMaxLines, isFalse);
    },
  );

  testWidgets('uses English translations when English is selected', (
    tester,
  ) async {
    await tester.pumpWidget(
      _buildScreen(preferences, locale: const Locale('en')),
    );
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(PlayerSettingsScreen));
    final l10n = AppLocalizations.of(context)!;

    expect(l10n.playerDefaultQuality, 'Default video quality');
    expect(l10n.playerGestures, 'Playback gestures');
    expect(l10n.playerSleepTimerAction, 'When the sleep timer ends');
    expect(find.text(l10n.playerDefaultQuality), findsOneWidget);
    expect(find.text('默认画质'), findsNothing);
  });

  testWidgets('exposes selection state for option pickers in player settings', (
    tester,
  ) async {
    await tester.pumpWidget(_buildScreen(preferences));
    await tester.pumpAndSettle();

    final context = tester.element(find.byType(PlayerSettingsScreen));
    final l10n = AppLocalizations.of(context)!;

    await tester.tap(find.text(l10n.playerDefaultQuality));
    await tester.pumpAndSettle();

    final autoTile = tester.widget<ListTile>(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.ancestor(
          of: find.text(l10n.playerQualityAuto),
          matching: find.byType(ListTile),
        ),
      ),
    );
    expect(autoTile.selected, isTrue);

    final p1080Tile = tester.widget<ListTile>(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.ancestor(
          of: find.text(l10n.playerQualityHeight('1080')),
          matching: find.byType(ListTile),
        ),
      ),
    );
    expect(p1080Tile.selected, isFalse);
  });
}
