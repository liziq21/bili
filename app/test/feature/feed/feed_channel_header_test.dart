import 'package:app/app_scaffold.dart';
import 'package:app/design/design.dart';
import 'package:app/feature/feed/feed_state.dart';
import 'package:app/feature/feed/widgets/feed_channel_header.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _buildHeader({
  required FeedChannelGroup group,
  required bool expanded,
  required VoidCallback onToggle,
  required VoidCallback onMarkRead,
  TextScaler textScaler = TextScaler.noScaling,
  bool disableAnimations = false,
}) {
  return MaterialApp(
    localizationsDelegates: const [
      ...AppLocalizations.localizationsDelegates,
      ...GlobalMaterialLocalizations.delegates,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('zh'),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: textScaler, disableAnimations: disableAnimations),
      child: child!,
    ),
    home: AppScaffold(
      child: Scaffold(
        body: Align(
          alignment: Alignment.topCenter,
          child: FeedChannelHeader(
            group: group,
            expanded: expanded,
            onToggle: onToggle,
            onMarkChannelRead: onMarkRead,
          ),
        ),
      ),
    ),
  );
}

void main() {
  const read = FeedChannelGroup(channelId: 'c1', channelName: 'Channel One');
  const unread = FeedChannelGroup(
    channelId: 'c1',
    channelName: 'Channel One',
    unreadCount: 3,
  );

  Future<void> pumpHeader(
    WidgetTester tester, {
    required FeedChannelGroup group,
    bool expanded = true,
    VoidCallback? onToggle,
    VoidCallback? onMarkRead,
    double width = 800,
    TextScaler textScaler = TextScaler.noScaling,
    bool disableAnimations = false,
  }) async {
    tester.view.physicalSize = Size(width, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _buildHeader(
        group: group,
        expanded: expanded,
        onToggle: onToggle ?? () {},
        onMarkRead: onMarkRead ?? () {},
        textScaler: textScaler,
        disableAnimations: disableAnimations,
      ),
    );
  }

  AppLocalizations l10nOf(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(FeedChannelHeader)))!;

  testWidgets('rotates with the quick motion token, not the snackbar dwell', (
    tester,
  ) async {
    // Given a collapsed header.
    await pumpHeader(tester, group: read, expanded: false);

    // Then the chevron uses the motion token and keeps the expand tooltip.
    final rotation = tester.widget<AnimatedRotation>(
      find.byType(AnimatedRotation),
    );
    expect(rotation.duration, $styles.motion.quick);
    expect(rotation.turns, -0.25);
    expect(
      find.byTooltip(l10nOf(tester).feedExpandChannel('Channel One')),
      findsOneWidget,
    );
  });

  testWidgets('honors the reduce-motion preference', (tester) async {
    // Given the system asked for no animations.
    await pumpHeader(
      tester,
      group: read,
      expanded: false,
      disableAnimations: true,
    );

    // Then the rotation collapses to the 1ms floor instead of playing fully.
    expect($styles.motion.quick, const Duration(milliseconds: 1));
    expect(
      tester.widget<AnimatedRotation>(find.byType(AnimatedRotation)).duration,
      const Duration(milliseconds: 1),
    );
  });

  testWidgets('exposes one toggle target instead of InkWell plus IconButton', (
    tester,
  ) async {
    // Given a header whose channel has no unread entries.
    var toggles = 0;
    await pumpHeader(tester, group: read, onToggle: () => toggles++);

    // Then the chevron is decorative and the row itself is the only toggle.
    expect(find.byType(IconButton), findsNothing);
    await tester.tap(find.text('Channel One'));
    expect(toggles, 1);
    expect(
      tester.getSemantics(find.byType(InkWell)),
      matchesSemantics(
        label: 'Channel One',
        tooltip: l10nOf(tester).feedCollapseChannel('Channel One'),
        isButton: true,
        hasTapAction: true,
        isFocusable: true,
        hasFocusAction: true,
      ),
    );
  });

  testWidgets('keeps the mark-all-read label on a wide row', (tester) async {
    // Given a wide row with unread entries.
    await pumpHeader(tester, group: unread, width: 800);

    // Then the action keeps its text label and no icon-only button appears.
    expect(
      find.widgetWithText(TextButton, l10nOf(tester).feedMarkAllRead),
      findsOneWidget,
    );
    expect(find.byIcon(AppIcons.markAllRead), findsNothing);
  });

  testWidgets('collapses mark-all-read to an icon on a narrow row', (
    tester,
  ) async {
    // Given a 320dp row with unread entries.
    var toggles = 0;
    var marks = 0;
    await pumpHeader(
      tester,
      group: unread,
      width: 320,
      onToggle: () => toggles++,
      onMarkRead: () => marks++,
    );

    // Then the action is an icon button with the same tooltip, and tapping it
    // marks the channel read without also toggling the group.
    final l10n = l10nOf(tester);
    expect(find.byType(TextButton), findsNothing);
    expect(
      tester.widget<IconButton>(find.byType(IconButton)).tooltip,
      l10n.feedMarkAllRead,
    );
    expect(find.byIcon(AppIcons.markAllRead), findsOneWidget);
    await tester.tap(find.byIcon(AppIcons.markAllRead));
    expect(marks, 1);
    expect(toggles, 0);
  });

  testWidgets('keeps a narrow row overflow-free at 1.3x text scale', (
    tester,
  ) async {
    // Given a 320dp row with enlarged text.
    await pumpHeader(
      tester,
      group: unread,
      width: 320,
      textScaler: const TextScaler.linear(1.3),
    );

    // Then nothing overflows and the compact action is still reachable.
    expect(tester.takeException(), isNull);
    expect(find.byIcon(AppIcons.markAllRead), findsOneWidget);
    expect(find.text('Channel One'), findsOneWidget);
  });
}
