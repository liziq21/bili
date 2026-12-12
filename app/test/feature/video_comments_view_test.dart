import 'package:app/app_scaffold.dart';
import 'package:app/data/repository/video_comment_repository.dart';
import 'package:app/design/design.dart';
import 'package:app/feature/video/bloc/video_comment_bloc.dart';
import 'package:app/feature/video/common_widgets/video_comments_view.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/ui/common/rate_limit_retry.dart';
import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:data/data.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' hide Page;
import 'package:model/model.dart';
import 'package:network_image_mock/network_image_mock.dart';

class _FakeVideoCommentRepository() implements VideoCommentRepository {
  @override
  bool get supportsReplies => true;

  final comment = VideoComment(
    id: 'c1',
    authorName: 'Commenter',
    content: 'Root comment',
    replyCount: 2,
    replies: [
      VideoComment(id: 'r1', authorName: 'Reply 1', content: 'Preview reply'),
    ],
  );

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoComments(
    String videoId, {
    int page = 1,
    int pageSize = 20,
  }) async =>
      Result.success(Page(number: page, totalPages: 1, data: [comment]));

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoCommentReplies(
    String videoId,
    String rootCommentId, {
    int page = 1,
    int pageSize = 20,
  }) async => Result.success(
    Page(
      number: page,
      totalPages: 1,
      data: [
        comment.replies.first,
        VideoComment(id: 'r2', authorName: 'Reply 2', content: 'Loaded reply'),
      ],
    ),
  );
}

/// Records every requested video id and always fails, so the error state and
/// its retry path can be exercised through the real bloc.
class _FailingVideoCommentRepository() implements VideoCommentRepository {
  final List<String> requestedVideoIds = [];

  @override
  bool get supportsReplies => true;

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoComments(
    String videoId, {
    int page = 1,
    int pageSize = 20,
  }) async {
    requestedVideoIds.add(videoId);
    return Result.error(Exception('offline'));
  }

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoCommentReplies(
    String videoId,
    String rootCommentId, {
    int page = 1,
    int pageSize = 20,
  }) async => Result.error(Exception('offline'));
}

/// 没有二级回复能力、但评论本身带了预览回复的来源。
class _InlineRepliesOnlyRepository() implements VideoCommentRepository {
  @override
  bool get supportsReplies => false;

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoComments(
    String videoId, {
    int page = 1,
    int pageSize = 20,
  }) async => Result.success(
    Page(
      number: page,
      totalPages: 1,
      data: [
        VideoComment(
          id: 'c1',
          authorName: 'Commenter',
          content: 'Root comment',
          replyCount: 2,
          replies: [
            VideoComment(
              id: 'r1',
              authorName: 'Reply 1',
              content: 'Preview reply',
            ),
          ],
        ),
      ],
    ),
  );

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoCommentReplies(
    String videoId,
    String rootCommentId, {
    int page = 1,
    int pageSize = 20,
  }) async => Result.error(Exception('source does not support replies'));
}

/// 声明了评论能力、但没有二级回复能力的来源（YouTube 就是这样）。
class _NoReplyCapabilityRepository() implements VideoCommentRepository {
  @override
  bool get supportsReplies => false;

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoComments(
    String videoId, {
    int page = 1,
    int pageSize = 20,
  }) async => Result.success(
    Page(
      number: page,
      totalPages: 1,
      data: [
        VideoComment(
          id: 'c985',
          authorName: 'Commenter',
          content: 'Root comment',
          replyCount: 985,
        ),
      ],
    ),
  );

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoCommentReplies(
    String videoId,
    String rootCommentId, {
    int page = 1,
    int pageSize = 20,
  }) async => Result.error(Exception('source does not support replies'));
}

/// 中立的限流拒绝，模拟源侧风控把评论请求拒掉。
class _TestRateLimitedFailure() implements RateLimitedFailure;

/// 中立的「评论区已关闭」永久状态，模拟平台返回 12061。
class _TestCommentsClosedFailure() implements CommentsClosedFailure;

