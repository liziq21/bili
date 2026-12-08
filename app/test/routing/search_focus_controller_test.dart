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
      void callback() => callCount++;

      controller.register(callback);
      controller.requestFocus();

      expect(callCount, 1);
    });

    test('registering null unregisters the callback', () {
      final controller = SearchFocusController();
      addTearDown(controller.dispose);

      var callCount = 0;
      void callback() => callCount++;

      controller.register(callback);
      controller.requestFocus();
      expect(callCount, 1);

      controller.register(null);
      controller.requestFocus();

      // After unregistering, calling requestFocus should not invoke the old callback.
      expect(callCount, 1);
    });

    test('an older registration cannot unregister a newer one', () {
      final controller = SearchFocusController();
      addTearDown(controller.dispose);

      var oldCalls = 0;
      var newCalls = 0;

      // 源切换重建搜索分支：新输入框先注册，旧输入框随后在 dispose 里注销。
      controller.register(() => oldCalls++);
      controller.register(() => newCalls++);
      controller.register(null);

      controller.requestFocus();

      expect(oldCalls, 0);
      expect(newCalls, 1);
    });

    test('multiple register calls replace the callback', () {
      final controller = SearchFocusController();
      addTearDown(controller.dispose);

      var firstCalls = 0;
      var secondCalls = 0;
      void first() => firstCalls++;
      void second() => secondCalls++;

      controller.register(first);
      controller.register(second);
      controller.requestFocus();

      // Only the second callback should be called.
      expect(firstCalls, 0);
      expect(secondCalls, 1);
    });

    testWidgets('replays a request made before the search page mounted', (
      tester,
    ) async {
      final controller = SearchFocusController();
      addTearDown(controller.dispose);

      var calls = 0;
      void callback() => calls++;

      // 从别的页连点两下「搜索」：第二下往往落在搜索分支构建完成之前，
      // 那时还没有回调可注册。旧实现直接丢掉这次点按。
      controller.requestFocus();
      await tester.pump();
      expect(calls, 0);

      controller.register(callback);
      await tester.pump();
      expect(calls, 1);

      // 补发只发生一次：注册后不会因为残留状态再触发。
      await tester.pump();
      expect(calls, 1);

      controller.requestFocus();
      expect(calls, 2);
    });

    testWidgets('drops the pending request when it is unregistered first', (
      tester,
    ) async {
      final controller = SearchFocusController();
      addTearDown(controller.dispose);

      controller.requestFocus();
      controller.register(null);
      await tester.pump();

      // 没有回调可交付：补发既不能抛，也不能留到下次注册再触发。
      var calls = 0;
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
}
