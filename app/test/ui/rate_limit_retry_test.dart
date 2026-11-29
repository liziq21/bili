import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/l10n/localization_file/app_localizations_zh.dart';
import 'package:app/ui/common/rate_limit_retry.dart';
import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class const _RateLimited() implements RateLimitedFailure;

void main() {
  test('escalates the cooldown for consecutive rejections and caps it', () {
    // Given a scope that keeps getting rejected.
    const scope = 'test.escalation';

    // Then the cooldown doubles from the base value and never exceeds the cap.
    expect(rateLimitCooldownFor(scope), rateLimitRetryBaseCooldown);
    expect(rateLimitCooldownFor(scope), const Duration(seconds: 30));
    expect(rateLimitCooldownFor(scope), const Duration(minutes: 1));
    for (var i = 0; i < 8; i++) {
      rateLimitCooldownFor(scope);
    }
    expect(rateLimitCooldownFor(scope), rateLimitRetryMaxCooldown);

    // When the next attempt succeeds, the streak is forgotten.
    resetRateLimitCooldown(scope);
    expect(rateLimitCooldownFor(scope), rateLimitRetryBaseCooldown);
  });

  test('isRateLimited only accepts the neutral rate-limit failure', () {
    expect(isRateLimited(const _RateLimited()), isTrue);
    expect(isRateLimited(Exception('boom')), isFalse);
    expect(isRateLimited(null), isFalse);
  });

  Future<void> pumpButton(
    WidgetTester tester, {
    required bool rateLimited,
    required VoidCallback onRetry,
    Duration cooldown = const Duration(seconds: 3),
  }) => tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: const [
        ...AppLocalizations.localizationsDelegates,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('zh'),
      home: Scaffold(
        body: RetryCooldownButton(
          rateLimited: rateLimited,
          cooldown: cooldown,
          onRetry: onRetry,
        ),
      ),
    ),
  );

  testWidgets('a plain failure keeps retry usable', (tester) async {
    var retried = 0;
    await pumpButton(tester, rateLimited: false, onRetry: () => retried++);

    expect(find.text(AppLocalizationsZh().retry), findsOneWidget);
    await tester.tap(find.byType(FilledButton));
    await tester.pump();

    expect(retried, 1);
  });

  testWidgets('a rate-limited failure blocks retry until the cooldown ends', (
    tester,
  ) async {
    var retried = 0;
    await pumpButton(tester, rateLimited: true, onRetry: () => retried++);

    final l10n = AppLocalizationsZh();
    expect(find.text(l10n.retryInSeconds(3)), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );

    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    expect(retried, 0);

    await tester.pump(const Duration(seconds: 1));
    expect(find.text(l10n.retryInSeconds(2)), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    expect(find.text(l10n.retry), findsOneWidget);

    await tester.tap(find.byType(FilledButton));
    await tester.pump();
    expect(retried, 1);
    // 重试又失败时按钮重新进入冷静期，而不是让用户连点。
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
  });

  testWidgets('remounting the same rejection does not escalate the cooldown', (
    tester,
  ) async {
    // 切走再回到同一个被限流的列表会重新挂载组件，这不是新的一次拒绝。
    const scope = 'test.remount';
    const cooldown = Duration(seconds: 3);
    final failure = Exception('limited');
    Future<void> pumpOnce() => tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('zh'),
        home: Scaffold(
          body: RetryCooldownButton(
            rateLimited: true,
            cooldown: cooldown,
            scope: scope,
            failure: failure,
            onRetry: () {},
          ),
        ),
      ),
    );

    await pumpOnce();
    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    await tester.pump();
    await pumpOnce();

    expect(
      find.text(AppLocalizationsZh().retryInSeconds(cooldown.inSeconds)),
      findsOneWidget,
    );
  });

  testWidgets('resumes the remaining cooldown when the view remounts', (
    tester,
  ) async {
    // 切到另一个 tab 再切回同一个被限流的列表：上游冷却没有因为切走而重置，
    // 回来时应该只剩原来的剩余秒数。
    const scope = 'test.tabSwitch';
    const cooldown = Duration(seconds: 15);
    final failure = Exception('limited');
    var now = DateTime(2026, 1, 1);
    rateLimitNow = () => now;
    addTearDown(() => rateLimitNow = DateTime.now);

    Future<void> mount() => tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('zh'),
        home: Scaffold(
          body: RetryCooldownButton(
            rateLimited: true,
            cooldown: cooldown,
            scope: scope,
            failure: failure,
            onRetry: () {},
          ),
        ),
      ),
    );
    Future<void> unmount() =>
        tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    final l10n = AppLocalizationsZh();

    await mount();
    expect(find.text(l10n.retryInSeconds(15)), findsOneWidget);

    await unmount();
    now = now.add(const Duration(seconds: 9));
    await mount();
    expect(find.text(l10n.retryInSeconds(6)), findsOneWidget);

    // 冷却在切走期间走完：回来时直接可用，不再拦人。
    await unmount();
    now = now.add(const Duration(seconds: 6));
    await mount();
    expect(find.text(l10n.retry), findsOneWidget);
  });

  testWidgets('a new rejection escalates the cooldown', (tester) async {
    const scope = 'test.newRejection';
    var failure = Exception('limited');
    Future<void> pumpOnce() => tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('zh'),
        home: Scaffold(
          body: RetryCooldownButton(
            rateLimited: true,
            scope: scope,
            failure: failure,
            onRetry: () {},
          ),
        ),
      ),
    );

    await pumpOnce();
    expect(
      find.text(
        AppLocalizationsZh().retryInSeconds(
          rateLimitRetryBaseCooldown.inSeconds,
        ),
      ),
      findsOneWidget,
    );

    // 换了一个失败对象 = 又收到一次拒绝，冷却翻倍。
    failure = Exception('limited again');
    await pumpOnce();
    await tester.pump();

    expect(
      find.text(
        AppLocalizationsZh().retryInSeconds(
          rateLimitRetryBaseCooldown.inSeconds * 2,
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a new rejection after a remount escalates the cooldown', (
    tester,
  ) async {
    // 频道页与创作者档案的错误视图在重试时会被 loading 态替换后重新挂载。
    // 新挂载带着新的拒绝对象 = 重试后又被拒，冷却必须翻倍，否则「重试」每次
    // 都重置成基础时长，永远等不到真正冷却结束。
    const scope = 'test.remountNewRejection';
    var failure = Exception('limited');
    Future<void> pumpOnce() => tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('zh'),
        home: Scaffold(
          body: RetryCooldownButton(
            rateLimited: true,
            scope: scope,
            failure: failure,
            onRetry: () {},
          ),
        ),
      ),
    );

    await pumpOnce();
    expect(
      find.text(
        AppLocalizationsZh().retryInSeconds(
          rateLimitRetryBaseCooldown.inSeconds,
        ),
      ),
      findsOneWidget,
    );

    // 被 loading 态替换 → 带着新的拒绝对象重新挂载。
    await tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));
    await tester.pump();
    failure = Exception('limited again');
    await pumpOnce();
    await tester.pump();

    expect(
      find.text(
        AppLocalizationsZh().retryInSeconds(
          rateLimitRetryBaseCooldown.inSeconds * 2,
        ),
      ),
      findsOneWidget,
    );
  });

  testWidgets('a success reset lets the next rejection start from base', (
    tester,
  ) async {
    // 成功路径（搜索/频道视频监听器）调用 resetRateLimitCooldown。之后的一次
    // 拒绝必须从基础时长起步，而不是沿用上一轮连击——否则成功一次反而让后续
    // 的首次拒绝多等。
    const scope = 'test.successReset';
    var failure = Exception('first');
    Future<void> mount() => tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('zh'),
        home: Scaffold(
          body: RetryCooldownButton(
            rateLimited: true,
            scope: scope,
            failure: failure,
            onRetry: () {},
          ),
        ),
      ),
    );
    Future<void> unmount() =>
        tester.pumpWidget(const MaterialApp(home: SizedBox.shrink()));

    final base = rateLimitRetryBaseCooldown.inSeconds;
    await mount();
    expect(
      find.text(AppLocalizationsZh().retryInSeconds(base)),
      findsOneWidget,
    );

    await unmount();
    failure = Exception('second');
    await mount();
    expect(
      find.text(AppLocalizationsZh().retryInSeconds(base * 2)),
      findsOneWidget,
    );

    // 成功 → 清零连击与记录对象。
    resetRateLimitCooldown(scope);
    await unmount();
    failure = Exception('third');
    await mount();
    expect(
      find.text(AppLocalizationsZh().retryInSeconds(base)),
      findsOneWidget,
    );
  });
}
