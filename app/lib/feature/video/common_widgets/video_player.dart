import 'dart:async';
import 'dart:math' as math;

import 'package:data/data.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:gap/gap.dart';
import 'package:material_ui/material_ui.dart';
// media_kit_video 也导出名为 VideoState 的控件状态类，与本页 bloc 的
// VideoState 同名。此处藏掉它，VideoState 全指 bloc 的状态。
import 'package:media_kit_video/media_kit_video.dart' hide VideoState;
import 'package:model/model.dart';

import '../../../datastore/preferences_data_source.dart';
import '../../../data/repository/video_detail_repository.dart';
import '../../../design/design.dart';
import '../../../domain/app_settings.dart';
import '../../../domain/sleep_timer_action.dart';
import '../../../domain/sleep_timer_notifier.dart';
import 'playback_speed_chip.dart';
import 'player_gesture_layer.dart';
import 'player_keyboard_shortcuts.dart';
import 'playback_queue_sheet.dart';
import 'quality_picker_chip.dart';
import 'sleep_timer_chip.dart';
import 'sleep_timer_controller.dart';
import 'sleep_timer_scope.dart';
import '../danmaku/danmaku_overlay.dart';
import '../../../player/danmaku/danmaku_settings_sheet.dart';
import '../../../l10n/localization_file/app_localizations.dart';
import '../../../main.dart';
import '../../../ui/common/rate_limit_retry.dart';
import '../bloc/video_bloc.dart';
import '../video_queue_request.dart';
import '../../../player/playback_error_label.dart';
import '../player/brightness_service.dart';
import '../../../player/media_playback_controller.dart';
import '../../../player/playback_error.dart';

part 'player/sleep_timer_host.dart';
part 'player/transport_controls.dart';
part 'player/video_surface.dart';
part 'player/player_control_bar.dart';
part 'player/playback_progress_bar.dart';
part 'player/loading_error_views.dart';
part 'player/overlay_buttons.dart';
part 'player/embedded_player_layout.dart';

/// 画面下方控制行的密度档位（#1216）。
///
/// [combined] 把传输与次要控制合并成一行；[compact] 只保留主行七项并把
/// 低频操作收进溢出菜单；[stacked] 退回传输与次要控制分开的两行。
enum _ControlsDensity() {
  combined,
  compact,
  stacked,
}

