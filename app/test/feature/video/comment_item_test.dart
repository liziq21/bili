import 'dart:ui' show SemanticsAction, Tristate;

import 'package:app/data/repository/video_comment_repository.dart';
import 'package:app/design/design.dart';
import 'package:app/feature/video/bloc/video_comment_bloc.dart';
import 'package:app/feature/video/common_widgets/comment_item.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:data/data.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
// data 的分页模型 Page 与 material_ui 的导航 Page 同名。
import 'package:material_ui/material_ui.dart' hide Page;
import 'package:model/model.dart';

final class _FakeCommentRepository() implements VideoCommentRepository {
  @override
  bool get supportsReplies => false;

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoComments(
    String videoId, {
    int page = 1,
    int pageSize = 20,
  }) async => Result.error(Exception('not used'));

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoCommentReplies(
    String videoId,
    String rootCommentId, {
    int page = 1,
    int pageSize = 20,
  }) async => Result.error(Exception('not used'));
}

/// #1146：评论区头像地址为空或加载不到时，必须显示占位图标。
void main() {
  late VideoCommentBloc bloc;

  Widget mount({required String? authorAvatar}) {
    bloc = VideoCommentBloc(repository: _FakeCommentRepository());
    addTearDown(bloc.close);
    return MaterialApp(
      theme: appThemeData(AppColors(BrandPalette.of(Brightness.dark))),
      locale: const Locale('zh'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: BlocProvider<VideoCommentBloc>.value(
        value: bloc
          ..emit(
            VideoCommentState(
              comments: [
                VideoComment(
                  id: 'c1',
                  authorName: 'Someone',
                  authorAvatar: authorAvatar,
                  content: 'a comment',
                ),
              ],
            ),
          ),
        child: const Scaffold(body: CommentItem(index: 0)),
      ),
    );
  }

  Finder fallbackIcon() => find.descendant(
    of: find.byType(CommentItem),
    matching: find.byIcon(AppIcons.avatarFallback),
  );

  testWidgets('shows the fallback icon when the author has no avatar', (
    tester,
  ) async {
    await tester.pumpWidget(mount(authorAvatar: null));

    expect(fallbackIcon(), findsOneWidget);
  });

  testWidgets('shows the fallback icon when the avatar cannot be loaded', (
    tester,
  ) async {
    // 测试环境的 HttpClient 不会返回图片，头像始终停在未加载状态。
    await tester.pumpWidget(
      mount(authorAvatar: 'https://example.com/missing.png'),
    );
    await tester.pump();

    expect(fallbackIcon(), findsOneWidget);
  });

  group('replies entry (#1219)', () {
    const body = 'a comment body';

    Future<void> pumpItem(
      WidgetTester tester, {
      double width = 320,
      double textScale = 1,
    }) async {
      bloc = VideoCommentBloc(repository: _RepliesCommentRepository());
      addTearDown(bloc.close);
      await tester.pumpWidget(
        MaterialApp(
          theme: appThemeData(AppColors(BrandPalette.of(Brightness.dark))),
          locale: const Locale('zh'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: BlocProvider<VideoCommentBloc>.value(
            value: bloc
              ..emit(
                VideoCommentState(
                  comments: [
                    const VideoComment(
                      id: 'c1',
                      authorName: 'Someone',
                      content: body,
                      replyCount: 15,
                    ),
                  ],
                  // 已加载且终止：展开时不再请求回复，测试只看入口本身。
                  replyStates: {
                    'c1': const VideoCommentReplyState(
                      hasLoaded: true,
                      isTerminal: true,
                    ),
                  },
                ),
              ),
            child: Scaffold(
              body: Align(
                alignment: Alignment.topLeft,
                child: SizedBox(
                  width: width,
                  child: MediaQuery(
                    data: MediaQueryData(
                      textScaler: TextScaler.linear(textScale),
                    ),
                    child: const CommentItem(index: 0),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    Finder toggle() => find.byKey(const ValueKey('comment-replies-c1'));

    Finder toggleLabel() =>
        find.descendant(of: toggle(), matching: find.byType(Text));

    testWidgets('the label starts at the comment body left edge', (
      tester,
    ) async {
      await pumpItem(tester);

      final bodyRect = tester.getRect(find.text(body));
      final labelRect = tester.getRect(toggleLabel());

      // 默认 TextButton 的水平内边距会把入口右移，和正文左边缘错开。
      expect(labelRect.left, closeTo(bodyRect.left, 0.5));
    });

    testWidgets('the tap target extends past the glyphs', (tester) async {
      await pumpItem(tester);

      final box = tester.getRect(toggle());
      final glyphs = tester.getRect(toggleLabel());
      expect(box.width, greaterThanOrEqualTo(kMinInteractiveDimension));
      expect(box.height, greaterThanOrEqualTo(kMinInteractiveDimension));
      // 标签比 48dp 宽，横向没有死区；纵向文字居中，上下各留约 14dp。
      expect(glyphs.top, greaterThan(box.top));
      expect(glyphs.bottom, lessThan(box.bottom));

      // 点在字形上方的留白里：仍是按钮命中区，不是只有文字能点。
      await tester.tapAt(Offset(box.center.dx, box.top + 2));
      await tester.pump();

      expect(bloc.state.replyStates['c1']?.isExpanded, isTrue);
      expect(find.text('收起回复'), findsOneWidget);
    });

    testWidgets('exposes button semantics with the expanded state', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpItem(tester);

      final collapsed = tester.getSemantics(toggle()).getSemanticsData();
      expect(collapsed.flagsCollection.isButton, isTrue);
      expect(collapsed.flagsCollection.isEnabled, Tristate.isTrue);
      expect(collapsed.flagsCollection.isExpanded, Tristate.isFalse);
      // 精确匹配：合并语义时若同时声明外层 label，读屏会把同一句话念两遍。
      expect(collapsed.label, '查看 15 条回复');
      // 展开状态与点击动作必须落在同一个节点上，否则读屏能读到的那个节点
      // 点不动、能点的那个节点又没有展开状态。
      expect(collapsed.hasAction(SemanticsAction.tap), isTrue);

      await tester.tap(toggle());
      await tester.pump();

      final expanded = tester.getSemantics(toggle()).getSemanticsData();
      expect(expanded.flagsCollection.isExpanded, Tristate.isTrue);
      expect(expanded.label, '收起回复');

      semantics.dispose();
    });

    testWidgets('fits a narrow sidebar at twice the text scale', (
      tester,
    ) async {
      // 队列侧栏收起前只有 280 宽，2 倍字号下标签最长，最容易挤出横向溢出。
      await pumpItem(tester, width: 280, textScale: 2);

      expect(tester.takeException(), isNull);
      expect(toggle(), findsOneWidget);
      expect(tester.getSize(toggle()).height, greaterThan(0));
    });
  });
}

final class _RepliesCommentRepository() implements VideoCommentRepository {
  @override
  bool get supportsReplies => true;

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoComments(
    String videoId, {
    int page = 1,
    int pageSize = 20,
  }) async => Result.error(Exception('not used'));

  @override
  Future<Result<Page<VideoComment>, Exception>> getVideoCommentReplies(
    String videoId,
    String rootCommentId, {
    int page = 1,
    int pageSize = 20,
  }) async => Result.error(Exception('not used'));
}
