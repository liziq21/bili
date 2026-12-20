import 'package:app/app_scaffold.dart';
import 'package:app/design/design.dart';
import 'package:app/design/motion.dart';
import 'package:app/feature/feed/feed_state.dart';
import 'package:app/feature/feed/widgets/feed_channel_header.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _channelName = 'Channel One';
const _longChannelName =
    'A very long channel name that must keep readable space on narrow screens';

void main() {
  AppLocalizations l10nOf(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(FeedChannelHeader)))!;

  Widget harness({
    String channelName = _channelName,
    int unreadCount = 0,
    bool expanded = true,
    bool disableAnimations = false,
    double textScale = 1,
    required VoidCallback onToggle,
    required VoidCallback onMarkChannelRead,
  }) => MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        disableAnimations: disableAnimations,
        textScaler: TextScaler.linear(textScale),
      ),
      child: child!,
    ),
    home: AppScaffold(
      child: Scaffold(
        body: Align(
          alignment: Alignment.topCenter,
          child: FeedChannelHeader(
            group: FeedChannelGroup(
              sourceId: 'bilibili',
              channelId: 'c1',
              channelName: channelName,
              unreadCount: unreadCount,
            ),
            expanded: expanded,
            onToggle: onToggle,
            onMarkChannelRead: onMarkChannelRead,
          ),
        ),
      ),
    ),
  );

  Future<void> setViewport(WidgetTester tester, Size size) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('rotates the arrow with the quick motion token', (tester) async {
    await tester.pumpWidget(harness(onToggle: () {}, onMarkChannelRead: () {}));

    final rotation = tester.widget<AnimatedRotation>(
      find.byType(AnimatedRotation),
    );
    // SnackBar 的停留时长固定为 3 秒且不随动效偏好压缩，不能当动画时长用。
    expect(rotation.duration, Motion.quick);
    expect(rotation.curve, Motion.easingStandard);
  });

  testWidgets('exposes the full channel name as a hover tooltip', (
    tester,
  ) async {
    await tester.pumpWidget(
      harness(
        channelName: _longChannelName,
        onToggle: () {},
        onMarkChannelRead: () {},
      ),
    );

    // 名称被省略时，箭头仍保留完整名称的悬停提示。material_ui 的
    // Tooltip 不是 flutter_test 的 byTooltip 所匹配的类型，直接断言消息。
    final expected = l10nOf(tester).feedCollapseChannel(_longChannelName);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is Tooltip && widget.message == expected,
      ),
      findsOneWidget,
    );
  });

  testWidgets('header exposes a single toggle interaction', (tester) async {
    var toggles = 0;
    await tester.pumpWidget(
      harness(onToggle: () => toggles++, onMarkChannelRead: () {}),
    );

    final header = find.byType(FeedChannelHeader);
    expect(
      find.descendant(of: header, matching: find.byType(InkWell)),
      findsOneWidget,
    );
    // 图标只是视觉指示，不再自带一个与整行重复的点击回调。
    expect(
      find.descendant(
        of: header,
        matching: find.widgetWithIcon(IconButton, AppIcons.expandMore),
      ),
      findsNothing,
    );

    await tester.tap(find.text(_channelName));
    await tester.pump();
    await tester.tap(find.byIcon(AppIcons.expandMore));
    await tester.pump();

    expect(toggles, 2);
  });

  testWidgets('toggle semantics carry the expand label and state', (
    tester,
  ) async {
    await tester.pumpWidget(
      harness(expanded: false, onToggle: () {}, onMarkChannelRead: () {}),
    );

    final l10n = l10nOf(tester);
    final toggle = find.byWidgetPredicate(
      (widget) =>
          widget is Semantics &&
          widget.properties.label == l10n.feedExpandChannel(_channelName),
    );

    expect(toggle, findsOneWidget);
    final properties = tester.widget<Semantics>(toggle).properties;
    expect(properties.button, isTrue);
    expect(properties.expanded, isFalse);
    expect(properties.onTap, isNotNull);
  });

  testWidgets('mark-all-read stays reachable without toggling the channel', (
    tester,
  ) async {
    var toggles = 0;
    var marks = 0;
    await tester.pumpWidget(
      harness(
        unreadCount: 5,
        onToggle: () => toggles++,
        onMarkChannelRead: () => marks++,
      ),
    );

    final markAllRead = find.byTooltip(l10nOf(tester).feedMarkAllRead);
    expect(markAllRead, findsOneWidget);

    await tester.tap(markAllRead);
    await tester.pump();

    expect(marks, 1);
    expect(toggles, 0);
  });

  testWidgets('renders the unread count with Badge.count', (tester) async {
    await tester.pumpWidget(
      harness(unreadCount: 12, onToggle: () {}, onMarkChannelRead: () {}),
    );

    expect(find.byType(Badge), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
  });

  testWidgets('collapses counts above 999 into 999+', (tester) async {
    await tester.pumpWidget(
      harness(unreadCount: 1234, onToggle: () {}, onMarkChannelRead: () {}),
    );

    expect(find.text('999+'), findsOneWidget);
    expect(find.text('1234'), findsNothing);
  });

  testWidgets('announces the localized count once, not the raw number', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      harness(unreadCount: 1234, onToggle: () {}, onMarkChannelRead: () {}),
    );

    final label = l10nOf(tester).feedUnreadCount(1234);
    final node = tester.getSemantics(find.byType(UnreadBadge));
    expect(node.label, label);
    // 数字本身不再单独成为一个语义节点（否则读屏会读两遍）。
    expect(find.bySemanticsLabel('999+'), findsNothing);
    expect(find.bySemanticsLabel(label), findsOneWidget);
    semantics.dispose();
  });

  for (final size in const [Size(320, 568), Size(360, 800)]) {
    testWidgets('keeps the channel name readable at ${size.width.toInt()}dp', (
      tester,
    ) async {
      await setViewport(tester, size);
      await tester.pumpWidget(
        harness(
          channelName: _longChannelName,
          unreadCount: 12,
          textScale: 1.3,
          onToggle: () {},
          onMarkChannelRead: () {},
        ),
      );

      expect(tester.takeException(), isNull);
      // 频道名在「箭头 + 角标 + 全部已读」之外仍保留可读宽度，
      // 而不是被操作区压到只剩几个字符。
      expect(
        tester.getSize(find.text(_longChannelName)).width,
        greaterThan(96),
      );
      expect(find.byType(UnreadBadge), findsOneWidget);
      expect(find.byTooltip(l10nOf(tester).feedMarkAllRead), findsOneWidget);
    });
  }

  // 放在最后：AppScaffold 会按当前 MediaQuery 覆盖全局 `$styles`，开启
  // 「移除动画」后没有后续用例再建树恢复，避免影响本文件其他断言。
  testWidgets('collapses the arrow rotation when animations are disabled', (
    tester,
  ) async {
    await tester.pumpWidget(
      harness(
        disableAnimations: true,
        onToggle: () {},
        onMarkChannelRead: () {},
      ),
    );

    expect($styles.disableAnimations, isTrue);
    final rotation = tester.widget<AnimatedRotation>(
      find.byType(AnimatedRotation),
    );
    expect(rotation.duration, const Duration(milliseconds: 1));
  });
}
