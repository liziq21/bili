import 'package:app/app_scaffold.dart';
import 'package:app/design/design.dart';
import 'package:app/feature/setting/common_widgets/setting_tiles.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _buildWidget(
  Widget child, {
  TextScaler textScaler = TextScaler.noScaling,
  bool appScaffold = false,
}) {
  return MaterialApp(
    localizationsDelegates: const [
      ...AppLocalizations.localizationsDelegates,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: textScaler),
      child: child!,
    ),
    home: appScaffold
        ? AppScaffold(child: Scaffold(body: child))
        : Scaffold(body: child),
  );
}

void main() {
  group('SettingSectionHeader', () {
    testWidgets('renders the given title', (tester) async {
      await tester.pumpWidget(
        _buildWidget(const SettingSectionHeader(title: 'Playback')),
      );

      expect(find.text('Playback'), findsOneWidget);
    });

    testWidgets('aligns its left edge with the row it introduces', (
      tester,
    ) async {
      // Given a header above a setting row.
      await tester.pumpWidget(
        _buildWidget(
          ListView(
            children: const [
              SettingSectionHeader(title: 'Playback gestures'),
              ListTile(title: Text('Seek')),
            ],
          ),
        ),
      );

      // Then both texts start at the same x (ListTile's contentPadding).
      expect(
        tester.getTopLeft(find.text('Playback gestures')).dx,
        tester.getTopLeft(find.text('Seek')).dx,
      );
    });

    testWidgets('keeps that alignment when the layout scale changes', (
      tester,
    ) async {
      // Given a tablet-sized viewport, where `$styles.insets.sm` no longer
      // equals ListTile's fixed 16dp.
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: MediaQuery(
            data: const MediaQueryData(size: Size(1400, 900)),
            child: AppScaffold(
              child: Scaffold(
                body: ListView(
                  children: const [
                    SettingSectionHeader(title: 'Playback gestures'),
                    ListTile(title: Text('Seek')),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      // Then the header still lines up with the row: it must follow the
      // component's fixed padding, not the scaled token (R2.4).
      expect($styles.scale, greaterThan(1));
      expect(
        tester.getTopLeft(find.text('Playback gestures')).dx,
        tester.getTopLeft(find.text('Seek')).dx,
      );
    });
  });

  group('SettingSwitchTile', () {
    testWidgets('renders title, subtitle, and current value', (tester) async {
      await tester.pumpWidget(
        _buildWidget(
          SettingSwitchTile(
            title: 'Recording',
            subtitle: 'Keep a local history',
            value: true,
            onChanged: (_) {},
          ),
        ),
      );

      expect(find.text('Recording'), findsOneWidget);
      expect(find.text('Keep a local history'), findsOneWidget);
      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value,
        isTrue,
      );
    });

    testWidgets('reports the toggled value when tapped', (tester) async {
      bool? reported;
      await tester.pumpWidget(
        _buildWidget(
          SettingSwitchTile(
            title: 'Recording',
            value: true,
            onChanged: (value) => reported = value,
          ),
        ),
      );

      await tester.tap(find.byType(SwitchListTile));
      await tester.pump();

      expect(reported, isFalse);
    });

    testWidgets('shows a tooltip only when one is provided', (tester) async {
      await tester.pumpWidget(
        _buildWidget(
          SettingSwitchTile(
            title: 'Videos',
            value: true,
            tooltip: 'Videos: visible',
            onChanged: (_) {},
          ),
        ),
      );

      expect(
        find.byWidgetPredicate(
          (widget) => widget is Tooltip && widget.message == 'Videos: visible',
        ),
        findsOneWidget,
      );
    });
  });

  group('SettingValueTile', () {
    testWidgets('shows the current value and invokes onTap', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        _buildWidget(
          SettingValueTile(
            title: 'Quality',
            subtitle: 'Default video quality',
            value: '1080p',
            onTap: () => tapped = true,
          ),
        ),
      );

      expect(find.text('Quality'), findsOneWidget);
      expect(find.text('1080p'), findsOneWidget);

      await tester.tap(find.text('Quality'));
      await tester.pump();

      expect(tapped, isTrue);
    });
  });

  group('SettingPickerOption', () {
    testWidgets('marks the selected option and invokes onTap', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        _buildWidget(
          SettingPickerOption(
            title: 'Dark',
            selected: true,
            onTap: () => tapped = true,
          ),
        ),
      );

      expect(tester.widget<ListTile>(find.byType(ListTile)).selected, isTrue);
      expect(find.byIcon(AppIcons.check), findsOneWidget);

      await tester.tap(find.text('Dark'));
      await tester.pump();

      expect(tapped, isTrue);
    });

    testWidgets('does not show a check for an unselected option', (
      tester,
    ) async {
      await tester.pumpWidget(
        _buildWidget(
          SettingPickerOption(title: 'Light', selected: false, onTap: () {}),
        ),
      );

      expect(find.byIcon(AppIcons.check), findsNothing);
    });
  });

  group('SettingPickerTitle', () {
    testWidgets('aligns its left edge with the options below it', (
      tester,
    ) async {
      await tester.pumpWidget(
        _buildWidget(
          ListView(
            children: [
              const SettingPickerTitle(title: 'Theme'),
              SettingPickerOption(title: 'Dark', selected: true, onTap: () {}),
            ],
          ),
        ),
      );

      expect(
        tester.getTopLeft(find.text('Theme')).dx,
        tester.getTopLeft(find.text('Dark')).dx,
      );
    });

    testWidgets('keeps that alignment when the layout scale changes', (
      tester,
    ) async {
      // Given a tablet-sized viewport, where `$styles.insets.sm` no longer
      // equals ListTile's fixed 16dp.
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: MediaQuery(
            data: const MediaQueryData(size: Size(1400, 900)),
            child: AppScaffold(
              child: Scaffold(
                body: ListView(
                  children: [
                    const SettingPickerTitle(title: 'Theme'),
                    SettingPickerOption(
                      title: 'Dark',
                      selected: true,
                      onTap: () {},
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );

      // Then the title still follows the component's fixed padding (R2.4)
      // instead of a screen-scaled token.
      expect(
        tester.getTopLeft(find.text('Theme')).dx,
        tester.getTopLeft(find.text('Dark')).dx,
      );
    });
  });

  group('showSettingPicker', () {
    testWidgets('reports the chosen value and closes the sheet', (
      tester,
    ) async {
      int? selected;
      await tester.pumpWidget(
        _buildWidget(
          Builder(
            builder: (context) => TextButton(
              onPressed: () => showSettingPicker<int>(
                context: context,
                title: 'Columns',
                selected: 1,
                choices: const [
                  SettingPickerChoice(1, 'One'),
                  SettingPickerChoice(2, 'Two'),
                ],
                onSelected: (value) => selected = value,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Columns'), findsOneWidget);

      await tester.tap(find.text('Two'));
      await tester.pumpAndSettle();

      expect(selected, 2);
      expect(find.text('Columns'), findsNothing);
    });
  });

  group('SettingActionTile', () {
    testWidgets('renders icon, title, subtitle, and chevron', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        _buildWidget(
          SettingActionTile(
            icon: AppIcons.danmakuOn,
            title: 'Danmaku settings',
            subtitle: 'Configure danmaku',
            showChevron: true,
            onTap: () => tapped = true,
          ),
        ),
      );

      expect(find.byIcon(AppIcons.danmakuOn), findsOneWidget);
      expect(find.byIcon(AppIcons.chevronRight), findsOneWidget);
      expect(find.text('Danmaku settings'), findsOneWidget);
      expect(find.text('Configure danmaku'), findsOneWidget);

      await tester.tap(find.text('Danmaku settings'));
      await tester.pump();

      expect(tapped, isTrue);
    });

    testWidgets('hides the chevron when disabled', (tester) async {
      await tester.pumpWidget(
        _buildWidget(
          SettingActionTile(
            icon: AppIcons.deleteSweep,
            title: 'Clear cache',
            onTap: () {},
          ),
        ),
      );

      expect(find.byIcon(AppIcons.chevronRight), findsNothing);
    });
  });

  group('SettingTextTile', () {
    testWidgets('shows the current value and reports trimmed input', (
      tester,
    ) async {
      // Given a free-text tile showing its current value.
      String? changed;
      await tester.pumpWidget(
        _buildWidget(
          SettingTextTile(
            title: 'Channel name',
            value: 'Old',
            onChanged: (value) => changed = value,
          ),
        ),
      );
      expect(find.text('Channel name'), findsOneWidget);
      expect(find.text('Old'), findsOneWidget);

      // When the tile is tapped, the text edited, and the dialog confirmed.
      await tester.tap(find.text('Channel name'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '  New name  ');
      final okLabel = MaterialLocalizations.of(
        tester.element(find.byType(AlertDialog)),
      ).okButtonLabel;
      await tester.tap(find.widgetWithText(TextButton, okLabel));
      await tester.pumpAndSettle();

      // Then the trimmed input is reported.
      expect(changed, 'New name');
    });

    testWidgets('leaves the value unchanged when cancelled', (tester) async {
      // Given a free-text tile.
      var calls = 0;
      await tester.pumpWidget(
        _buildWidget(
          SettingTextTile(
            title: 'Channel name',
            value: 'Old',
            onChanged: (_) => calls++,
          ),
        ),
      );

      // When the dialog is opened and cancelled.
      await tester.tap(find.text('Channel name'));
      await tester.pumpAndSettle();
      final cancelLabel = MaterialLocalizations.of(
        tester.element(find.byType(AlertDialog)),
      ).cancelButtonLabel;
      await tester.tap(find.widgetWithText(TextButton, cancelLabel));
      await tester.pumpAndSettle();

      // Then nothing is reported.
      expect(calls, 0);
    });

    testWidgets('reports input submitted from the keyboard', (tester) async {
      // Given an open free-text dialog.
      String? changed;
      await tester.pumpWidget(
        _buildWidget(
          SettingTextTile(
            title: 'Channel name',
            value: 'Old',
            onChanged: (value) => changed = value,
          ),
        ),
      );
      await tester.tap(find.text('Channel name'));
      await tester.pumpAndSettle();

      // When the user submits from the keyboard instead of tapping OK.
      await tester.enterText(find.byType(TextField), 'Typed');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      // Then the typed text is reported.
      expect(changed, 'Typed');
    });
  });

  group('SettingMultiSelectTile', () {
    const options = <SettingMultiSelectOption<String>>[
      SettingMultiSelectOption('a', 'Alpha'),
      SettingMultiSelectOption('b', 'Beta'),
      SettingMultiSelectOption('c', 'Gamma'),
    ];

    testWidgets('shows selected labels and reports the new selection', (
      tester,
    ) async {
      // Given a multi-select tile with one selected option.
      Set<String>? changed;
      await tester.pumpWidget(
        _buildWidget(
          SettingMultiSelectTile<String>(
            title: 'Tabs',
            options: options,
            selected: const {'a'},
            onChanged: (value) => changed = value,
          ),
        ),
      );
      expect(find.text('Tabs'), findsOneWidget);
      expect(find.text('Alpha'), findsOneWidget);

      // When another option is checked and the sheet confirmed.
      await tester.tap(find.text('Tabs'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(CheckboxListTile, 'Gamma'));
      await tester.pump();
      final okLabel = MaterialLocalizations.of(
        tester.element(find.byType(CheckboxListTile).first),
      ).okButtonLabel;
      await tester.tap(find.widgetWithText(TextButton, okLabel));
      await tester.pumpAndSettle();

      // Then the new selection is reported.
      expect(changed, {'a', 'c'});
    });

    testWidgets('unselecting an option removes it from the result', (
      tester,
    ) async {
      // Given a multi-select tile with two selected options.
      Set<String>? changed;
      await tester.pumpWidget(
        _buildWidget(
          SettingMultiSelectTile<String>(
            title: 'Tabs',
            options: options,
            selected: const {'a', 'b'},
            onChanged: (value) => changed = value,
          ),
        ),
      );

      // When one of them is unchecked and the sheet confirmed.
      await tester.tap(find.text('Tabs'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(CheckboxListTile, 'Alpha'));
      await tester.pump();
      final okLabel = MaterialLocalizations.of(
        tester.element(find.byType(CheckboxListTile).first),
      ).okButtonLabel;
      await tester.tap(find.widgetWithText(TextButton, okLabel));
      await tester.pumpAndSettle();

      // Then only the remaining option is reported.
      expect(changed, {'b'});
    });

    testWidgets('drops selected values that are not in the options', (
      tester,
    ) async {
      // Given a selection that includes a value absent from the options.
      Set<String>? changed;
      await tester.pumpWidget(
        _buildWidget(
          SettingMultiSelectTile<String>(
            title: 'Tabs',
            options: options,
            selected: const {'a', 'z'},
            onChanged: (value) => changed = value,
          ),
        ),
      );

      // When the sheet is confirmed without any change.
      await tester.tap(find.text('Tabs'));
      await tester.pumpAndSettle();
      final okLabel = MaterialLocalizations.of(
        tester.element(find.byType(CheckboxListTile).first),
      ).okButtonLabel;
      await tester.tap(find.widgetWithText(TextButton, okLabel));
      await tester.pumpAndSettle();

      // Then the unknown value is dropped.
      expect(changed, {'a'});
    });
  });

  group('setting row trailing budget', () {
    // Longer than any of the widths under test can show in the trailing slot.
    const longValue =
        'A deliberately long summary that overflows a fixed 160dp slot';

    Future<void> pumpTile(
      WidgetTester tester,
      Widget tile, {
      required double width,
      double height = 800,
      TextScaler textScaler = TextScaler.noScaling,
    }) async {
      tester.view.physicalSize = Size(width, height);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      // AppScaffold derives `$styles` from this viewport, so the rows read a
      // style owned by this test instead of whatever an earlier test left in
      // the global.
      await tester.pumpWidget(
        _buildWidget(tile, textScaler: textScaler, appScaffold: true),
      );
    }

    testWidgets('caps a long value at a share of a narrow row', (tester) async {
      // Given a 320dp row whose value cannot fit in the trailing slot.
      await pumpTile(
        tester,
        SettingValueTile(title: 'Quality', value: longValue, onTap: () {}),
        width: 320,
      );

      // Then the value is ellipsized inside 45% of the row instead of
      // squeezing the title or overflowing.
      expect(find.text('Quality'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.text(longValue)).width,
        lessThanOrEqualTo(320 * 0.45 + 0.5),
      );
    });

    testWidgets('leaves a short value at its intrinsic width', (tester) async {
      // Given a narrow row with a value that fits.
      await pumpTile(
        tester,
        SettingValueTile(title: 'Quality', value: '1080p', onTap: () {}),
        width: 320,
      );

      // Then the budget is a maximum, not a fixed width.
      expect(tester.getSize(find.text('1080p')).width, lessThan(320 * 0.45));
    });

    testWidgets('lets a long value use a wide row', (tester) async {
      // Given a 1280dp row, where a fixed 160dp cap would truncate early.
      await pumpTile(
        tester,
        SettingValueTile(title: 'Quality', value: longValue, onTap: () {}),
        width: 1280,
      );

      // Then the summary grows with the row.
      expect(tester.takeException(), isNull);
      final width = tester.getSize(find.text(longValue)).width;
      expect(width, greaterThan(160));
      expect(width, lessThanOrEqualTo(1280 * 0.45 + 0.5));
    });

    testWidgets('lets text and multi-select summaries use a wide row', (
      tester,
    ) async {
      // Given text and multi-select rows on a wide viewport.
      await pumpTile(
        tester,
        Column(
          children: [
            SettingTextTile(
              title: 'Channel name',
              value: longValue,
              onChanged: (_) {},
            ),
            SettingMultiSelectTile<String>(
              title: 'Tabs',
              options: const [
                SettingMultiSelectOption('a', longValue),
                SettingMultiSelectOption('b', 'Beta'),
              ],
              selected: const {'a'},
              onChanged: (_) {},
            ),
          ],
        ),
        width: 1280,
      );

      // Then neither summary is held at the old fixed 160dp cap.
      expect(find.text(longValue), findsNWidgets(2));
      for (var i = 0; i < 2; i++) {
        expect(
          tester.getSize(find.text(longValue).at(i)).width,
          greaterThan(160),
        );
      }
    });

    testWidgets('keeps all three rows overflow-free at 1.3x text scale', (
      tester,
    ) async {
      // Given the three setting rows stacked on a narrow viewport with
      // enlarged text.
      await pumpTile(
        tester,
        Column(
          children: [
            SettingValueTile(title: 'Quality', value: longValue, onTap: () {}),
            SettingTextTile(
              title: 'Channel name',
              value: longValue,
              onChanged: (_) {},
            ),
            SettingMultiSelectTile<String>(
              title: 'Tabs',
              options: const [
                SettingMultiSelectOption('a', longValue),
                SettingMultiSelectOption('b', 'Beta'),
              ],
              selected: const {'a'},
              onChanged: (_) {},
            ),
          ],
        ),
        width: 320,
        textScaler: const TextScaler.linear(1.3),
      );

      // Then every summary stays inside the same budget and nothing overflows.
      expect(tester.takeException(), isNull);
      expect(find.text(longValue), findsNWidgets(3));
      for (var i = 0; i < 3; i++) {
        expect(
          tester.getSize(find.text(longValue).at(i)).width,
          lessThanOrEqualTo(320 * 0.45 + 0.5),
        );
      }
    });

    testWidgets('shows only the chevron when a multi-select has no selection', (
      tester,
    ) async {
      // Given a multi-select row with nothing selected.
      await pumpTile(
        tester,
        SettingMultiSelectTile<String>(
          title: 'Tabs',
          options: const [
            SettingMultiSelectOption('a', 'Alpha'),
            SettingMultiSelectOption('b', 'Beta'),
          ],
          selected: const {},
          onChanged: (_) {},
        ),
        width: 320,
      );

      // Then the trailing slot holds no summary text, only the chevron.
      expect(find.byIcon(AppIcons.chevronRight), findsOneWidget);
      expect(find.text('Alpha'), findsNothing);
      expect(find.text('Beta'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('keeps the budget when the layout scale changes', (
      tester,
    ) async {
      // Given a narrow row at the base layout scale.
      await pumpTile(
        tester,
        SettingValueTile(title: 'Quality', value: longValue, onTap: () {}),
        width: 320,
      );
      final baseHeight = tester.getSize(find.text(longValue)).height;

      // When the same row is rendered on a tablet viewport, where AppScaffold
      // raises `$styles.scale` and every text token grows with it.
      await pumpTile(
        tester,
        SettingValueTile(title: 'Quality', value: longValue, onTap: () {}),
        width: 1400,
        height: 900,
      );

      // Then the scaled style is what actually rendered, and the summary still
      // stays inside the row's share.
      expect($styles.scale, greaterThan(1));
      expect(
        tester.getSize(find.text(longValue)).height,
        greaterThan(baseHeight),
      );
      expect(
        tester.getSize(find.text(longValue)).width,
        lessThanOrEqualTo(1400 * 0.45 + 0.5),
      );
    });
  });
}