/// 首屏评论总是返回「评论区已关闭」，用于验证空态且不给重试。
class _CommentsClosedVideoCommentRepository()
    implements VideoCommentRepository {
  @override
  bool get supportsReplies => true;

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoComments(
    String videoId, {
    int page = 1,
    int pageSize = 20,
  }) async => Result.error(_TestCommentsClosedFailure());

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoCommentReplies(
    String videoId,
    String rootCommentId, {
    int page = 1,
    int pageSize = 20,
  }) async => Result.error(Exception('offline'));
}

/// 首屏成功、下一页返回「评论区已关闭」，用于验证分页中途关闭。
class _ClosedOnNextPageRepository() implements VideoCommentRepository {
  int calls = 0;

  @override
  bool get supportsReplies => true;

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoComments(
    String videoId, {
    int page = 1,
    int pageSize = 20,
  }) async {
    calls++;
    if (page == 1) {
      return Result.success(
        Page(
          number: 1,
          totalPages: 2,
          data: [VideoComment(id: 'c1', authorName: 'A', content: 'hi')],
        ),
      );
    }
    return Result.error(_TestCommentsClosedFailure());
  }

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoCommentReplies(
    String videoId,
    String rootCommentId, {
    int page = 1,
    int pageSize = 20,
  }) async => Result.error(Exception('n/a'));
}

/// 顶层评论成功、二级回复返回「评论区已关闭」。
class _ClosedRepliesRepository() implements VideoCommentRepository {
  int calls = 0;

  @override
  bool get supportsReplies => true;

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoComments(
    String videoId, {
    int page = 1,
    int pageSize = 20,
  }) async => Result.success(
    Page(
      number: page,
      totalPages: 1,
      data: [
        VideoComment(
          id: 'c1',
          authorName: 'Commenter',
          content: 'Root comment',
          replyCount: 2,
        ),
      ],
    ),
  );

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoCommentReplies(
    String videoId,
    String rootCommentId, {
    int page = 1,
    int pageSize = 20,
  }) async {
    calls++;
    return Result.error(_TestCommentsClosedFailure());
  }
}

/// 首屏评论总是返回一次风控/限流拒绝，用来覆盖冷却态。
class _RateLimitedVideoCommentRepository() implements VideoCommentRepository {
  @override
  bool get supportsReplies => true;

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoComments(
    String videoId, {
    int page = 1,
    int pageSize = 20,
  }) async => Result.error(_TestRateLimitedFailure());

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoCommentReplies(
    String videoId,
    String rootCommentId, {
    int page = 1,
    int pageSize = 20,
  }) async => Result.error(Exception('offline'));
}

/// 可在「限流失败」与「成功」之间切换，用于验证成功会清零冷却连击。
class _SwitchableVideoCommentRepository() implements VideoCommentRepository {
  bool failWithRateLimit = true;

  @override
  bool get supportsReplies => true;

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoComments(
    String videoId, {
    int page = 1,
    int pageSize = 20,
  }) async {
    if (failWithRateLimit) {
      // 每次拒绝都给一个新对象，模拟平台适配层每次构造新异常。
      return Result.error(_TestRateLimitedFailure());
    }
    return Result.success(
      Page(
        number: page,
        totalPages: 1,
        data: [VideoComment(id: 'c1', authorName: 'A', content: 'hi')],
      ),
    );
  }

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoCommentReplies(
    String videoId,
    String rootCommentId, {
    int page = 1,
    int pageSize = 20,
  }) async => Result.error(Exception('n/a'));
}

/// 返回一条固定「3 天前」发布的评论，用于验证时间显示不再是裸 HH:mm。
class _DatedVideoCommentRepository() implements VideoCommentRepository {
  @override
  bool get supportsReplies => true;

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoComments(
    String videoId, {
    int page = 1,
    int pageSize = 20,
  }) async => Result.success(
    Page(
      number: page,
      totalPages: 1,
      data: [
        VideoComment(
          id: 'c-dated',
          authorName: 'Commenter',
          content: 'Dated comment',
          createdAt: DateTime.now().subtract(const Duration(days: 3)),
        ),
      ],
    ),
  );

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoCommentReplies(
    String videoId,
    String rootCommentId, {
    int page = 1,
    int pageSize = 20,
  }) async => Result.success(Page(number: page, totalPages: 1, data: const []));
}