/// 视频播放器：把 [MediaStream] 接到原生播放管线并渲染画面。
///
/// 替代 `VideoPlayerPlaceholder` 的假件。播放地址由 [VideoBloc] 在
/// [LoadMediaStream] 里解析，本组件只负责拿到就播、出错就显示在播放区域内——
/// 简介与评论区不受影响。
///
/// 队列层：画面下方的控制条提供下一首 / 上一首 / 循环播放模式，直接调用
/// [MediaPlaybackController] 的队列 API。控制条只在 [controller] 非 null
/// （即由 [VideoScreen] 页面级注入）时渲染；单独使用本组件（如既有 widget
/// 测试）时保持旧行为，不渲染控制条。
class const VideoPlayer({
  super.key,

  /// 画面显示比例。null 表示跟随视频自身尺寸（由播放器解出的
  /// `videoParams` 决定），解出之前按 16:9 占位。
  ///
  /// 竖屏/方形投稿必须走这个缺省：容器写死 16:9 时，非 16:9 的画面只能在
  /// 容器里 contain 成很小的一块，四周全是黑边。
  final double? aspectRatio,

  /// 播放器会话，为 null 时组件自建并在销毁时释放。
  ///
  /// 测试用它注入假实现：真实的 [MediaPlaybackController] 会初始化原生库，
  /// 在 widget 测试环境里起不来。
  final MediaPlaybackController? controller,

  /// 是否铺满所在区域（全屏）。
  ///
  /// 由页面持有而非本组件自持：铺满需要父级把本组件放进 [Expanded]，那是
  /// 页面布局的决定。本组件只按该标志切换「按视频比例内嵌」与「铺满」两种
  /// 布局：内嵌时容器比例跟随视频（竖屏/方形不再被塞进 16:9），只有视频
  /// 比例尚未解出时才按 16:9 占位。
  final bool fullscreen = false,

  /// 桌面端方向键的普通 / Shift 快进步长。
  final Duration keyboardSeekStep = kKeyboardSeekStep,
  final Duration keyboardSeekStepWithShift = kKeyboardSeekStepLong,

  /// 进入 / 退出全屏。横屏与系统 UI 的切换由页面负责。
  final VoidCallback? onToggleFullscreen,

  /// 重新解析播放地址。用于媒体地址在播放器打开前就失败的情况。
  final VoidCallback? onRetry,

  /// 最小化：退出全屏并暂停播放，保留播放位置。
  final VoidCallback? onMinimize,

  /// 睡眠定时器到点选择「关闭播放器」时调用，通常是页面的返回入口。
  final VoidCallback? onExit,

  /// 叠在画面左上角的页面级控件，通常是返回入口。
  ///
  /// 由页面传入而不是页面自己按固定偏移叠在播放器方块上：画面按高度收缩后
  /// 会在方块里居中、两侧留边，按方块定位的按钮会孤立在远端黑边中（#1144）。
  /// 放进画面矩形后，画面怎么缩放，按钮都贴着自己的左上角。
  final Widget? overlayLeading,

  /// 画面构建器，缺省渲染原生 [Video]。
  ///
  /// 真 [Video] 依赖平台 Texture Registry 与 libmpv OpenGL，widget 测试里
  /// 渲染会挂住 pump，故测试经此参数注入纯 Flutter 画面，只测外围交互。
  final Widget Function(MediaPlaybackController controller)? surfaceBuilder,

  /// 1 起算的分 P 序号；null 表示默认（第一）分 P。
  ///
  /// 换画质要重新解析地址，带上它才不会跳回第一分 P。
  final int? pageIndex,

  /// 路由打开的那条视频 id。
  ///
  /// [pageIndex] 只属于它：追加到队列的其他视频重新解析地址时不能套用。
  /// 单独用详情里的 videoId 判断不可靠——详情未加载时它是 null。
  final String? routeVideoId,

  /// 已解析的播放队列。非空时以队列方式起播，而不是只播当前这一条。
  ///
  /// 解析在页面层完成（需要 repository 与失败跳过），播放层只接收结果。
  final VideoQueueResult? queue,

  /// 队列已经交给播放层打开时回调一次。
  ///
  /// 页面据此启动渐进式预取：起播条目先播，其余条目在队列打开后再逐条补入。
  final VoidCallback? onQueueOpened,
}) extends StatefulWidget {
  @override
  State<VideoPlayer> createState() => _VideoPlayerState();
}

class _VideoPlayerState() extends State<VideoPlayer> {
  MediaPlaybackController? _playback;

  /// 全屏与内嵌两套布局共用同一个画面 State，切换全屏不会重新 open 媒体。
  final _surfaceKey = GlobalKey();

  /// 播放器解出的视频比例；未知时为 null。
  double? _videoAspectRatio;
  StreamSubscription<double?>? _aspectRatioSubscription;

  /// 容器比例：显式指定优先，其次视频自身比例，最后退回 16:9。
  ///
  /// 播放器已经在解出尺寸时直接读它的当前值：组件晚于播放器挂载时（换页、
  /// 重建）不会收到之前那次广播，只订阅变化流会一直停在 16:9。
  double get _aspectRatio =>
      widget.aspectRatio ??
      _videoAspectRatio ??
      _playback?.videoAspectRatio ??
      16 / 9;

  /// 竖屏/方形内容在无高度约束时的高度上限（视口占比）。
  ///
  /// 没有这条上限时，竖屏视频按宽度撑出的高度会是宽度的一倍多，把下方简介
  /// 与评论挤出屏幕。
  static const double _portraitHeightFraction = 0.6;

  /// 内嵌播放器可用高度低于此值时不显示进度条。
  ///
  /// 控制栏不参与压缩，进度行约占 40，按钮行约占 56；再留约 100 给画面，
  /// 低于 200 时加上进度行就会把画面压到 0 高。
  static const double _minHeightForProgressBar = 200;

  /// 传输控制与次要控制合并成一行时的控制栏自然高度（进度行 + 合并行）。
  ///
  /// 只用于估算「合并后画面能有多宽」，不参与排版；估算偏大只会让合并更保守。
  static const double _controlsHeightCombined = 112;

