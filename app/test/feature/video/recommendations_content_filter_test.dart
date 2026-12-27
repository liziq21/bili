import 'package:app/domain/content_filter_rules.dart';
import 'package:app/feature/video/bloc/video_bloc.dart';
import 'package:app/feature/video/common_widgets/info/recommendations_section.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:data/data.dart';

import '../../helpers/content_filter_test_support.dart';
import '../../helpers/localized_app.dart';
import '../../helpers/video_bloc_fakes.dart';

void main() {
  VideoState stateWith({
    required List<VideoModel> relatedVideos,
    ContentFilterRules rules = ContentFilterRules.empty,
  }) => VideoState(
    videoId: 'main',
    videoDetail: VideoDetail(
      video: filterTestVideo('main', 'Main video'),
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

  Future<FakeVideoBloc> pumpRecommendations(
    WidgetTester tester, {
    required List<VideoModel> relatedVideos,
    ContentFilterRules rules = ContentFilterRules.empty,
  }) async {
    final bloc = FakeVideoBloc(
      stateWith(relatedVideos: relatedVideos, rules: rules),
    );
    addTearDown(bloc.close);
    await tester.pumpWidget(app(bloc));
    return bloc;
  }

  final spoiler = ContentFilterRules.fromKeywords(['spoiler']);

  testWidgets('filters related videos by title and keeps raw recommendations', (
    tester,
  ) async {
    await pumpRecommendations(
      tester,
      relatedVideos: [
        filterTestVideo('keep', 'Safe recommendation'),
        filterTestVideo('hidden', 'Spoiler recommendation'),
      ],
      rules: spoiler,
    );

    expect(find.text('Safe recommendation'), findsOneWidget);
    expect(find.text('Spoiler recommendation'), findsNothing);
    expect(find.text('相关推荐均已被关键词过滤规则隐藏。'), findsNothing);
  });

  testWidgets(
    'shows a filtered empty state, not the no-recommendations state',
    (tester) async {
      await pumpRecommendations(
        tester,
        relatedVideos: [filterTestVideo('hidden', 'Spoiler recommendation')],
        rules: spoiler,
      );

      expect(find.text('相关推荐均已被关键词过滤规则隐藏。'), findsOneWidget);
      expect(find.text('暂无相关推荐'), findsNothing);
      expect(find.text('继续加载'), findsNothing);
    },
  );

  testWidgets('rule removal restores recommendations from the raw detail', (
    tester,
  ) async {
    final bloc = await pumpRecommendations(
      tester,
      relatedVideos: [
        filterTestVideo('keep', 'Safe recommendation'),
        filterTestVideo('hidden', 'Spoiler recommendation'),
      ],
      rules: spoiler,
    );
    expect(find.text('Spoiler recommendation'), findsNothing);

    bloc.publish(
      bloc.state.copyWith(contentFilterRules: ContentFilterRules.empty),
    );
    await tester.pump();

    expect(find.text('Safe recommendation'), findsOneWidget);
    expect(find.text('Spoiler recommendation'), findsOneWidget);
    expect(find.text('相关推荐均已被关键词过滤规则隐藏。'), findsNothing);
  });
}
