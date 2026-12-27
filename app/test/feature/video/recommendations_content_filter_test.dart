import 'package:app/data/repository/video_detail_repository.dart';
import 'package:app/domain/content_filter_rules.dart';
import 'package:app/domain/content_filter_rules_repository.dart';
import 'package:app/feature/video/bloc/video_bloc.dart';
import 'package:app/feature/video/common_widgets/info/recommendations_section.dart';
import 'package:data/data.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:model/model.dart';

import '../../helpers/localized_app.dart';
import '../../helpers/preferences_fakes.dart';
import '../../helpers/video_bloc_fakes.dart';

void main() {
  VideoModel video(String id, String title) =>
      VideoModel(id: id, title: title, url: 'https://example.com/$id');

  VideoState stateWith({
    required List<VideoModel> relatedVideos,
    ContentFilterRules rules = ContentFilterRules.empty,
  }) => VideoState(
    videoId: 'main',
    videoDetail: VideoDetail(
      video: video('main', 'Main video'),
      relatedVideos: relatedVideos,
    ),
    contentFilterRules: rules,
  );

  Widget app(VideoBloc bloc) => localizedTestApp(
    home: Scaffold(
      body: BlocProvider<VideoBloc>.value(
        value: bloc,
        child: const RecommendationsSection(),
      ),
    ),
  );

  testWidgets('filters related videos by title and keeps raw recommendations', (
    tester,
  ) async {
    final rules = ContentFilterRules.fromKeywords(['spoiler']);
    final bloc = FakeVideoBloc(
      stateWith(
        relatedVideos: [
          video('keep', 'Safe recommendation'),
          video('hidden', 'Spoiler recommendation'),
        ],
        rules: rules,
      ),
    );
    addTearDown(bloc.close);

    await tester.pumpWidget(app(bloc));

    expect(find.text('Safe recommendation'), findsOneWidget);
    expect(find.text('Spoiler recommendation'), findsNothing);
    expect(find.text('相关推荐均已被关键词过滤规则隐藏。'), findsNothing);
  });

  testWidgets(
    'shows a filtered empty state, not the no-recommendations state',
    (tester) async {
      final rules = ContentFilterRules.fromKeywords(['spoiler']);
      final bloc = FakeVideoBloc(
        stateWith(
          relatedVideos: [video('hidden', 'Spoiler recommendation')],
          rules: rules,
        ),
      );
      addTearDown(bloc.close);

      await tester.pumpWidget(app(bloc));

      expect(find.text('相关推荐均已被关键词过滤规则隐藏。'), findsOneWidget);
      expect(find.text('暂无相关推荐'), findsNothing);
      expect(find.text('继续加载'), findsNothing);
    },
  );

  testWidgets('rule removal restores recommendations from the raw detail', (
    tester,
  ) async {
    final rules = ContentFilterRules.fromKeywords(['spoiler']);
    final bloc = FakeVideoBloc(
      stateWith(
        relatedVideos: [
          video('keep', 'Safe recommendation'),
          video('hidden', 'Spoiler recommendation'),
        ],
        rules: rules,
      ),
    );
    addTearDown(bloc.close);

    await tester.pumpWidget(app(bloc));
    expect(find.text('Spoiler recommendation'), findsNothing);

    bloc.publish(
      bloc.state.copyWith(contentFilterRules: ContentFilterRules.empty),
    );
    await tester.pump();

    expect(find.text('Safe recommendation'), findsOneWidget);
    expect(find.text('Spoiler recommendation'), findsOneWidget);
    expect(find.text('相关推荐均已被关键词过滤规则隐藏。'), findsNothing);
  });

  test('real VideoBloc applies rule updates and releases the subscription on close', () async {
    final preferences = useInMemoryPreferences();
    final rulesRepository = ContentFilterRulesRepository(preferences);
    final spoiler = ContentFilterRules.fromKeywords(['spoiler']);
    await rulesRepository.save(spoiler);
    final detailRepository = _DetailRepository(
      VideoDetail(
        video: video('main', 'Main video'),
        relatedVideos: [
          video('keep', 'Safe recommendation'),
          video('hidden', 'Spoiler recommendation'),
        ],
      ),
    );
    final bloc = VideoBloc(
      repository: detailRepository,
      contentFilterRulesRepository: rulesRepository,
    );
    addTearDown(() async {
      if (!bloc.isClosed) await bloc.close();
    });

    bloc.add(const LoadVideoDetail('main'));
    for (var i = 0; i < 100; i++) {
      if (bloc.state.videoDetail != null &&
          bloc.state.contentFilterRules == spoiler) {
        break;
      }
      await Future<void>.delayed(Duration.zero);
    }
    expect(bloc.state.videoDetail, isNotNull);
    expect(bloc.state.contentFilterRules, spoiler);

    await rulesRepository.save(ContentFilterRules.empty);
    for (var i = 0; i < 100; i++) {
      if (bloc.state.contentFilterRules == ContentFilterRules.empty) break;
      await Future<void>.delayed(Duration.zero);
    }
    expect(bloc.state.contentFilterRules, ContentFilterRules.empty);

    await bloc.close();
    await rulesRepository.save(spoiler);
    await Future<void>.delayed(Duration.zero);
    expect(bloc.state.contentFilterRules, ContentFilterRules.empty);
  });
}

class _DetailRepository(final VideoDetail detail)
    implements VideoDetailRepository {
  @override
  Future<Result<VideoDetail, Exception>> getVideoDetail(
    String id, {
    int? pageIndex,
  }) async => Result.success(detail);

  @override
  Future<Result<MediaStream, Exception>> getMediaStream(
    String id, {
    int? preferHeight,
    int? preferStreamId,
    int? pageIndex,
  }) async => Result.error(Exception('unused'));
}