  /// 返回入口预留区的估算高度：48dp 按钮 + 上下各 8dp 边距。
  static const double _overlayBandHeight = 64;

  /// 进度行 + 传输行 + 次要行的自然高度（含上下 padding）。
  ///
  /// 只用于判断「返回入口 + 两行控制」还放不放得下，不参与排版。
  static const double _controlsHeightStacked = 164;

  /// 合并行的最小可用宽度。
  ///
  /// 五个传输按钮约 286，定时 / 画质 / 倍速 / 全屏约 269，加上间距与行内边距
  /// 约 592。画面窄于这个宽度时合并行会换行变高，反过来把画面挤得更小，
  /// 所以宁可退回两行分开排（#1144）。
  static const double _minWidthForCombinedControls = 620;

  /// 紧凑单行（主行七项 + 溢出菜单）在 1x 下的实测最小可用宽度。
  ///
  /// 实测（`test/feature/video/compact_controls_test.dart`，en 1x，队列非空）：
  /// 传输核心 144 + 队列入口 48 + 画质 77 / 倍速 48.5 / 全屏 48 / 菜单 48，
  /// 组间距 8，行内留白 16。widget 测试字体比 Roboto 宽，实测需要 450dp 才
  /// 不溢出，因此取 452 作为下限；折叠屏左栏 454dp 刚好能进紧凑模式。中文
  /// 更窄（画质 chip 48.5 vs 77），字号放大后按比例走高或回退到两行。
  static const double _minWidthForCompactControls = 452;

  /// 紧凑单行的启用下限（视口宽度）。
  ///
  /// 小于 600dp 的手机竖屏保留 #737 的三行布局，不在本工单范围内改变；
  /// 这里比较的是视口宽度而不是设备型号或方向。
  static const double _compactControlsMinViewportWidth = 600;

  /// 是否由本组件创建（进而由本组件释放），区别于外部注入的会话。
  bool _ownsPlayback = false;

  /// 控制层是否展开。全屏与竖屏 / 方形内嵌（控制栏浮在画面上）都会自动收起。
  bool _controlsVisible = true;

  /// 控制层的自动收起定时器。
  Timer? _autoHideControls;

  /// 当前按在播放器上的指针数；拖动进度条等交互期间暂停自动收起。
  int _activePointers = 0;

  /// 系统是否开启了无障碍导航（读屏 / 辅助触控）。
  ///
  /// 开启时控制栏保持展开、暂停自动收起：收起后的控制栏虽然还在语义树里，
  /// 但 [IgnorePointer] 会阻断它的语义动作，读屏用户无法再暂停或调进度。
  bool _accessibleNavigation = false;

  /// 展开控制层后多久自动收起。
  static const Duration _autoHideDelay = Duration(seconds: 3);

  /// 竖屏 / 方形内嵌播放时控制栏浮在画面上，需要自动收起，避免一直遮住
  /// 画面底部（含字幕）。
  bool get _overlayControlsActive => !widget.fullscreen && _aspectRatio <= 1;

  bool get _autoHideEnabled => widget.fullscreen || _overlayControlsActive;

  @override
  void initState() {
    super.initState();
    // 首次构建就处于全屏时同样先收起控制层，与切换进来的路径保持一致。
    _controlsVisible = !widget.fullscreen;
    if (_overlayControlsActive) _armAutoHide();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final accessibleNavigation = MediaQuery.accessibleNavigationOf(context);
    if (accessibleNavigation == _accessibleNavigation) return;
    _accessibleNavigation = accessibleNavigation;
    if (accessibleNavigation) {
      // 读屏开启后控制栏必须可操作：立即展开并停掉自动收起计时。
      _autoHideControls?.cancel();
      if (!_controlsVisible) setState(() => _controlsVisible = true);
    } else {
      _scheduleAutoHide();
    }
  }

