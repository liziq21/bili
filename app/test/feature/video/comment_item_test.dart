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
}
