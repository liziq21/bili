import 'dart:async';

import 'package:app/routing/search_focus_controller.dart';
import 'package:flutter_test/flutter_test.dart';

/// [SearchFocusController] 单元测试：验证聚焦注册、触发与注销语义。
void main() {
  group('SearchFocusController', () {
    test('requestFocus does not throw when no callback registered', () {
      final controller = SearchFocusController();
      addTearDown(controller.dispose);

      expect(controller.requestFocus, returnsNormally);
    });

    test('requestFocus triggers registered callback exactly once', () {
      final controller = SearchFocusController();
      addTearDown(controller.dispose);

      var callCount = 0;
      controller.register(() => callCount++);
      controller.requestFocus();

      expect(callCount, 1);
    });

    test('cancelling the handle unregisters the callback', () {
      final controller = SearchFocusController();
      addTearDown(controller.dispose);

      var callCount = 0;
      final cancel = controller.register(() => callCount++);
      controller.requestFocus();
      expect(callCount, 1);

      cancel();
      controller.requestFocus();

      // 注销后不再触发旧回调。
      expect(callCount, 1);
    });

    test('an older registration cannot unregister a newer one', () {
      final controller = SearchFocusController();
      addTearDown(controller.dispose);

      var oldCalls = 0;
      var newCalls = 0;

      // 源切换重建搜索分支：新输入框先注册，旧输入框随后注销自己的句柄。
      final cancelOld = controller.register(() => oldCalls++);
      controller.register(() => newCalls++);
      cancelOld();

      controller.requestFocus();

      expect(oldCalls, 0);
      expect(newCalls, 1);
    });

    test('multiple registrations deliver to the most recent one', () {
      final controller = SearchFocusController();
      addTearDown(controller.dispose);

      var firstCalls = 0;
      var secondCalls = 0;

      controller.register(() => firstCalls++);
      controller.register(() => secondCalls++);
      controller.requestFocus();

      // 只有最近注册的回调被触发。
      expect(firstCalls, 0);
      expect(secondCalls, 1);
    });

    test('cancelling out of order removes only the matching registration', () {
      final controller = SearchFocusController();
      addTearDown(controller.dispose);

      var aCalls = 0;
      var bCalls = 0;
      var cCalls = 0;

      final cancelA = controller.register(() => aCalls++);
      final cancelB = controller.register(() => bCalls++);
      final cancelC = controller.register(() => cCalls++);

      // 乱序注销中间的注册：前后两个都还在，焦点落在最近注册的 c。
      cancelB();
      controller.requestFocus();
      expect(cCalls, 1);
      expect(bCalls, 0);
      expect(aCalls, 0);

      // 注销最近的 c，焦点回退到仍存活的 a，而不是已注销的 b。
      cancelC();
      controller.requestFocus();
      expect(aCalls, 1);
      expect(bCalls, 0);

      // 注销最后一个后无人可交付，再点不抛。
      cancelA();
      expect(controller.requestFocus, returnsNormally);
    });

    test('cancelling the same handle twice is a no-op', () {
      final controller = SearchFocusController();
      addTearDown(controller.dispose);

      var calls = 0;
      final cancel = controller.register(() => calls++);
      cancel();
      cancel();

      controller.requestFocus();
      expect(calls, 0);
    });

    testWidgets('replays a request made before the search page mounted', (
      tester,
    ) async {
      final controller = SearchFocusController();
      addTearDown(controller.dispose);

      var calls = 0;

      // 从别的页连点两下「搜索」：第二下往往落在搜索分支构建完成之前，
      // 那时还没有回调可注册。旧实现直接丢掉这次点按。
      controller.requestFocus();
      await tester.pump();
      expect(calls, 0);

      controller.register(() => calls++);
      await tester.pump();
      expect(calls, 1);

      // 补发只发生一次：注册后不会因为残留状态再触发。
      await tester.pump();
      expect(calls, 1);

      controller.requestFocus();
      expect(calls, 2);
    });

    testWidgets(
      'drops the pending request when the registration is cancelled',
      (tester) async {
        final controller = SearchFocusController();
        addTearDown(controller.dispose);

        // 请求排期后、帧末之前注册被注销：没有回调可交付，补发不能落地，
        // 也不能留到下次注册再触发。
        controller.requestFocus();
        final cancel = controller.register(() {});
        cancel();
        await tester.pump();

        var calls = 0;
        controller.register(() => calls++);
        await tester.pump();
        expect(calls, 0);
      },
    );

    testWidgets('a sole-registration rebind drops the pending request', (
      tester,
    ) async {
      final controller = SearchFocusController();
      addTearDown(controller.dispose);

      // didUpdateWidget 换绑唯一注册：先注销、同一帧再注册。注销让集合清空，
      // pending 按规则丢弃，换绑后的新注册不会收到这次点按（与改动前一致）。
      var calls = 0;
      controller.requestFocus();
      final cancel = controller.register(() {});
      cancel();
      controller.register(() => calls++);
      await tester.pump();

      expect(calls, 0);
    });

    testWidgets('hands a pending request to the newest registration', (
      tester,
    ) async {
      final controller = SearchFocusController();
      addTearDown(controller.dispose);

      var firstCalls = 0;
      var secondCalls = 0;

      // 请求排期后、帧末之前注册换了人：`didUpdateWidget` 先注销再注册。
      // 补发要跟着最新注册走，不能因为旧注册作废就把这次点按丢掉。
      controller.requestFocus();
      controller.register(() => firstCalls++);
      controller.register(() => secondCalls++);
      await tester.pump();

      expect(firstCalls, 0);
      expect(secondCalls, 1);

      // 交付后不再重复补发。
      await tester.pump();
      expect(secondCalls, 1);
    });

    test('dispose does not throw', () {
      final controller = SearchFocusController();
      expect(controller.dispose, returnsNormally);
    });
  });
  group('requestEntryFocus', () {
    testWidgets('focuses at the end of the frame when the setting is on', (
      tester,
    ) async {
      final controller = SearchFocusController();
      addTearDown(controller.dispose);
      var calls = 0;
      controller.register(() => calls++);

      await controller.requestEntryFocus(
        readAutoExpandKeyboard: () async => true,
        isSearchEntryActive: () => true,
      );
      // 进入事件在分支切换提交之前：聚焦推到帧末，等分支成为当前页再落地。
      expect(calls, 0);
      await tester.pump();
      expect(calls, 1);
    });

    testWidgets('re-checks the entry when the queued focus lands', (
      tester,
    ) async {
      final controller = SearchFocusController();
      addTearDown(controller.dispose);
      var calls = 0;
      controller.register(() => calls++);

      var active = true;
      await controller.requestEntryFocus(
        readAutoExpandKeyboard: () async => true,
        isSearchEntryActive: () => active,
      );
      // 排期后、帧末前用户切走：送达时必须重新确认，而不是只看排期时的结果。
      active = false;
      await tester.pump();

      expect(calls, 0);
    });

    testWidgets('does not focus when the setting is off', (tester) async {
      final controller = SearchFocusController();
      addTearDown(controller.dispose);
      var calls = 0;
      controller.register(() => calls++);

      await controller.requestEntryFocus(
        readAutoExpandKeyboard: () async => false,
        isSearchEntryActive: () => true,
      );
      await tester.pump();

      expect(calls, 0);
    });

    testWidgets('treats a failed read as off', (tester) async {
      final controller = SearchFocusController();
      addTearDown(controller.dispose);
      var calls = 0;
      controller.register(() => calls++);

      await controller.requestEntryFocus(
        readAutoExpandKeyboard: () async => throw Exception('read failed'),
        isSearchEntryActive: () => true,
      );
      await tester.pump();

      expect(calls, 0);
    });

    testWidgets('drops a late result when a newer entry already started', (
      tester,
    ) async {
      final controller = SearchFocusController();
      addTearDown(controller.dispose);
      var calls = 0;
      controller.register(() => calls++);

      final slow = Completer<bool>();
      final first = controller.requestEntryFocus(
        readAutoExpandKeyboard: () => slow.future,
        isSearchEntryActive: () => true,
      );
      // 第二次进入用的是最新设置（关闭）：前一次读取的结果已经过期。
      await controller.requestEntryFocus(
        readAutoExpandKeyboard: () async => false,
        isSearchEntryActive: () => true,
      );
      slow.complete(true);
      await first;
      await tester.pump();

      expect(calls, 0);
    });

    testWidgets('drops the result when the search entry is no longer active', (
      tester,
    ) async {
      final controller = SearchFocusController();
      addTearDown(controller.dispose);
      var calls = 0;
      controller.register(() => calls++);

      final slow = Completer<bool>();
      final pending = controller.requestEntryFocus(
        readAutoExpandKeyboard: () => slow.future,
        // 读取期间用户已经切到别的目的地。
        isSearchEntryActive: () => false,
      );
      slow.complete(true);
      await pending;
      await tester.pump();

      expect(calls, 0);
    });

    testWidgets('replays to a search page that mounts later', (tester) async {
      final controller = SearchFocusController();
      addTearDown(controller.dispose);
      var calls = 0;

      // 读取比搜索分支的构建更快：请求发出时还没有注册。
      await controller.requestEntryFocus(
        readAutoExpandKeyboard: () async => true,
        isSearchEntryActive: () => true,
      );
      controller.register(() => calls++);
      await tester.pump();

      expect(calls, 1);
    });

    testWidgets('a dropped result leaves no pending request', (tester) async {
      final controller = SearchFocusController();
      addTearDown(controller.dispose);

      await controller.requestEntryFocus(
        readAutoExpandKeyboard: () async => true,
        isSearchEntryActive: () => false,
      );

      // 迟到的结果若留下 pending，下一次注册会莫名唤起键盘。
      var calls = 0;
      controller.register(() => calls++);
      await tester.pump();

      expect(calls, 0);
    });
  });
}
