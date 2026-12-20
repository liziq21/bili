import 'dart:async';

import 'package:app/design/design.dart';
import 'package:app/feature/video/bloc/video_bloc.dart';
import 'package:app/feature/video/common_widgets/info/creator_profile_section.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/providers/media_sources_provider.dart';
import 'package:app/routing/source_link_navigation.dart';
import 'package:bilibili/bilibili.dart';
import 'package:data/data.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../helpers/source_localization.dart';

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

final _catalog = MediaSourceCatalog([
  MediaSourceDefinition(
    id: 'bilibili',
    fallbackName: 'Bilibili',
    create: _FakeSource.new,
    linkResolver: const BiliLinkResolver(),
  ),
]);

final class _RecordingLauncher() implements ExternalLinkLauncher {
  final opened = <Uri>[];

  @override
  Future<bool> openExternal(Uri uri) async {
    opened.add(uri);
    return true;
  }
}

VideoDetail _detail({
  String? profileUrl = 'https://space.bilibili.com/123456',
  String? avatarUrl,
  String name = 'Creator name',
  int? subscribers,
}) => VideoDetail(
  video: VideoModel(
    id: 'BV1xx411c7mD',
    title: 'A video',
    url: 'https://www.bilibili.com/video/BV1xx411c7mD',
  ),
  creator: CreatorProfile(
    id: '123456',
    name: name,
    profileUrl: profileUrl,
    thumbnailUrl: avatarUrl,
    subscribers: subscribers,
  ),
);