/// 返回一条带表情 token 与 emote 映射的评论。
class _EmoteVideoCommentRepository() implements VideoCommentRepository {
  @override
  bool get supportsReplies => true;

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoComments(
    String videoId, {
    int page = 1,
    int pageSize = 20,
  }) async => Result.success(
    Page(
      number: page,
      totalPages: 1,
      data: [
        VideoComment(
          id: 'c-emote',
          authorName: 'Commenter',
          content: 'Hello [smile] world [doge]',
          emotes: const [
            VideoCommentEmote(
              token: '[smile]',
              url: 'https://example.com/emote.png',
            ),
          ],
        ),
      ],
    ),
  );

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoCommentReplies(
    String videoId,
    String rootCommentId, {
    int page = 1,
    int pageSize = 20,
  }) async => Result.success(Page(number: page, totalPages: 1, data: const []));
}

/// 一条作者名很长、带发布时间的评论，用于验证窄栏下作者行不会溢出。
class _LongAuthorCommentRepository() implements VideoCommentRepository {
  static const longName =
      'A_very_long_commenter_name_that_should_never_overflow_the_row';

  @override
  bool get supportsReplies => false;

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoComments(
    String videoId, {
    int page = 1,
    int pageSize = 20,
  }) async => Result.success(
    Page(
      number: page,
      totalPages: 1,
      data: [
        VideoComment(
          id: 'c-long',
          authorName: longName,
          content: 'Short comment body',
          createdAt: DateTime(2024, 1, 2),
        ),
      ],
    ),
  );

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoCommentReplies(
    String videoId,
    String rootCommentId, {
    int page = 1,
    int pageSize = 20,
  }) async => Result.error(Exception('n/a'));
}

/// 展开后返回一页足够长的回复，用于验证嵌套列表在高度上限内滚动。
class _ManyRepliesRepository() implements VideoCommentRepository {
  @override
  bool get supportsReplies => true;

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoComments(
    String videoId, {
    int page = 1,
    int pageSize = 20,
  }) async => Result.success(
    Page(
      number: page,
      totalPages: 1,
      data: [
        VideoComment(
          id: 'c1',
          authorName: 'Commenter',
          content: 'Root comment',
          replyCount: 20,
          replies: [
            VideoComment(
              id: 'r0',
              authorName: 'Reply 0',
              content: 'Preview reply',
            ),
          ],
        ),
      ],
    ),
  );

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoCommentReplies(
    String videoId,
    String rootCommentId, {
    int page = 1,
    int pageSize = 20,
  }) async => Result.success(
    Page(
      number: page,
      totalPages: 1,
      data: [
        for (var i = 0; i < 20; i++)
          VideoComment(
            id: 'r$i',
            authorName: 'Reply $i',
            content: 'Reply body $i',
          ),
      ],
    ),
  );
}

