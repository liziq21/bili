import 'package:app/app_scaffold.dart';
import 'package:app/data/repository/video_comment_repository.dart';
import 'package:app/design/design.dart';
import 'package:app/feature/video/bloc/video_bloc.dart';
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

/// 足够多的根评论，让列表在 800dp 宽、600dp 高下真的能滚动。
class _ManyCommentsRepository() implements VideoCommentRepository {
  @override
  bool get supportsReplies => true;

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoComments(
    String videoId, {
    int page = 1,
    int pageSize = 20,
  }) async {
    final start = (page - 1) * pageSize;
    return Result.success(
      Page(
        number: page,
        totalPages: 4,
        data: [
          for (var i = start; i < start + pageSize; i++)
            VideoComment(
              id: 'c$i',
              authorName: 'Author $i',
              content: 'Comment $i',
            ),
        ],
      ),
    );
  }

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoCommentReplies(
    String videoId,
    String rootCommentId, {
    int page = 1,
    int pageSize = 20,
  }) async => Result.success(Page(number: 1, totalPages: 1, data: []));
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

/// 首屏成功、下一页返回分页链断裂，用于验证链断裂后保留已加载评论。
class _ChainBrokenOnNextPageRepository() implements VideoCommentRepository {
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
    return Result.error(
      const PaginationChainBrokenFailure(
        resource: 'youtube.video-comments',
        page: 2,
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

/// 一条超长昵称 + 发布时间的评论，用于窄栏截断验证。
class _LongAuthorVideoCommentRepository({final int daysAgo = 3})
    implements VideoCommentRepository {
  static const authorName =
      'A very long commenter name that cannot fit a narrow column';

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
          id: 'c-long',
          authorName: authorName,
          content: 'Long author',
          createdAt: DateTime.now().subtract(Duration(days: daysAgo)),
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

/// 一条带 40 条回复的评论，用于验证长回复列表的滚动所有权。
class _ManyRepliesVideoCommentRepository() implements VideoCommentRepository {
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
          id: 'c-many',
          authorName: 'Commenter',
          content: 'Root comment',
          replyCount: 40,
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
        for (var i = 0; i < 40; i++)
          VideoComment(
            id: 'r$i',
            authorName: 'Reply author $i',
            content: 'Reply body $i',
          ),
      ],
    ),
  );
}

void main() {
  /// Pumps the comments view at [size] with [textScale]; a null [bloc] renders
  /// the unsupported-source branch.
  Future<void> pumpComments(
    WidgetTester tester, {
    required VideoCommentBloc? bloc,
    Size size = const Size(800, 600),
    double textScale = 1,
    TextScaler? textScaler,
    double devicePixelRatio = 1,
    TextStyle? paragraphStyle,
  }) async {
    tester.view.physicalSize = size * devicePixelRatio;
    tester.view.devicePixelRatio = devicePixelRatio;
    addTearDown(tester.view.reset);
    final view = const VideoCommentsView();
    Widget content = bloc == null
        ? view
        : BlocProvider.value(value: bloc, child: view);
    if (paragraphStyle != null) {
      content = DefaultTextStyle(style: paragraphStyle, child: content);
    }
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
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: textScaler ?? TextScaler.linear(textScale)),
            child: AppScaffold(child: Material(child: content)),
          ),
        ),
      ),
    );
  }

  /// 双栏评论面板：头部从 [VideoBloc] 取评论总数，列表由 [VideoCommentBloc]
  /// 驱动，两者都必须提供。
  Future<void> pumpDualPaneComments(
    WidgetTester tester, {
    required VideoBloc video,
    VideoCommentBloc? comments,
    Size size = const Size(800, 600),
    double textScale = 1,
    Locale locale = const Locale('en'),
    bool showHeader = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: const [
          ...AppLocalizations.localizationsDelegates,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        theme: appThemeData(AppColors(BrandPalette.of(Brightness.light))),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(textScale)),
            child: AppScaffold(
              child: Material(
                child: MultiBlocProvider(
                  providers: [
                    BlocProvider<VideoBloc>.value(value: video),
                    if (comments != null)
                      BlocProvider<VideoCommentBloc>.value(value: comments),
                  ],
                  child: VideoCommentsView(showHeader: showHeader),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Pumps the comments view, loads the first page, then expands [commentId].
  Future<void> openReplies(
    WidgetTester tester, {
    required VideoCommentRepository repository,
    required String commentId,
  }) async {
    final bloc = VideoCommentBloc(repository: repository);
    addTearDown(bloc.close);
    await pumpComments(tester, bloc: bloc);
    bloc.add(const LoadVideoComments('video'));
    await tester.pump();
    await tester.pump();
    await tester.tap(find.byKey(ValueKey('comment-replies-$commentId')));
    await tester.pump();
    await tester.pump();
  }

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

  test(
    'a broken pagination chain keeps loaded comments and stops quietly',
    () async {
      final repository = _ChainBrokenOnNextPageRepository();
      final bloc = VideoCommentBloc(repository: repository);
      addTearDown(bloc.close);

      bloc.add(const LoadVideoComments('video-1'));
      await pumpEventQueue();
      expect(bloc.state.comments, hasLength(1));
      expect(bloc.state.hasMore, isTrue);

      bloc.add(const FetchNextCommentPage());
      await pumpEventQueue();

      // 链不可达：评论保留，分页结束，且不出现可重试的失败态。
      expect(bloc.state.comments, hasLength(1));
      expect(bloc.state.hasMore, isFalse);
      expect(bloc.state.isLoadingMore, isFalse);
      expect(bloc.state.failure, isNull);

      bloc.add(const FetchNextCommentPage());
      await pumpEventQueue();
      expect(repository.calls, 2);

      // 主动刷新重新从第一页建立分页链。
      bloc.add(const LoadVideoComments('video-1'));
      await pumpEventQueue();
      expect(repository.calls, 3);
      expect(bloc.state.comments, hasLength(1));
      expect(bloc.state.hasMore, isTrue);
    },
  );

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
      await pumpComments(tester, bloc: bloc);
      bloc.add(const LoadVideoComments('video'));
      await tester.pump();
      await tester.pump();

      // The token leaves the text flow; only the surrounding words remain.
      expect(find.textContaining('Hello', findRichText: true), findsOneWidget);
      expect(find.textContaining('world', findRichText: true), findsOneWidget);
      expect(find.textContaining('[smile]', findRichText: true), findsNothing);
      // A token the platform did not map is not an emote: keep it as text.
      expect(find.textContaining('[doge]', findRichText: true), findsOneWidget);

      final emoteImage = _emoteImage(tester);
      expect(
        ((emoteImage.image as ResizeImage).imageProvider
                as CachedNetworkImageProvider)
            .url,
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
      await pumpComments(
        tester,
        bloc: bloc,
        textScaler: const TextScaler.linear(2),
        devicePixelRatio: 2,
      );
      bloc.add(const LoadVideoComments('video'));
      await tester.pump();
      await tester.pump();

      final emoteImage = _emoteImage(tester);
      // 13pt body * 1.5 * 2x ambient scale.
      expect(emoteImage.width, 39);
      expect(emoteImage.height, 39);
    });
  });

  testWidgets('caps the decoded emote bitmap at the painted physical size', (
    tester,
  ) async {
    final bloc = VideoCommentBloc(repository: _EmoteVideoCommentRepository());
    addTearDown(bloc.close);

    await mockNetworkImagesFor(() async {
      await pumpComments(
        tester,
        bloc: bloc,
        textScaler: const TextScaler.linear(2),
        devicePixelRatio: 2,
      );
      bloc.add(const LoadVideoComments('video'));
      await tester.pump();
      await tester.pump();

      final emoteImage = _emoteImage(tester);
      final resize = emoteImage.image as ResizeImage;
      // The WidgetSpan wraps the image in a scale transform, so the box that is
      // actually painted is larger than the image's laid-out size.
      final paintedBox =
          tester.renderObject<RenderBox>(find.byType(Image)).parent!
              as RenderBox;
      // 13pt body * 1.5 * 2x ambient scale lays out 39 logical px, and the
      // span's transform paints it at 78.
      expect(paintedBox.size.width, 78);
      // 78 logical px at 2x device pixel ratio is all the bitmap needs.
      expect(resize.width, (paintedBox.size.width * 2).ceil());
      expect(resize.height, resize.width);
      // A square cap with `fit` bounds a non-square emote without distorting it.
      expect(resize.policy, ResizeImagePolicy.fit);
    });
  });

  testWidgets('caps the decode from the paragraph font size under non-linear '
      'text scaling', (tester) async {
    final bloc = VideoCommentBloc(repository: _EmoteVideoCommentRepository());
    addTearDown(bloc.close);

    await mockNetworkImagesFor(() async {
      await pumpComments(
        tester,
        bloc: bloc,
        textScaler: const _SquareTextScaler(),
        devicePixelRatio: 2,
        // The paragraph's font size drives the span's scale factor, and here it
        // differs from the emote's 13pt body size.
        paragraphStyle: const TextStyle(fontSize: 20),
      );
      bloc.add(const LoadVideoComments('video'));
      await tester.pump();
      await tester.pump();

      final emoteImage = _emoteImage(tester);
      final resize = emoteImage.image as ResizeImage;
      final paintedBox =
          tester.renderObject<RenderBox>(find.byType(Image)).parent!
              as RenderBox;
      // The emote lays out at 13 * 1.5 = 19.5 logical px and the span paints it
      // at 20/13 of that, the factor this scaler gives the paragraph's 20pt.
      expect(paintedBox.size.width, 30);
      expect(resize.width, (paintedBox.size.width * 2).ceil());
      expect(resize.height, resize.width);
    });
  });

  testWidgets('a long author name ellipsizes in a 300dp column', (
    tester,
  ) async {
    final bloc = VideoCommentBloc(
      repository: _LongAuthorVideoCommentRepository(),
    );
    addTearDown(bloc.close);
    await pumpComments(
      tester,
      bloc: bloc,
      size: const Size(300, 600),
      textScale: 1.3,
    );
    bloc.add(const LoadVideoComments('video'));
    await tester.pump();
    await tester.pump();

    expect(tester.takeException(), isNull);
    final name = tester.widget<Text>(
      find.text(_LongAuthorVideoCommentRepository.authorName),
    );
    expect(name.maxLines, 1);
    expect(name.overflow, TextOverflow.ellipsis);
    expect(find.text('3 days ago'), findsOneWidget);
  });

  testWidgets('a short reply thread keeps its content height', (tester) async {
    await openReplies(
      tester,
      repository: _FakeVideoCommentRepository(),
      commentId: 'c1',
    );

    final repliesList = find.byType(ListView).last;
    expect(tester.getSize(repliesList).height, lessThan(100));
  });

  testWidgets('a long reply thread scrolls inside its capped height', (
    tester,
  ) async {
    await openReplies(
      tester,
      repository: _ManyRepliesVideoCommentRepository(),
      commentId: 'c-many',
    );

    final repliesList = find.byType(ListView).last;
    expect(tester.getSize(repliesList).height, greaterThan(150));
    final scrollable = tester.state<ScrollableState>(
      find.descendant(of: repliesList, matching: find.byType(Scrollable)),
    );
    expect(scrollable.position.maxScrollExtent, greaterThan(0));

    await tester.drag(repliesList, const Offset(0, -120));
    await tester.pump();
    expect(scrollable.position.pixels, greaterThan(0));
  });

  testWidgets('a long date is capped at half the author row', (tester) async {
    final bloc = VideoCommentBloc(
      repository: _LongAuthorVideoCommentRepository(daysAgo: 340),
    );
    addTearDown(bloc.close);
    await pumpComments(
      tester,
      bloc: bloc,
      size: const Size(300, 600),
      textScale: 3,
    );
    bloc.add(const LoadVideoComments('video'));
    await tester.pump();
    await tester.pump();

    final date = find.text('11 months ago');
    expect(date, findsOneWidget);
    final row = tester.getSize(
      find.ancestor(of: date, matching: find.byType(Row)).first,
    );
    // 日期按固有宽度排版，但被限制在半行内，超长时省略而不是推破整行。
    expect(tester.getSize(date).width, lessThanOrEqualTo(row.width / 2 + 1));
    final dateText = tester.widget<Text>(date);
    expect(dateText.maxLines, 1);
    expect(dateText.overflow, TextOverflow.ellipsis);
  });

  testWidgets('the unsupported source state keeps padding and can scroll', (
    tester,
  ) async {
    await pumpComments(
      tester,
      bloc: null,
      size: const Size(300, 80),
      textScale: 1.3,
    );
    await tester.pump();

    final message = find.text("This source doesn't support comments");
    expect(message, findsOneWidget);
    expect(
      find.ancestor(of: message, matching: find.byType(SingleChildScrollView)),
      findsOneWidget,
    );
    expect(tester.getTopLeft(message).dx, greaterThanOrEqualTo(32));
    final scrollable = tester.state<ScrollableState>(
      find.descendant(
        of: find.byType(SingleChildScrollView),
        matching: find.byType(Scrollable),
      ),
    );
    expect(scrollable.position.maxScrollExtent, greaterThan(0));
  });

  for (final (locale, header) in [
    (const Locale('en'), 'Comments 128'),
    // 计数与标签都由 ARB 消息组装：任一 locale 缺占位符替换都会在这里暴露。
    (const Locale('zh'), '评论区 128'),
  ]) {
    testWidgets(
      'dual-pane header shows the platform comment total (${locale.languageCode})',
      (tester) async {
        final comments = VideoCommentBloc(
          repository: _FakeVideoCommentRepository(),
        );
        addTearDown(comments.close);
        final video = _dualPaneVideoBloc(commentCount: 128);
        addTearDown(video.close);

        await pumpDualPaneComments(
          tester,
          video: video,
          comments: comments,
          locale: locale,
        );
        comments.add(const LoadVideoComments('video'));
        await tester.pump();
        await tester.pump();

        expect(find.byKey(const Key('commentsSectionHeader')), findsOneWidget);
        expect(find.text(header), findsOneWidget);
      },
    );
  }

  testWidgets('header omits the count when the source does not report one', (
    tester,
  ) async {
    final comments = VideoCommentBloc(
      repository: _FakeVideoCommentRepository(),
    );
    addTearDown(comments.close);
    final video = _dualPaneVideoBloc();
    addTearDown(video.close);

    await pumpDualPaneComments(tester, video: video, comments: comments);
    comments.add(const LoadVideoComments('video'));
    await tester.pump();
    await tester.pump();

    expect(find.text('Comments'), findsOneWidget);
  });

  testWidgets('header is opt-in so the narrow tabs do not duplicate it', (
    tester,
  ) async {
    final comments = VideoCommentBloc(
      repository: _FakeVideoCommentRepository(),
    );
    addTearDown(comments.close);
    final video = _dualPaneVideoBloc(commentCount: 128);
    addTearDown(video.close);

    await pumpDualPaneComments(
      tester,
      video: video,
      comments: comments,
      showHeader: false,
    );
    comments.add(const LoadVideoComments('video'));
    await tester.pump();
    await tester.pump();

    expect(find.byKey(const Key('commentsSectionHeader')), findsNothing);
  });

  // 真实文案 + 真实字号：CJK 与拉丁字形的回退字体行高不同，两者都要在边界上
  // 验证一次，否则「按实际文案量高」这件事没有测试锁住。
  for (final (locale, textScale) in [
    (const Locale('en'), 1.0),
    (const Locale('zh'), 2.0),
  ]) {
    testWidgets('drops the header instead of overflowing a shorter pane '
        '(${locale.languageCode}, ${textScale}x)', (tester) async {
      final comments = VideoCommentBloc(
        repository: _FakeVideoCommentRepository(),
      );
      addTearDown(comments.close);
      final video = _dualPaneVideoBloc(commentCount: 128);
      addTearDown(video.close);

      await pumpDualPaneComments(
        tester,
        video: video,
        comments: comments,
        locale: locale,
        textScale: textScale,
      );
      final headerHeight = tester
          .getSize(find.byKey(const Key('commentsSectionHeader')))
          .height;

      // When the pane is shorter than one line of header.
      await pumpDualPaneComments(
        tester,
        video: video,
        comments: comments,
        locale: locale,
        textScale: textScale,
        size: Size(800, headerHeight - 2),
      );
      comments.add(const LoadVideoComments('video'));
      await tester.pump();
      await tester.pump();

      // Then nothing paints outside the pane and the comments keep all of it.
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('commentsSectionHeader')), findsNothing);
      // 头部只是退位，没有从树里移除：列表因此不会在跨阈值时重建。
      expect(
        find.byKey(const Key('commentsSectionHeader'), skipOffstage: false),
        findsOneWidget,
      );
      expect(find.text('Root comment'), findsOneWidget);
    });
  }

  testWidgets('keeps the comment scroll position when the header gives way', (
    tester,
  ) async {
    final comments = VideoCommentBloc(repository: _ManyCommentsRepository());
    addTearDown(comments.close);
    final video = _dualPaneVideoBloc(commentCount: 128);
    addTearDown(video.close);

    await pumpDualPaneComments(tester, video: video, comments: comments);
    comments.add(const LoadVideoComments('video'));
    await tester.pump();
    await tester.pump();
    await tester.drag(find.byType(ListView), const Offset(0, -240));
    await tester.pump();
    final before = tester
        .state<ScrollableState>(find.byType(Scrollable).last)
        .position
        .pixels;
    expect(before, greaterThan(0));

    // When the pane shrinks below one line of header.
    await pumpDualPaneComments(
      tester,
      video: video,
      comments: comments,
      size: const Size(800, 30),
    );
    await tester.pump();

    // Then the list was not rebuilt and the reader keeps their place.
    expect(tester.takeException(), isNull);
    expect(
      tester
          .state<ScrollableState>(find.byType(Scrollable).last)
          .position
          .pixels,
      before,
    );
  });

  testWidgets('restores the header after the pane grows back', (tester) async {
    final comments = VideoCommentBloc(
      repository: _FakeVideoCommentRepository(),
    );
    addTearDown(comments.close);
    final video = _dualPaneVideoBloc(commentCount: 128);
    addTearDown(video.close);

    await pumpDualPaneComments(tester, video: video, comments: comments);
    final headerHeight = tester
        .getSize(find.byKey(const Key('commentsSectionHeader')))
        .height;
    final tall = Size(800, headerHeight + 60);

    // When the pane drops below the header and then grows back.
    await pumpDualPaneComments(
      tester,
      video: video,
      comments: comments,
      size: Size(800, headerHeight - 2),
    );
    await tester.pump();
    expect(find.byKey(const Key('commentsSectionHeader')), findsNothing);

    await pumpDualPaneComments(
      tester,
      video: video,
      comments: comments,
      size: tall,
    );
    await tester.pump();

    // Then the header is visible again at its natural height.
    expect(tester.takeException(), isNull);
    expect(
      tester.getSize(find.byKey(const Key('commentsSectionHeader'))).height,
      headerHeight,
    );
    expect(find.text('Comments 128'), findsOneWidget);
  });
}