void main() {
  late _RecordingLauncher launcher;
  late GoRouter router;

  Widget mount({
    String? profileUrl = 'https://space.bilibili.com/123456',
    String? avatarUrl,
    double? width,
    String name = 'Creator name',
    int? subscribers,
    double textScale = 1,
  }) {
    launcher = _RecordingLauncher();
    router = GoRouter(
      initialLocation: '/',
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) {
            final content = BlocProvider<VideoBloc>.value(
              value: _MockVideoBloc(
                VideoState(
                  videoDetail: _detail(
                    profileUrl: profileUrl,
                    avatarUrl: avatarUrl,
                    name: name,
                    subscribers: subscribers,
                  ),
                ),
              ),
              child: MultiProvider(
                providers: [
                  Provider<MediaSource>.value(value: const _FakeSource()),
                  Provider<MediaSourceCatalog>.value(value: _catalog),
                  Provider<ExternalLinkLauncher>.value(value: launcher),
                ],
                child: withSourceLocalizationResolvers(
                  Scaffold(
                    body: Center(
                      child: SizedBox(
                        width: width,
                        child: const CreatorProfileSection(),
                      ),
                    ),
                  ),
                ),
              ),
            );
            return MediaQuery(
              data: MediaQuery.of(context)
                  .copyWith(textScaler: TextScaler.linear(textScale)),
              child: content,
            );
          },
        ),
        GoRoute(
          path: '/space/:mid',
          builder: (context, state) => Scaffold(
            body: Text(
              'space:${state.pathParameters['mid']}'
              '?source=${state.uri.queryParameters['source']}',
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);

    return MaterialApp.router(
      routerConfig: router,
      locale: const Locale('zh'),
      localizationsDelegates: const [
        ...AppLocalizations.localizationsDelegates,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
    );
  }

  AppLocalizations l10nOf(WidgetTester tester) =>
      AppLocalizations.of(tester.element(find.byType(CreatorProfileSection)))!;

  void expectNoTruncatedOneLineText(WidgetTester tester) {
    final oneLineTexts = tester
        .widgetList<Text>(
          find.descendant(
            of: find.byType(CreatorProfileSection),
            matching: find.byType(Text),
          ),
        )
        .where((text) => text.maxLines == 1);
    expect(oneLineTexts, isNotEmpty);
    for (final text in oneLineTexts) {
      final paragraph = tester.renderObject<RenderParagraph>(
        find.byWidget(text),
      );
      expect(
        paragraph.didExceedMaxLines,
        isFalse,
        reason: 'truncated: ${text.data}',
      );
    }
  }

  testWidgets('the open action navigates to the creator page in-app', (
    tester,
  ) async {
    await tester.pumpWidget(mount());

    await tester.tap(find.byTooltip(l10nOf(tester).openCreatorProfile));
    await tester.pumpAndSettle();

    expect(find.text('space:123456?source=bilibili'), findsOneWidget);
    expect(launcher.opened, isEmpty);
  });

  testWidgets('tapping the identity keeps the current source', (tester) async {
    await tester.pumpWidget(mount());

    await tester.tap(find.text('Creator name'));
    await tester.pumpAndSettle();

    expect(find.text('space:123456?source=bilibili'), findsOneWidget);
  });

  testWidgets('the copy action copies without navigating', (tester) async {
    final clipboardCalls = <MethodCall>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') clipboardCalls.add(call);
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    await tester.pumpWidget(mount());

    await tester.tap(find.byTooltip(l10nOf(tester).copyCreatorLink));
    await tester.pump();

    expect(
      (clipboardCalls.single.arguments as Map<Object?, Object?>)['text'],
      'https://space.bilibili.com/123456',
    );
    expect(find.textContaining('space:'), findsNothing);
  });

  group('copying the creator link', () {
    late List<MethodCall> clipboardCalls;
    late TestDefaultBinaryMessenger messenger;

    void mockClipboard({Completer<void>? gate, Object? error}) {
      clipboardCalls = <MethodCall>[];
      messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method != 'Clipboard.setData') return null;
        clipboardCalls.add(call);
        if (gate != null) await gate.future;
        if (error != null) throw error;
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );
    }

    testWidgets('reports success only after the write lands', (tester) async {
      // Given a clipboard write that has not finished yet.
      final gate = Completer<void>();
      mockClipboard(gate: gate);
      await tester.pumpWidget(mount());
      final l10n = l10nOf(tester);

      // When the copy action is tapped.
      await tester.tap(find.byTooltip(l10n.copyCreatorLink));
      await tester.pump();

      // Then no success is claimed while the write is still pending.
      expect(clipboardCalls, hasLength(1));
      expect(find.text(l10n.trackCopiedToClipboard), findsNothing);

      gate.complete();
      await tester.pump();

      expect(find.text(l10n.trackCopiedToClipboard), findsOneWidget);
      expect(find.text(l10n.copyLinkFailed), findsNothing);
    });

    testWidgets('reports a failure instead of success when the write fails', (
      tester,
    ) async {
      // Given a clipboard write that fails.
      mockClipboard(error: PlatformException(code: 'clipboard_unavailable'));
      await tester.pumpWidget(mount());
      final l10n = l10nOf(tester);

      await tester.tap(find.byTooltip(l10n.copyCreatorLink));
      await tester.pump();

      // Then the user is told the copy failed, not that it worked.
      expect(find.text(l10n.copyLinkFailed), findsOneWidget);
      expect(find.text(l10n.trackCopiedToClipboard), findsNothing);
    });

    testWidgets('stays silent when the section unmounts mid-write', (
      tester,
    ) async {
      // Given a pending write and a section that leaves the tree while it runs.
      final gate = Completer<void>();
      mockClipboard(gate: gate);
      await tester.pumpWidget(mount());
      final l10n = l10nOf(tester);

      await tester.tap(find.byTooltip(l10n.copyCreatorLink));
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      gate.complete();
      await tester.pump();

      // Then nothing is shown through the disposed messenger and nothing throws.
      expect(tester.takeException(), isNull);
      expect(find.text(l10n.trackCopiedToClipboard), findsNothing);
      expect(find.text(l10n.copyLinkFailed), findsNothing);
    });
  });

  testWidgets('keeps the avatar placeholder when the image cannot load', (
    tester,
  ) async {
    // #1146：URL 非空但图片加载不到时，圆里必须留下占位图标，而不是空圆。
    await tester.pumpWidget(
      mount(avatarUrl: 'https://example.com/missing.png'),
    );
    await tester.pump();

    expect(
      find.descendant(
        of: find.byType(CreatorProfileSection),
        matching: find.byIcon(AppIcons.avatarFallback),
      ),
      findsOneWidget,
    );
  });

  testWidgets('hides both link actions when the source has no profile url', (
    tester,
  ) async {
    await tester.pumpWidget(mount(profileUrl: null));

    expect(find.byTooltip(l10nOf(tester).openCreatorProfile), findsNothing);
    expect(find.byTooltip(l10nOf(tester).copyCreatorLink), findsNothing);
  });

  testWidgets('keeps the actions inline at the default text scale', (
    tester,
  ) async {
    // 360dp 卡片的内部宽度是 344dp：旧阈值 380 会在这里退回两行，
    // 把卡片撑到 ~110dp（#1145）。
    await tester.pumpWidget(mount(width: 360));

    final card = tester.getSize(find.byType(CreatorProfileSection));
    expect(card.height, lessThan(70), reason: 'height=${card.height}');

    // 默认字号下操作区仍与昵称同行（#1174 不能回退 #1145 的紧凑目标）。
    final nameRect = tester.getRect(find.text('Creator name'));
    final openRect = tester.getRect(
      find.byTooltip(l10nOf(tester).openCreatorProfile),
    );
    expect(openRect.top, lessThan(nameRect.bottom));
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps the stacked card compact below the inline threshold', (
    tester,
  ) async {
    await tester.pumpWidget(mount(width: 300));

    final card = tester.getSize(find.byType(CreatorProfileSection));
    // 40dp 头像 + 48dp 触控盒 + 上下各 4dp 内边距；不再额外留行间距。
    expect(card.height, lessThan(100), reason: 'height=${card.height}');
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows the full identity at a 2x text scale on a 360dp card', (
    tester,
  ) async {
    // 2 倍字号下操作区随文字变宽，昵称与关注数不能再被挤进同一行（#1174）。
    const name = 'Creator';
    await tester.pumpWidget(
      mount(width: 360, textScale: 2, name: name, subscribers: 1234567),
    );

    final nameRect = tester.getRect(find.text(name));
    final openRect = tester.getRect(
      find.byTooltip(l10nOf(tester).openCreatorProfile),
    );
    expect(
      openRect.top,
      greaterThanOrEqualTo(nameRect.bottom - 1),
      reason: 'actions must move below the identity at 2x',
    );

    expectNoTruncatedOneLineText(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps a wide card inline at 3x when the text share still fits', (
    tester,
  ) async {
    await tester.pumpWidget(
      mount(width: 640, textScale: 3, name: 'Creator', subscribers: 1234567),
    );

    final nameRect = tester.getRect(find.text('Creator'));
    final openRect = tester.getRect(
      find.byTooltip(l10nOf(tester).openCreatorProfile),
    );
    expect(openRect.top, lessThan(nameRect.bottom));

    expectNoTruncatedOneLineText(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('stacks a wide card at 4x when the identity no longer fits', (
    tester,
  ) async {
    await tester.pumpWidget(
      mount(width: 700, textScale: 4, name: 'Creator', subscribers: 1234567),
    );

    final nameRect = tester.getRect(find.text('Creator'));
    final openRect = tester.getRect(
      find.byTooltip(l10nOf(tester).openCreatorProfile),
    );
    expect(openRect.top, greaterThanOrEqualTo(nameRect.bottom - 1));

    expectNoTruncatedOneLineText(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('keeps the 340dp budget below 1x instead of shrinking it', (
    tester,
  ) async {
    await tester.pumpWidget(
      mount(width: 350, textScale: 0.9, subscribers: 1234567),
    );

    final nameRect = tester.getRect(find.text('Creator name'));
    final openRect = tester.getRect(
      find.byTooltip(l10nOf(tester).openCreatorProfile),
    );
    expect(openRect.top, greaterThanOrEqualTo(nameRect.bottom - 1));

    expectNoTruncatedOneLineText(tester);
    expect(tester.takeException(), isNull);
  });
}
