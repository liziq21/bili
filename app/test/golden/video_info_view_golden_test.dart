import 'package:alchemist/alchemist.dart';
import 'package:app/data/repository/video_detail_repository.dart';
import 'package:app/domain/data_source_config.dart';
import 'package:app/domain/effective_source_capabilities.dart';
import 'package:app/feature/video/bloc/video_bloc.dart';
import 'package:app/feature/video/common_widgets/video_info_view.dart';
import 'package:app/l10n/localization_file/app_localizations.dart';
import 'package:app/player/media_playback_controller.dart';
import 'package:data/data.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:model/model.dart';
import 'package:network_image_mock/network_image_mock.dart';
import 'package:provider/provider.dart';

import '../helpers/source_localization.dart';
import 'golden_font.dart';

/// 只为 [VideoBloc] 提供一个能返回固定详情的仓库。
///
/// golden 关心的是「详情已在屏上」的渲染，不是加载流程；加载态与失败态在
/// [VideoInfoView] 里只是两个 Center，没有布局风险，留给 widget 测试。
class const _DetailRepository() implements VideoDetailRepository {
  @override
  Future<Result<VideoDetail, Exception>> getVideoDetail(
    String id, {
    int? pageIndex,
  }) async => Result.success(_detail);
  @override
  Future<Result<MediaStream, Exception>> getMediaStream(
    String id, {
    int? preferHeight,
    int? preferStreamId,
    int? pageIndex,
  }) async => Result.error(Exception('golden unused'));
}

final VideoDetail _detail = VideoDetail(
  video: VideoModel(
    id: 'BV1m44y1G7rk',
    title: 'Flutter Impeller 渲染引擎深度解析',
    url: 'https://www.bilibili.com/video/BV1m44y1G7rk',
    thumbnailUrl: 'https://example.com/thumb.jpg',
    viewCount: 386000,
    danmakuCount: 24000,
    duration: 754,
    desc: '探讨 Flutter 从 Skia 全面转向 Impeller 的底层渲染考量。',
    creatorProfileName: '技术宅小陈',
    creatorProfileId: '123456',
  ),
  creator: const CreatorProfile(
    id: '123456',
    name: '技术宅小陈',
    thumbnailUrl: 'https://example.com/avatar.jpg',
    subscribers: 128000,
    profileUrl: 'https://space.bilibili.com/123456',
  ),
  // 发布时间保持 null：相对时间依赖 DateTime.now()，写进 golden 会让基线
  // 随日历漂移。时间段的渲染由 video_info_view_test.dart 的 widget 测试覆盖。
  copyright: VideoCopyright.original,
  likeCount: 28600,
  favoriteCount: 9400,
  shareCount: 3100,
  // 章节块是手写布局迁移成 `Card.filled` + `ListTile` 的区域，基线要覆盖它。
  // 标题只用本文件已有文案里的字，避免字体子集契约因为新字形变红。
  chapters: const [
    VideoChapter(title: 'Impeller', startSeconds: 0),
    VideoChapter(title: 'Skia', startSeconds: 83),
    VideoChapter(title: '渲染引擎', startSeconds: 412),
  ],
  // 相关推荐整宽纵向排列，是详情页底部最容易被改坏的区域，基线里要有它。
  relatedVideos: [
    VideoModel(
      id: 'BV1related1',
      title: 'Flutter Impeller 渲染引擎深度解析',
      url: 'https://www.bilibili.com/video/BV1related1',
      thumbnailUrl: 'https://example.com/thumb1.jpg',
      viewCount: 12000,
      duration: 754,
      creatorProfileName: '技术宅小陈',
    ),
    VideoModel(
      id: 'BV1related2',
      title: '探讨 Flutter 从 Skia 全面转向 Impeller 的底层渲染考量。',
      url: 'https://www.bilibili.com/video/BV1related2',
      thumbnailUrl: 'https://example.com/thumb2.jpg',
      viewCount: 3400,
      duration: 412,
      creatorProfileName: '技术宅小陈',
    ),
  ],
);