  @override
  void didUpdateWidget(covariant VideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.fullscreen != widget.fullscreen) {
      // 进全屏先收起控制层（画面要干净），退出全屏恢复常显。
      // 读屏开启时全屏也保持展开：收起后自动收起已被停用，画面点击
      // 又是读屏唯一入口，控制栏会再也回不来。
      _controlsVisible = !widget.fullscreen || _accessibleNavigation;
      _scheduleAutoHide();
      return;
    }
    if (oldWidget.aspectRatio == widget.aspectRatio) return;
    if (widget.fullscreen) return;
    if (_overlayControlsActive) {
      _armAutoHide();
    } else {
      _autoHideControls?.cancel();
      _controlsVisible = true;
    }
  }

  @override
  void dispose() {
    _autoHideControls?.cancel();
    _aspectRatioSubscription?.cancel();
    if (_ownsPlayback) {
      _playback?.dispose();
    }
    super.dispose();
  }

  /// 全屏下单击画面：展开则安排自动收起，收起则直接展开。
  void _toggleControls() {
    if (!widget.fullscreen) return;
    // 读屏开启时自动收起已停用，画面点击是唤回控制栏的唯一入口；
    // 再让它把控制栏藏掉，读屏用户就没有可操作的按钮了（#1173）。
    if (_accessibleNavigation && _controlsVisible) return;
    setState(() => _controlsVisible = !_controlsVisible);
    _scheduleAutoHide();
  }

  /// 内嵌浮层：鼠标悬停或点击画面时展开控制栏并重新计时。
  void _showControls() {
    if (_controlsVisible) {
      _scheduleAutoHide();
      return;
    }
    setState(() => _controlsVisible = true);
    _scheduleAutoHide();
  }

  /// 竖屏 / 方形内嵌单击：收起时只唤出控制栏，展开时才切换播放暂停，
  /// 避免「点一下看进度」顺手把视频暂停。
  void _handleEmbeddedTap() {
    if (!_controlsVisible) {
      _showControls();
      return;
    }
    unawaited(_playback?.playOrPause());
    _scheduleAutoHide();
  }

  /// 指针按下期间暂停自动收起，拖进度条时不会半路消失。
  void _pauseAutoHide() {
    _activePointers++;
    _autoHideControls?.cancel();
  }

  void _resumeAutoHide() {
    if (_activePointers > 0) _activePointers--;
    if (_activePointers == 0) _scheduleAutoHide();
  }

  /// 等当前帧布局完成后再计时，避免在 build 里直接创建 Timer。
  void _armAutoHide() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scheduleAutoHide();
    });
  }

  /// 重新计时：控制层展开且当前模式需要自动收起时，到点收起。
  ///
  /// 无障碍导航开启时不自动收起，避免控制栏变成读屏用户无法操作的透明层。
  void _scheduleAutoHide() {
    _autoHideControls?.cancel();
    if (_accessibleNavigation ||
        _activePointers > 0 ||
        !_autoHideEnabled ||
        !_controlsVisible) {
      return;
    }
    _autoHideControls = Timer(_autoHideDelay, () {
      if (!mounted) return;
      setState(() => _controlsVisible = false);
    });
  }

  void _ensurePlaybackCreated() {
    if (_playback != null) return;
    if (widget.controller != null) {
      _playback = widget.controller;
    } else {
      _playback = MediaPlaybackController();
      _ownsPlayback = true;
    }
    _watchAspectRatio(_playback!);
    if (_overlayControlsActive) _armAutoHide();
  }

  /// 跟随播放器解出的视频比例重建布局。
  void _watchAspectRatio(MediaPlaybackController controller) {
    _aspectRatioSubscription ??= controller.videoAspectRatios.listen((ratio) {
      if (!mounted || ratio == _videoAspectRatio) return;
      setState(() {
        _videoAspectRatio = ratio;
        if (!widget.fullscreen && (ratio == null || ratio > 1)) {
          _controlsVisible = true;
        }
      });
      if (!widget.fullscreen) {
        if (ratio != null && ratio <= 1) {
          _armAutoHide();
        } else {
          _autoHideControls?.cancel();
        }
      }
    });
  }

  /// 画面本体：按播放态选错误 / 加载 / 播放器表面。
  Widget _surface() =>
      BlocSelector<
        VideoBloc,
        VideoState,
        ({
          MediaStream? stream,
          String? streamError,
          Exception? streamFailure,
          String? videoId,
          String? title,
          String? creatorName,
          String? thumbnailUrl,
        })
      >(
        selector: (state) {
          final video = state.videoDetail?.video;
          return (
            stream: state.mediaStream,
            streamError: state.streamError,
            streamFailure: state.streamFailure,
            videoId: video?.id,
            title: video?.title,
            creatorName: video?.creatorProfileName,
            thumbnailUrl: video?.thumbnailUrl,
          );
        },
        builder: (context, data) {
          // 画面本体 + 它下方的控制行。错误 / 加载态没有进度条，但传输控制
          // 仍然可用（与旧布局一致）。
          late final Widget body;
          late final Widget Function({
            required bool showProgressBar,
            required _ControlsDensity density,
          })
          buildControls;

          final queue = widget.queue;
          final queueHasItems = queue != null && queue.items.isNotEmpty;
          final queueStart = queueHasItems
              ? queue.startIndex.clamp(0, queue.items.length - 1).toInt()
              : null;
          final queueItem = queueStart == null
              ? null
              : queue!.items[queueStart];
          // 队列已解析出可播条目时，以队列起播项构建画面；路由 id 的单条流
          // 只在没有队列时兜底。起播项失效（单条流报错）不该盖住仍能播的队列。
          // 单条模式仍要先看取流错误：旧流还在时不能用它盖住限流等来源错误。
          final surfaceStream = queueHasItems ? queueItem?.stream : data.stream;

          if (surfaceStream != null &&
              (queueHasItems || data.streamError == null)) {
            _ensurePlaybackCreated();
            final stream = surfaceStream;
            body = _VideoSurface(
              key: _surfaceKey,
              controller: _playback!,
              stream: stream,
              pageIndex: widget.pageIndex,
              routeVideoId: widget.routeVideoId,
              videoId: data.videoId,
              title: data.title,
              creatorName: data.creatorName,
              thumbnailUrl: data.thumbnailUrl,
              fullscreen: widget.fullscreen,
              controlsVisible: _controlsVisible,
              keyboardSeekStep: widget.keyboardSeekStep,
              keyboardSeekStepWithShift: widget.keyboardSeekStepWithShift,
              onToggleFullscreen: widget.onToggleFullscreen,
              onMinimize: widget.onMinimize,
              onExit: widget.onExit,
              onTapSurface: _toggleControls,
              onEmbeddedTap: _aspectRatio <= 1 ? _handleEmbeddedTap : null,
              onRetry: widget.onRetry,
              surfaceBuilder: widget.surfaceBuilder,
              queue: widget.queue,
              onQueueOpened: widget.onQueueOpened,
              aspectRatio: _aspectRatio,
            );
            // 控制行放进同一列，由 [_EmbeddedPlayerLayout] 按画面宽度整体
            // 收窄，队列侧栏展开时不会左对齐到页面而偏离居中的画面（#893）。
            buildControls = ({required showProgressBar, required density}) =>
                Column(
                  mainAxisSize: MainAxisSize.min,
                  // 各行铺满控制栏宽度：合并行只占内容宽度，不拉伸就会
                  // 居中缩成一条，底色盖不满画面宽度。
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _PlayerControlBar(
                      controller: _playback!,
                      stream: stream,
                      fullscreen: false,
                      pageIndex: widget.pageIndex,
                      showProgressBar: showProgressBar,
                      onToggleFullscreen: widget.onToggleFullscreen,
                      onExit: widget.onExit,
                    ),
                    if (density == _ControlsDensity.combined)
                      _CombinedControlsRow(
                        controller: _playback!,
                        stream: stream,
                        onToggleFullscreen: widget.onToggleFullscreen,
                        onExit: widget.onExit,
                        pageIndex: widget.pageIndex,
                        routeVideoId: widget.routeVideoId,
                        unavailableCount: widget.queue?.unavailableCount ?? 0,
                      )
                    else if (density == _ControlsDensity.compact)
                      _CompactControlsRow(
                        controller: _playback!,
                        stream: stream,
                        onToggleFullscreen: widget.onToggleFullscreen,
                        onExit: widget.onExit,
                        pageIndex: widget.pageIndex,
                        routeVideoId: widget.routeVideoId,
                        unavailableCount: widget.queue?.unavailableCount ?? 0,
                      )
                    else ...[
                      ..._transportRows(),
                      if (widget.controller != null)
                        _SecondaryControlsRow(
                          controller: _playback!,
                          stream: stream,
                          onToggleFullscreen: widget.onToggleFullscreen,
                          onExit: widget.onExit,
                          pageIndex: widget.pageIndex,
                          routeVideoId: widget.routeVideoId,
                        ),
                    ],
                  ],
                );
          } else if (data.streamError != null) {
            // 播放地址解析失败也要区分风控/限流：把 `BiliRateLimitedException`
            // 当成普通 mpv 报文再分类，只会落到 unknown，界面就显示
            // 「未知播放错误」，重试还会立刻重打同一个被拒请求。
            final rateLimited = isRateLimited(data.streamFailure);
            body = _ErrorView(
              error: MediaPlaybackException.fromMessage(data.streamError!),
              rateLimited: rateLimited,
              failure: data.streamFailure,
              scope: 'video.stream',
              onRetry: widget.onRetry,
            );
            buildControls = ({required showProgressBar, required density}) =>
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: _transportRows(),
                );
          } else {
            body = const _LoadingView();
            buildControls = ({required showProgressBar, required density}) =>
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: _transportRows(),
                );
          }

          if (widget.fullscreen) return body;

          return LayoutBuilder(
            builder: (context, constraints) {
              final showProgressBar =
                  !constraints.hasBoundedHeight ||
                  constraints.maxHeight >= _minHeightForProgressBar;
              // 画面与控制栏共用同一条宽度线：画面按可用高度收缩后，控制栏
              // 跟着画面一起变窄，而不是铺满整个播放器方块。否则画面居中带
              // 黑边时，进度条会横跨整屏、时间码落在黑边上。
              final maxVideoHeight = constraints.hasBoundedHeight
                  ? constraints.maxHeight
                  // 高度不设限（页面在滚动容器里）时，竖屏/方形画面按视口占比
                  // 封顶，否则宽度撑出的高度会把下方内容顶出屏幕。
                  : (_aspectRatio <= 1
                        ? MediaQuery.sizeOf(context).height *
                              _portraitHeightFraction
                        : null);
              final controls = buildControls(
                showProgressBar: showProgressBar,
                density: _controlsDensity(
                  constraints: constraints,
                  maxVideoHeight: maxVideoHeight,
                ),
              );
              final overlayControls = _aspectRatio <= 1;
              // 浮层控制栏默认展开，3 秒后自动淡出，避免一直遮住竖屏 /
              // 方形画面的底部（含字幕）；悬停或点击画面会重新展开。
              final controlsChild = overlayControls
                  ? IgnorePointer(
                      ignoring: !_controlsVisible,
                      child: ExcludeFocus(
                        excluding: !_controlsVisible,
                        child: AnimatedOpacity(
                          opacity: _controlsVisible ? 1 : 0,
                          duration: $styles.motion.quick,
                          // 控制栏不卸载：隐藏时保留语义树，读屏仍能找到它；
                          // 无障碍导航开启时 _scheduleAutoHide 不再收起，
                          // 语义动作因此始终可用。
                          alwaysIncludeSemantics: true,
                          child: controls,
                        ),
                      ),
                    )
                  : controls;
              // 宽度不受限时无法按可用宽度算比例，退回宽度驱动的老布局。
              if (!constraints.hasBoundedWidth) {
                return Stack(
                  children: [
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AspectRatio(aspectRatio: _aspectRatio, child: body),
                        controls,
                      ],
                    ),
                    if (widget.overlayLeading != null)
                      Positioned(
                        top: $styles.insets.xs,
                        left: $styles.insets.xs,
                        child: widget.overlayLeading!,
                      ),
                  ],
                );
              }
              // 高度上限容不下控制栏时（极矮窗口）控制栏会画到本框之外，
              // 裁剪避免它与下方内容重叠。
              final layout = ClipRect(
                child: _EmbeddedPlayerLayout(
                  aspectRatio: _aspectRatio,
                  maxVideoHeight: maxVideoHeight,
                  // 画面比盒子窄时两侧留的是画面自身的底带，而不是页面背景：
                  // 浅色主题下后者会在深色画面旁形成一条亮边（#1318）。
                  backdropColor: $styles.colors.scrim,
                  // 竖屏 / 方形画面收不窄控制栏：让它独占高度，控制栏浮在
                  // 底部，避免控制栏高度把画面再挤小（#932）。
                  overlayControls: overlayControls,
                  overlayInset: $styles.insets.xs,
                  children: [
                    ColoredBox(
                      color: $styles.colors.scrim,
                      child: AspectRatio(
                        aspectRatio: _aspectRatio,
                        child: body,
                      ),
                    ),
                    controlsChild,
                    // 页面级返回入口：由布局贴到画面左上角，并画在控制栏
                    // 之后，画面再矮也完整可见、可点（#1144）。
                    if (widget.overlayLeading != null) widget.overlayLeading!,
                  ],
                ),
              );
              if (!overlayControls) return layout;
              return MouseRegion(
                onHover: (_) => _showControls(),
                child: Listener(
                  behavior: HitTestBehavior.translucent,
                  onPointerDown: (_) => _pauseAutoHide(),
                  onPointerUp: (_) => _resumeAutoHide(),
                  onPointerCancel: (_) => _resumeAutoHide(),
                  child: layout,
                ),
              );
            },
          );
        },
      );

  /// 控制行的三档密度：完整合并 / 紧凑单行 / 两行回退。
  ///
  /// 完整合并行（十项全展开）最宽，紧凑单行（主行七项 + 溢出菜单）次之，
  /// 都放不下时退回传输与次要控制分开的两行（#1144 / #1216）。判断依据是
  /// 可用宽度与 TextScaler，不按设备型号或方向硬编码。
  _ControlsDensity _controlsDensity({
    required BoxConstraints constraints,
    required double? maxVideoHeight,
  }) {
    if (widget.controller == null) return _ControlsDensity.stacked;
    final cap = maxVideoHeight;
    final pictureWidth = cap == null || !cap.isFinite
        ? constraints.maxWidth
        : math.min(
            constraints.maxWidth,
            math.max(0.0, cap - _controlsHeightCombined) * _aspectRatio,
          );
    // 次要控制的 chip 是文字，系统字号放大后整行更宽；阈值跟着放大，否则
    // 合并行会在收窄后换行变高，反过来把画面挤小。
    final textScale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
    final combinedMinWidth = _minWidthForCombinedControls * textScale;
    // 盒子矮到放不下「返回入口 + 两行控制」时优先合并：合并后控制栏矮一半，
    // 返回入口才有自己的一条高度，控制行也不会被顶出盒子（#1177）。合并行
    // 保持整宽，所以按可用宽度而不是画面宽度判断。
    final overlayNeedsCombined =
        widget.overlayLeading != null &&
        cap != null &&
        cap.isFinite &&
        cap < _overlayBandHeight + _controlsHeightStacked &&
        constraints.maxWidth >= combinedMinWidth;
    if (overlayNeedsCombined || pictureWidth >= combinedMinWidth) {
      return _ControlsDensity.combined;
    }
    // 控制行与画面共用同一条宽度线（[_EmbeddedPlayerLayout] 把它收窄到画面
    // 宽度），所以紧凑行同样按画面宽度判断，避免选完密度后又因收窄而溢出。
    if (MediaQuery.sizeOf(context).width >= _compactControlsMinViewportWidth &&
        pictureWidth >= _minWidthForCompactControls * textScale) {
      return _ControlsDensity.compact;
    }
    return _ControlsDensity.stacked;
  }

  /// 传输控制（上一个 / 下一个 / 循环 / 队列）只有注入 controller 时才显示，
  /// 与旧布局一致；错误 / 加载态下队列操作仍然可用。
  List<Widget> _transportRows() {
    final controller = widget.controller;
    if (controller == null) return const [];
    return [
      _ControlsSurface(
        child: _TransportControls(
          controller: controller,
          unavailableCount: widget.queue?.unavailableCount ?? 0,
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    // 内嵌布局在 [_surface] 里把画面与控制行一起按画面宽度排版（#893）。
    final player = _surface();
    final controller = widget.controller;
    // 倒计时状态挂在这里而不是控制栏里：全屏切换与自动隐藏都会重建控制栏。
    if (controller == null) return player;
    return _SleepTimerHost(
      controller: controller,
      onExit: widget.onExit,
      child: player,
    );
  }
}