void main() {
  testWidgets('expands replies through an explicit control and keeps preview', (
    tester,
  ) async {
    final bloc = VideoCommentBloc(repository: _FakeVideoCommentRepository());
    addTearDown(bloc.close);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        theme: appThemeData(AppColors(BrandPalette.of(Brightness.light))),
        home: AppScaffold(
          child: Material(
            child: SizedBox(
              height: 600,
              child: BlocProvider.value(
                value: bloc,
                child: const VideoCommentsView(),
              ),
            ),
          ),
        ),
      ),
    );
    bloc.add(const LoadVideoComments('video'));
    await tester.pump();
    await tester.pump();

    final expandButton = find.byKey(const ValueKey('comment-replies-c1'));
    expect(find.text('View 2 replies'), findsOneWidget);

    // Initial state: not expanded, has tooltip and expanded: false semantics
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            w.properties.expanded == false &&
            w.properties.button == true,
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is Tooltip && w.message == 'View 2 replies',
      ),
      findsOneWidget,
    );

    await tester.tap(expandButton);
    await tester.pump();
    await tester.pump();

    expect(find.text('Collapse replies'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            w.properties.expanded == true &&
            w.properties.button == true,
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (w) => w is Tooltip && w.message == 'Collapse replies',
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining('Preview reply', findRichText: true),
      findsOneWidget,
    );
    expect(
      find.textContaining('Loaded reply', findRichText: true),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('comment-replies-c1')));
    await tester.pump();

    expect(find.text('View 2 replies'), findsOneWidget);
    expect(find.text('Collapse replies'), findsNothing);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            w.properties.expanded == false &&
            w.properties.button == true,
      ),
      findsOneWidget,
    );
  });

  testWidgets('load error shows a retry that refetches the same video', (
    tester,
  ) async {
    final repository = _FailingVideoCommentRepository();
    final bloc = VideoCommentBloc(repository: repository);
    addTearDown(bloc.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: appThemeData(AppColors(BrandPalette.of(Brightness.light))),
        locale: const Locale('en'),
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: AppScaffold(
          child: Material(
            child: SizedBox(
              height: 600,
              child: BlocProvider.value(
                value: bloc,
                child: const VideoCommentsView(),
              ),
            ),
          ),
        ),
      ),
    );

    bloc.add(const LoadVideoComments('video-1'));
    await tester.pump();
    await tester.pump();

    // The copy tells the user to retry, so the control must exist.
    expect(
      find.text('Failed to load comments. Try again later'),
      findsOneWidget,
    );
    final retry = find.widgetWithText(OutlinedButton, 'Retry');
    expect(retry, findsOneWidget);

    await tester.tap(retry);
    await tester.pump();
    await tester.pump();

    expect(repository.requestedVideoIds, ['video-1', 'video-1']);
  });

  testWidgets(
    'a rate-limited load shows the cooldown message and disables retry',
    (tester) async {
      resetAllRateLimitCooldowns();
      addTearDown(resetAllRateLimitCooldowns);

      final bloc = VideoCommentBloc(
        repository: _RateLimitedVideoCommentRepository(),
      );
      addTearDown(bloc.close);

      await tester.pumpWidget(
        MaterialApp(
          theme: appThemeData(AppColors(BrandPalette.of(Brightness.light))),
          locale: const Locale('en'),
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: AppScaffold(
            child: Material(
              child: SizedBox(
                height: 600,
                child: BlocProvider.value(
                  value: bloc,
                  child: const VideoCommentsView(),
                ),
              ),
            ),
          ),
        ),
      );

      bloc.add(const LoadVideoComments('video-1'));
      await tester.pump();
      await tester.pump();

      // 风控文案，而不是普通失败文案。
      expect(
        find.text('Too many requests. Please wait a moment and try again'),
        findsOneWidget,
      );
      expect(
        find.text('Failed to load comments. Try again later'),
        findsNothing,
      );

      // 冷却期内重试入口存在但不可点，显示倒计时。
      final retry = find.byType(OutlinedButton);
      expect(retry, findsOneWidget);
      expect(tester.widget<OutlinedButton>(retry).onPressed, isNull);
      expect(find.text('Retry in 15s'), findsOneWidget);

      // 卸载整棵树，让冷却计时器被 dispose 取消，避免遗留 Timer。
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('a closed comment section shows an empty state without retry', (
    tester,
  ) async {
    final bloc = VideoCommentBloc(
      repository: _CommentsClosedVideoCommentRepository(),
    );
    addTearDown(bloc.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: appThemeData(AppColors(BrandPalette.of(Brightness.light))),
        locale: const Locale('en'),
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: AppScaffold(
          child: Material(
            child: SizedBox(
              height: 600,
              child: BlocProvider.value(
                value: bloc,
                child: const VideoCommentsView(),
              ),
            ),
          ),
        ),
      ),
    );

    bloc.add(const LoadVideoComments('video-1'));
    await tester.pump();
    await tester.pump();

    // 关闭是永久状态：显示专门空态，绝不显示「加载失败」或重试入口。
    expect(find.text('Comments are turned off for this video'), findsOneWidget);
    expect(find.text('Failed to load comments. Try again later'), findsNothing);
    expect(find.widgetWithText(OutlinedButton, 'Retry'), findsNothing);
    expect(find.widgetWithText(TextButton, 'Retry'), findsNothing);
  });

  test('a closed comment section during pagination stops requests and surfaces the closed state', () async {
    final repository = _ClosedOnNextPageRepository();
    final bloc = VideoCommentBloc(repository: repository);
    addTearDown(bloc.close);

    bloc.add(const LoadVideoComments('video-1'));
    await pumpEventQueue();
    expect(bloc.state.comments, hasLength(1));

    bloc.add(const FetchNextCommentPage());
    await pumpEventQueue();

    expect(bloc.state.failure, isA<CommentsClosedFailure>());
    expect(bloc.state.hasMore, isFalse);
    expect(bloc.state.isLoadingMore, isFalse);
    expect(repository.calls, 2);

    // 关闭后再次滚动不会发出新的分页请求。
    bloc.add(const FetchNextCommentPage());
    await pumpEventQueue();
    expect(repository.calls, 2);
  });

  testWidgets('a closed reply thread shows the closed state without retry', (
    tester,
  ) async {
    final repository = _ClosedRepliesRepository();
    final bloc = VideoCommentBloc(repository: repository);
    addTearDown(bloc.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: appThemeData(AppColors(BrandPalette.of(Brightness.light))),
        locale: const Locale('en'),
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: AppScaffold(
          child: Material(
            child: SizedBox(
              height: 600,
              child: BlocProvider.value(
                value: bloc,
                child: const VideoCommentsView(),
              ),
            ),
          ),
        ),
      ),
    );

    bloc.add(const LoadVideoComments('video-1'));
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('comment-replies-c1')));
    await tester.pump();
    await tester.pump();

    expect(find.text('Comments are turned off for this video'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Retry'), findsNothing);
    expect(repository.calls, 1);
    expect(bloc.state.replyStates['c1']!.hasMore, isFalse);

    // 关闭后再次滚动或重新展开不会再发出无效请求。
    bloc.add(const FetchNextCommentRepliesPage('c1'));
    await tester.pump();
    await tester.pump();
    expect(repository.calls, 1);
  });

  testWidgets('the closed empty state fits a short panel without overflowing', (
    tester,
  ) async {
    final bloc = VideoCommentBloc(
      repository: _CommentsClosedVideoCommentRepository(),
    );
    addTearDown(bloc.close);

    await tester.pumpWidget(
      MaterialApp(
        theme: appThemeData(AppColors(BrandPalette.of(Brightness.light))),
        locale: const Locale('en'),
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: AppScaffold(
          child: Material(
            child: SizedBox(
              height: 115,
              child: BlocProvider.value(
                value: bloc,
                child: const VideoCommentsView(),
              ),
            ),
          ),
        ),
      ),
    );

    bloc.add(const LoadVideoComments('video-1'));
    await tester.pump();
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text('Comments are turned off for this video'), findsOneWidget);
  });

  testWidgets(
    'a successful load resets the cooldown streak for the next rejection',
    (tester) async {
      resetAllRateLimitCooldowns();
      addTearDown(resetAllRateLimitCooldowns);

      final repository = _SwitchableVideoCommentRepository();
      final bloc = VideoCommentBloc(repository: repository);
      addTearDown(bloc.close);

      await tester.pumpWidget(
        MaterialApp(
          theme: appThemeData(AppColors(BrandPalette.of(Brightness.light))),
          locale: const Locale('en'),
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: AppScaffold(
            child: Material(
              child: SizedBox(
                height: 600,
                child: BlocProvider.value(
                  value: bloc,
                  child: const VideoCommentsView(),
                ),
              ),
            ),
          ),
        ),
      );

      // 首次限流失败：基础冷却 15 秒。
      bloc.add(const LoadVideoComments('video-1'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Retry in 15s'), findsOneWidget);

      // 成功加载：应清零该 scope 的连击。
      repository.failWithRateLimit = false;
      bloc.add(const LoadVideoComments('video-1'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Retry in 15s'), findsNothing);

      // 再次限流：连击已清零，回到 15 秒，而不是升级到 30 秒。
      repository.failWithRateLimit = true;
      bloc.add(const LoadVideoComments('video-1'));
      await tester.pump();
      await tester.pump();
      expect(find.text('Retry in 15s'), findsOneWidget);
      expect(find.text('Retry in 30s'), findsNothing);

      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('hides the replies entry when the source cannot load replies', (
    tester,
  ) async {
    final bloc = VideoCommentBloc(repository: _NoReplyCapabilityRepository());
    addTearDown(bloc.close);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        theme: appThemeData(AppColors(BrandPalette.of(Brightness.light))),
        home: AppScaffold(
          child: Material(
            child: SizedBox(
              height: 600,
              child: BlocProvider.value(
                value: bloc,
                child: const VideoCommentsView(),
              ),
            ),
          ),
        ),
      ),
    );
    bloc.add(const LoadVideoComments('video'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Root comment'), findsOneWidget);
    // 入口点了只会命中「不支持」分支：不给按钮，也就不会出现注定失败的
    // 「暂时失败 + Retry」。
    expect(find.text('View 985 replies'), findsNothing);
    expect(find.byKey(const ValueKey('comment-replies-c985')), findsNothing);
    expect(find.widgetWithText(OutlinedButton, 'Retry'), findsNothing);
    expect(find.widgetWithText(TextButton, 'Retry'), findsNothing);
  });

  testWidgets('keeps inline replies expandable without reply capability', (
    tester,
  ) async {
    final bloc = VideoCommentBloc(repository: _InlineRepliesOnlyRepository());
    addTearDown(bloc.close);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        theme: appThemeData(AppColors(BrandPalette.of(Brightness.light))),
        home: AppScaffold(
          child: Material(
            child: SizedBox(
              height: 600,
              child: BlocProvider.value(
                value: bloc,
                child: const VideoCommentsView(),
              ),
            ),
          ),
        ),
      ),
    );
    bloc.add(const LoadVideoComments('video'));
    await tester.pump();
    await tester.pump();

    // 评论自带回复时展开不需要再请求远端，入口保留。
    final expandButton = find.byKey(const ValueKey('comment-replies-c1'));
    expect(expandButton, findsOneWidget);

    await tester.tap(expandButton);
    await tester.pump();

    expect(
      find.textContaining('Preview reply', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('renders a relative publish time instead of a bare HH:mm', (
    tester,
  ) async {
    final bloc = VideoCommentBloc(repository: _DatedVideoCommentRepository());
    addTearDown(bloc.close);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        theme: appThemeData(AppColors(BrandPalette.of(Brightness.light))),
        home: AppScaffold(
          child: Material(
            child: SizedBox(
              height: 600,
              child: BlocProvider.value(
                value: bloc,
                child: const VideoCommentsView(),
              ),
            ),
          ),
        ),
      ),
    );
    bloc.add(const LoadVideoComments('video'));
    await tester.pump();
    await tester.pump();

    expect(find.text('3 days ago'), findsOneWidget);
  });

  testWidgets('renders a mapped emote token as an inline image', (
    tester,
  ) async {
    final bloc = VideoCommentBloc(repository: _EmoteVideoCommentRepository());
    addTearDown(bloc.close);

    await mockNetworkImagesFor(() async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          theme: appThemeData(AppColors(BrandPalette.of(Brightness.light))),
          home: AppScaffold(
            child: Material(
              child: SizedBox(
                height: 600,
                child: BlocProvider.value(
                  value: bloc,
                  child: const VideoCommentsView(),
                ),
              ),
            ),
          ),
        ),
      );
      bloc.add(const LoadVideoComments('video'));
      await tester.pump();
      await tester.pump();

      // The token leaves the text flow; only the surrounding words remain.
      expect(find.textContaining('Hello', findRichText: true), findsOneWidget);
      expect(find.textContaining('world', findRichText: true), findsOneWidget);
      expect(find.textContaining('[smile]', findRichText: true), findsNothing);
      // A token the platform did not map is not an emote: keep it as text.
      expect(find.textContaining('[doge]', findRichText: true), findsOneWidget);

      final emoteImage = tester.widget<Image>(
        find.byWidgetPredicate(
          (widget) =>
              widget is Image && widget.image is CachedNetworkImageProvider,
        ),
      );
      expect(
        (emoteImage.image as CachedNetworkImageProvider).url,
        'https://example.com/emote.png',
      );
    });
  });

  testWidgets('scales an inline emote with the ambient text scaler', (
    tester,
  ) async {
    final bloc = VideoCommentBloc(repository: _EmoteVideoCommentRepository());
    addTearDown(bloc.close);

    await mockNetworkImagesFor(() async {
      await tester.pumpWidget(
        MaterialApp(
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
          theme: appThemeData(AppColors(BrandPalette.of(Brightness.light))),
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: const TextScaler.linear(2)),
              child: AppScaffold(
                child: Material(
                  child: SizedBox(
                    height: 600,
                    child: BlocProvider.value(
                      value: bloc,
                      child: const VideoCommentsView(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      bloc.add(const LoadVideoComments('video'));
      await tester.pump();
      await tester.pump();

      final emoteImage = tester.widget<Image>(
        find.byWidgetPredicate(
          (widget) =>
              widget is Image && widget.image is CachedNetworkImageProvider,
        ),
      );
      // 13pt body * 1.5 * 2x ambient scale.
      expect(emoteImage.width, 39);
      expect(emoteImage.height, 39);
    });
  });

  testWidgets('a long author name truncates instead of overflowing', (
    tester,
  ) async {
    final bloc = VideoCommentBloc(repository: _LongAuthorCommentRepository());
    addTearDown(bloc.close);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        theme: appThemeData(AppColors(BrandPalette.of(Brightness.light))),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(1.3)),
            child: AppScaffold(
              child: Material(
                child: Center(
                  child: SizedBox(
                    width: 260,
                    height: 600,
                    child: BlocProvider.value(
                      value: bloc,
                      child: const VideoCommentsView(),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    bloc.add(const LoadVideoComments('video'));
    await tester.pump();
    await tester.pump();

    expect(tester.takeException(), isNull);

    final author = tester.widget<Text>(
      find.text(_LongAuthorCommentRepository.longName),
    );
    expect(author.maxLines, 1);
    expect(author.overflow, TextOverflow.ellipsis);
  });

  testWidgets('an unsupported source uses the scrollable empty state', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        theme: appThemeData(AppColors(BrandPalette.of(Brightness.light))),
        home: const AppScaffold(
          child: Material(
            child: Center(
              child: SizedBox(
                width: 260,
                height: 120,
                child: VideoCommentsView(),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(find.text("This source doesn't support comments"), findsOneWidget);
    expect(find.byType(SingleChildScrollView), findsOneWidget);
  });

  testWidgets('a short reply thread stays compact', (tester) async {
    final bloc = VideoCommentBloc(repository: _FakeVideoCommentRepository());
    addTearDown(bloc.close);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        theme: appThemeData(AppColors(BrandPalette.of(Brightness.light))),
        home: AppScaffold(
          child: Material(
            child: SizedBox(
              height: 600,
              child: BlocProvider.value(
                value: bloc,
                child: const VideoCommentsView(),
              ),
            ),
          ),
        ),
      ),
    );
    bloc.add(const LoadVideoComments('video'));
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('comment-replies-c1')));
    await tester.pump();
    await tester.pump();

    expect(tester.takeException(), isNull);
    // 外层评论列表 + 展开后的二级回复列表；后者是嵌套 viewport。
    final replies = find.byType(ListView).last;
    expect(tester.getSize(replies).height, lessThan(200));
  });

  testWidgets('a long reply thread is capped and scrolls', (tester) async {
    final bloc = VideoCommentBloc(repository: _ManyRepliesRepository());
    addTearDown(bloc.close);

    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        theme: appThemeData(AppColors(BrandPalette.of(Brightness.light))),
        home: AppScaffold(
          child: Material(
            child: SizedBox(
              height: 600,
              child: BlocProvider.value(
                value: bloc,
                child: const VideoCommentsView(),
              ),
            ),
          ),
        ),
      ),
    );
    bloc.add(const LoadVideoComments('video'));
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey('comment-replies-c1')));
    await tester.pump();
    await tester.pump();

    expect(tester.takeException(), isNull);
    final replies = find.byType(ListView).last;
    final height = tester.getSize(replies).height;
    expect(height, greaterThan(200));
    expect(height, lessThanOrEqualTo(240));

    await tester.drag(replies, const Offset(0, -120));
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
