import 'package:app/design/design.dart';
import 'package:app/feature/video/bloc/video_bloc.dart';
import 'package:app/feature/video/common_widgets/info/action_buttons_section.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/providers/media_sources_provider.dart';
import 'package:data/data.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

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

class const _FakeSource() extends MediaSource {
  @override
  String get id => 'bilibili';

  @override
  SourceCapabilities get capabilities => const SourceCapabilities();
}

final _detail = VideoDetail(
  video: const VideoModel(
    id: 'BV1xx411c7mD',
    title: 'A video',
    url: 'https://www.bilibili.com/video/BV1xx411c7mD',
  ),
  likeCount: 100,
  favoriteCount: 20,
  shareCount: 5,
);

Widget _mount() => BlocProvider<VideoBloc>.value(
  value: _MockVideoBloc(VideoState(videoDetail: _detail)),
  child: Provider<MediaSource>.value(
    value: const _FakeSource(),
    child: MaterialApp(
      localizationsDelegates: const [
        ...AppLocalizations.localizationsDelegates,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('zh'),
      home: const Scaffold(body: ActionButtonsSection()),
    ),
  ),
);

void main() {
  testWidgets('the read-only like action draws no button surface', (
    tester,
  ) async {
    await tester.pumpWidget(_mount());

    AnimatedContainer surfaceOf(IconData icon) =>
        tester.widget<AnimatedContainer>(
          find
              .ancestor(
                of: find.byIcon(icon),
                matching: find.byType(AnimatedContainer),
              )
              .first,
        );

    expect(surfaceOf(AppIcons.like).decoration, isNull);
    expect(surfaceOf(AppIcons.favorite).decoration, isNotNull);
  });

  testWidgets('the local playlist action uses the playlist-add icon', (
    tester,
  ) async {
    await tester.pumpWidget(_mount());

    final section = find.byType(ActionButtonsSection);
    expect(
      find.descendant(of: section, matching: find.byIcon(AppIcons.playlistAdd)),
      findsOneWidget,
    );
    expect(
      find.descendant(of: section, matching: find.byIcon(AppIcons.queue)),
      findsNothing,
    );
  });
}
