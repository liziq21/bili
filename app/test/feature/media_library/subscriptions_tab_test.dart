import 'package:app/app_scaffold.dart';
import 'package:app/database/app_database.dart';
import 'package:app/feature/media_library/widgets/subscriptions_tab.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../helpers/localized_app.dart';

LocalSubscriptionEntity _subscription(int index, {required String group}) =>
    LocalSubscriptionEntity(
      internalId: index + 1,
      sourceId: 'bilibili',
      originalId: 'creator-$index',
      name: 'Creator $index',
      groupName: group,
      subscribedAt: DateTime.utc(2026),
    );

/// 与 `docs/performance-baseline.md` 的固定数据集一致：默认组 400 条，
/// 另两组各 50 条。空分组名排序在最后，所以首屏落在 `Group A`。
List<LocalSubscriptionEntity> _fixture() => [
  for (var index = 0; index < 400; index++) _subscription(index, group: ''),
  for (var index = 400; index < 450; index++)
    _subscription(index, group: 'Group A'),
  for (var index = 450; index < 500; index++)
    _subscription(index, group: 'Group B'),
];

void main() {
  Widget harness(List<LocalSubscriptionEntity> subscriptions) =>
      localizedTestApp(
        home: AppScaffold(
          child: Scaffold(
            body: SubscriptionsTab(
              stream: Stream.value(subscriptions),
              sourceId: null,
              sourceName: (_) => 'Bilibili',
              onRetry: () {},
              busy: false,
              onUnsubscribe: (_) async {},
              onSetGroup: (_) async {},
            ),
          ),
        ),
      );

  Future<void> pumpTab(
    WidgetTester tester,
    List<LocalSubscriptionEntity> subscriptions,
  ) async {
    await tester.pumpWidget(harness(subscriptions));
    await tester.pump();
  }

  testWidgets('builds only the rows near the viewport', (tester) async {
    await pumpTab(tester, _fixture());

    expect(find.text('Group A'), findsOneWidget);
    expect(find.text('Creator 400'), findsOneWidget);
    // 整组 Column 展开时这些行都会在同一次布局里 inflate。
    expect(find.text('Creator 449'), findsNothing);
    expect(find.text('Group B'), findsNothing);
    expect(find.text('Creator 499'), findsNothing);
    expect(find.text('Creator 0'), findsNothing);

    final builtRows = tester.widgetList(find.byType(ListTile)).length;
    expect(builtRows, lessThan(40));
  });

  testWidgets('builds the far rows after scrolling to the end', (tester) async {
    await pumpTab(tester, _fixture());
    final scrollable = find.descendant(
      of: find.byType(CustomScrollView),
      matching: find.byType(Scrollable),
    );

    await tester.scrollUntilVisible(
      find.text('Creator 0'),
      800,
      scrollable: scrollable,
      maxScrolls: 200,
    );

    expect(find.text('未分组'), findsOneWidget);
    expect(find.text('Creator 0'), findsOneWidget);

    // 默认组是最后一组，`Creator 399` 才是整张列表的末行。
    await tester.scrollUntilVisible(
      find.text('Creator 399'),
      800,
      scrollable: scrollable,
      maxScrolls: 400,
    );

    expect(find.text('Creator 399'), findsOneWidget);
    // 早先构建过的行滚出视口后被回收，而不是留在树里。
    expect(find.text('Creator 0'), findsNothing);
    expect(find.text('Creator 400'), findsNothing);
    expect(find.text('Group A'), findsNothing);
  });
}