/// The inline emote image, whose decode is bounded by a [ResizeImage].
Image _emoteImage(WidgetTester tester) => tester.widget<Image>(
  find.byWidgetPredicate(
    (widget) => switch (widget) {
      Image(image: ResizeImage(imageProvider: CachedNetworkImageProvider())) =>
        true,
      _ => false,
    },
  ),
);

/// A convex scaler: a larger font size scales up more, so the paragraph's font
/// size, not the emote's, decides the span's paint scale.
final class const _SquareTextScaler() extends TextScaler {
  @override
  double scale(double fontSize) => fontSize * fontSize / 13;

  @override
  double get textScaleFactor => 1;
}

/// 只提供 [VideoState]，让评论区头部读取 `commentCount`。
_MockVideoBloc _dualPaneVideoBloc({int? commentCount}) => _MockVideoBloc(
  VideoState(
    videoDetail: VideoDetail(
      video: const VideoModel(
        id: 'video',
        title: 'A video',
        url: 'https://example.com/video',
      ),
      commentCount: commentCount,
    ),
  ),
);

class _MockVideoBloc(super.initialState)
    extends Cubit<VideoState>
    implements VideoBloc {
  @override
  final Duration detailTimeout = const Duration(seconds: 30);

  @override
  void add(VideoEvent event) {}

  @override
  void on<E extends VideoEvent>(
    EventHandler<E, VideoState> handler, {
    EventTransformer<E>? transformer,
  }) {}

  @override
  void onDone(VideoEvent event, [Object? error, StackTrace? stackTrace]) {}

  @override
  void onEvent(VideoEvent event) {}

  @override
  void onTransition(Transition<VideoEvent, VideoState> transition) {}
}
