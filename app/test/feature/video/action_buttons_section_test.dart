import 'dart:async';

import 'package:app/datastore/preferences_data_source.dart';
import 'package:app/domain/data_source_config.dart';
import 'package:app/domain/effective_source_capabilities.dart';
import 'package:app/domain/product_feature.dart';
import 'package:app/design/design.dart';
import 'package:app/feature/video/bloc/video_bloc.dart';
import 'package:app/feature/video/common_widgets/info/action_buttons_section.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:data/data.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:model/model.dart' show Result;
import 'package:provider/provider.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../../helpers/clipboard.dart';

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

class const _DanmakuSource() extends DanmakuRemoteDataSource {
  @override
  String get sourceId => 'bilibili';

  @override
  Future<Result<List<DanmakuComment>, Exception>> getDanmaku(
    String videoId, {
    int? pageIndex,
  }) async => const Result.success(<DanmakuComment>[]);
}

class const _DanmakuMediaSource() extends MediaSource {
  @override
  String get id => 'bilibili';

  @override
  SourceCapabilities get capabilities => const SourceCapabilities(
    video: VideoCapabilities(danmaku: _DanmakuSource()),
  );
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

Widget _mount({
  PreferencesDataSource? preferences,
  MediaSource source = const _FakeSource(),
  DataSourceConfig? config,
  double textScale = 1,
}) {
  final effective = resolveEffectiveSourceCapabilities(
    sourceId: source.id,
    capabilities: source.capabilities,
    config: config ?? DataSourceConfig(),
  );
  final tree = BlocProvider<VideoBloc>.value(
    value: _MockVideoBloc(VideoState(videoDetail: _detail)),
    child: Provider<EffectiveSourceCapabilities>.value(
      value: effective,
      child: Provider<MediaSource>.value(
        value: source,
        child: MaterialApp(
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('zh'),
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(textScale)),
              child: const Scaffold(body: ActionButtonsSection()),
            ),
          ),
        ),
      ),
    ),
  );
  if (preferences == null) return tree;
  return Provider<PreferencesDataSource>.value(value: preferences, child: tree);
}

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

  testWidgets('the local playlist action uses the library-add icon', (
    tester,
  ) async {
    await tester.pumpWidget(_mount());

    final section = find.byType(ActionButtonsSection);
    expect(
      find.descendant(of: section, matching: find.byIcon(AppIcons.libraryAdd)),
      findsOneWidget,
    );
    // 播放队列的 `queue` 与「加入队列」动作的 `playlistAdd` 都不属于这一行：
    // 本地播放列表是持久库，与本次播放的临时队列是两件事（#1177）。
    expect(
      find.descendant(of: section, matching: find.byIcon(AppIcons.queue)),
      findsNothing,
    );
    expect(
      find.descendant(of: section, matching: find.byIcon(AppIcons.playlistAdd)),
      findsNothing,
    );
  });

  testWidgets(
    'reflects a persisted danmaku-off value when it subscribes after the '
    'first reader',
    (tester) async {
      // Given danmaku switched off in preferences and a consumer (the player
      // overlay) that already subscribed and read the current value.
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.withData({
            PreferencesKey.danmakuEnabled.name: false,
          });
      final preferences = PreferencesDataSource();
      addTearDown(preferences.dispose);

      final firstValues = <bool>[];
      final firstSub = preferences
          .streamOf(PreferencesKey.danmakuEnabled)
          .listen(firstValues.add);
      addTearDown(firstSub.cancel);
      await tester.pump();
      expect(firstValues, [false]);

      // When the action bar mounts and joins the existing stream.
      await tester.pumpWidget(
        _mount(preferences: preferences, source: const _DanmakuMediaSource()),
      );
      await tester.pump();

      // Then it shows the persisted state instead of its `true` default.
      final l10n = AppLocalizations.of(
        tester.element(find.byType(ActionButtonsSection)),
      )!;
      expect(find.text(l10n.danmakuStateOff), findsOneWidget);
      expect(find.text(l10n.danmakuStateOn), findsNothing);
    },
  );

  testWidgets('hides the danmaku toggle when the user disabled it', (
    tester,
  ) async {
    await tester.pumpWidget(
      _mount(
        source: const _DanmakuMediaSource(),
        config: DataSourceConfig().withFeatureEnabled(
          sourceId: 'bilibili',
          feature: ProductFeature.videoDanmaku,
          enabled: false,
        ),
      ),
    );

    final l10n = AppLocalizations.of(
      tester.element(find.byType(ActionButtonsSection)),
    )!;
    expect(find.text(l10n.danmakuStateOn), findsNothing);
    expect(find.text(l10n.danmakuStateOff), findsNothing);
    expect(find.byIcon(AppIcons.share), findsOneWidget);
  });

  group('copying the video link', () {
    Future<void> tapShare(WidgetTester tester) async {
      await tester.tap(find.byIcon(AppIcons.share));
      await tester.pump();
    }

    testWidgets('reports success only after the write lands', (tester) async {
      // Given a clipboard write that has not finished yet.
      final gate = Completer<void>();
      final clipboardCalls = mockClipboardWrites(gate: gate);
      await tester.pumpWidget(_mount());
      final l10n = AppLocalizations.of(
        tester.element(find.byType(ActionButtonsSection)),
      )!;

      // When the share action is tapped.
      await tapShare(tester);

      // Then no success is claimed while the write is still pending.
      expect(clipboardCalls, hasLength(1));
      expect(find.text(l10n.trackCopiedToClipboard), findsNothing);

      gate.complete();
      await tester.pump();

      // And the success snackbar follows the completed write.
      expect(find.text(l10n.trackCopiedToClipboard), findsOneWidget);
      expect(find.text(l10n.copyLinkFailed), findsNothing);
    });

    testWidgets('reports a failure instead of success when the write fails', (
      tester,
    ) async {
      // Given a clipboard write that fails.
      mockClipboardWrites(
        error: PlatformException(code: 'clipboard_unavailable'),
      );
      await tester.pumpWidget(_mount());
      final l10n = AppLocalizations.of(
        tester.element(find.byType(ActionButtonsSection)),
      )!;

      await tapShare(tester);

      // Then the user is told the copy failed, not that it worked.
      expect(find.text(l10n.copyLinkFailed), findsOneWidget);
      expect(find.text(l10n.trackCopiedToClipboard), findsNothing);
    });

    testWidgets('stays silent when the bar unmounts mid-write', (tester) async {
      // Given a pending write and a bar that leaves the tree while it runs.
      final gate = Completer<void>();
      mockClipboardWrites(gate: gate);
      await tester.pumpWidget(_mount());
      final l10n = AppLocalizations.of(
        tester.element(find.byType(ActionButtonsSection)),
      )!;

      await tapShare(tester);
      await tester.pumpWidget(const SizedBox());
      gate.complete();
      await tester.pump();

      // Then nothing is shown through the disposed messenger and nothing throws.
      expect(tester.takeException(), isNull);
      expect(find.text(l10n.trackCopiedToClipboard), findsNothing);
      expect(find.text(l10n.copyLinkFailed), findsNothing);
    });
  });

  testWidgets('fits five buttons at 320dp with 2x text', (tester) async {
    // #1191：静态审查怀疑固定 Row 在窄屏 + 大字号下溢出，先测再决定是否改布局。
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      _mount(source: const _DanmakuMediaSource(), textScale: 2),
    );
    await tester.pump();

    expect(tester.takeException(), isNull);
    for (final icon in [
      AppIcons.like,
      AppIcons.favorite,
      AppIcons.libraryAdd,
      AppIcons.share,
      AppIcons.danmakuOn,
    ]) {
      expect(find.byIcon(icon), findsOneWidget, reason: '$icon missing');
    }
  });

  testWidgets('keeps the five buttons on one spread row when they fit', (
    tester,
  ) async {
    // 320dp + 2x 需要换行；常规宽度下必须仍是单行 spaceAround 分布，
    // 否则 Wrap 会把按钮挤成一段居中块。
    tester.view.physicalSize = const Size(400, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_mount(source: const _DanmakuMediaSource()));
    await tester.pump();

    final centers = [
      AppIcons.like,
      AppIcons.favorite,
      AppIcons.libraryAdd,
      AppIcons.share,
      AppIcons.danmakuOn,
    ].map((icon) => tester.getCenter(find.byIcon(icon))).toList();

    expect(
      centers.map((center) => center.dy).toSet(),
      hasLength(1),
      reason: 'buttons wrapped onto more than one row',
    );
    final gaps = [
      for (var i = 1; i < centers.length; i++)
        centers[i].dx - centers[i - 1].dx,
    ];
    for (final gap in gaps) {
      expect(gap, closeTo(gaps.first, 1));
    }
    // 等距本身不足以区分 spaceAround 与居中紧排：后者相邻间距同样相等。
    // 首尾按钮必须贴住两端，才说明剩余空间被均分到了外侧。
    final bar = tester.getRect(find.byType(ActionButtonsSection));
    expect(centers.first.dx, lessThan(bar.left + bar.width * 0.25));
    expect(centers.last.dx, greaterThan(bar.right - bar.width * 0.25));
  });
}