/// 把 [VideoBloc] 的注入收进一个可复用的包装。
///
/// `VideoInfoView` 的详情态是一整条 [ListView]（viewport）。alchemist 的
/// `GoldenTestGroup` 用 [Table] + [IntrinsicColumnWidth] 排版，会对每个场景
/// 求固有宽度与高度；viewport 不支持返回固有尺寸（`RenderViewport does not
/// support returning intrinsic dimensions`），只给 `maxHeight` 上界不够——
/// Table 仍会去算它。必须像 [video_feed_section_golden_test] 那样用**固定
/// 尺寸**的 [SizedBox] 把 viewport 钉死，Table 拿到的是常量，不再向 viewport
/// 要固有值。
Widget _infoView({required bool withCreator}) =>
    withSourceLocalizationResolvers(
      SizedBox(
        width: 360,
        height: withCreator ? 1600 : 900,
        child: BlocProvider<VideoBloc>(
          create: (_) {
            final bloc = VideoBloc(
              repository: withCreator
                  ? _DetailRepository()
                  : _NoCreatorRepository(),
            );
            bloc.add(const LoadVideoDetail('BV1m44y1G7rk'));
            return bloc;
          },
          // 样本是 B 站视频（BV 号 + 弹幕数），来源按「有弹幕能力」构造，
          // 这样基线仍覆盖操作栏里的弹幕开关。
          child: MultiProvider(
            providers: [
              Provider<MediaSource>.value(value: const _DanmakuMediaSource()),
              Provider<EffectiveSourceCapabilities>.value(
                value: resolveEffectiveSourceCapabilities(
                  sourceId: 'bilibili',
                  capabilities: const _DanmakuMediaSource().capabilities,
                  config: DataSourceConfig(),
                ),
              ),
            ],
            child: Provider<MediaPlaybackController>.value(
              value: const _GoldenPlaybackController(),
              child: const VideoInfoView(),
            ),
          ),
        ),
      ),
    );

/// 固定时长的播放器：章节在 golden 里必须是「可跳转」态，时长又不能依赖
/// 真实播放器，否则基线会随首帧状态漂移。
class const _GoldenPlaybackController() implements MediaPlaybackController {
  @override
  PlaybackState get state => const PlaybackState(
    isPlaying: false,
    isBuffering: false,
    position: Duration.zero,
    duration: Duration(seconds: 754),
  );

  @override
  Stream<PlaybackState> get states => Stream<PlaybackState>.value(state);

  @override
  Future<void> dispose() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) {}
}

class const _DanmakuMediaSource() extends MediaSource {
  @override
  String get id => 'bilibili';

  @override
  SourceCapabilities get capabilities => const SourceCapabilities(
    video: VideoCapabilities(danmaku: _DanmakuSource()),
  );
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

class const _NoCreatorRepository() implements VideoDetailRepository {
  @override
  Future<Result<VideoDetail, Exception>> getVideoDetail(
    String id, {
    int? pageIndex,
  }) async => Result.success(
    VideoDetail(
      video: VideoModel(
        id: 'BV1noCreator',
        title: '没有 UP 主信息的视频',
        url: 'https://www.bilibili.com/video/BV1noCreator',
      ),
      // 计数显式给 0，让「无 creator」场景继续覆盖操作栏计数文字；
      // 未知计数（null）隐藏计数的情况由 video_info_view_test 单独覆盖。
      likeCount: 0,
      favoriteCount: 0,
      shareCount: 0,
    ),
  );
  @override
  Future<Result<MediaStream, Exception>> getMediaStream(
    String id, {
    int? preferHeight,
    int? preferStreamId,
    int? pageIndex,
  }) async => Result.error(Exception('golden unused'));
}

void main() {
  group('VideoInfoView golden', () {
    goldenTest(
      'renders VideoInfoView with detail loaded',
      fileName: 'video_info_view',
      pumpWidget: (tester, widget) async {
        await loadGoldenFont();
        await mockNetworkImagesFor(() async {
          await tester.pumpWidget(
            MaterialApp(
              localizationsDelegates: const [
                ...AppLocalizations.localizationsDelegates,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              locale: const Locale('zh'),
              theme: goldenTestTheme(),
              home: Scaffold(body: Center(child: widget)),
            ),
          );
          await tester.pump();
        });
      },
      builder: () => GoldenTestGroup(
        columns: 1,
        children: [
          // 详情页是一整条 ListView：头部 + UP 主 + 操作按钮 + 摘要 + 关联推荐。
          // 固定高度给足，让所有区块同框，否则 golden 只录到前两块。
          GoldenTestScenario(
            name: 'with creator',
            child: _infoView(withCreator: true),
          ),
          // creator 为 null 时 _CreatorProfileSection 应整体消失，不剩空壳。
          GoldenTestScenario(
            name: 'without creator',
            child: _infoView(withCreator: false),
          ),
        ],
      ),
    );
  });
}
