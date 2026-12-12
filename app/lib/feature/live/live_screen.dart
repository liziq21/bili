import 'dart:async';

import 'package:data/data.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:gap/gap.dart';
import 'package:media_kit_video/media_kit_video.dart' hide VideoState;
import 'package:material_ui/material_ui.dart';

import '../../design/design.dart';
import '../../l10n/localization_file/app_localizations.dart';
import '../../main.dart';
import '../../ui/video_card.dart';
import '../video/player/media_playback_controller.dart';
import '../video/player/playback_error.dart';
import '../video/danmaku/danmaku_settings_screen.dart';
import 'bloc/live_bloc.dart';
import 'bloc/providers.dart';
import 'live_danmaku_overlay.dart';
import 'live_playback_error_overlay.dart';
import 'live_quality_picker.dart';

/// 默认画面：关闭 media_kit 内置控制层。
///
/// 内置控制层会画一条全窗口宽的进度条与「当前时间 / 总时长」，直播流没有
/// 可拖动的时间轴，这些信息既无意义，又会与自绘控制条叠在一起。
Video buildLiveVideoSurface(VideoController controller) => Video(
  controller: controller,
  controls: NoVideoControls,
  fit: BoxFit.contain,
);

/// 直播页：房间信息头 + media_kit 播放器。
///
/// 直播不做队列、不做进度、不做弹幕（直播无续播语义）。
/// 播放器不复用 [VideoPlayer]：后者绑定 [VideoBloc]，直播页用独立的
/// [LiveBloc] + [MediaPlaybackController]，仅保留播放/暂停/全屏三件事。
class const LiveScreen({
  super.key,
  final VoidCallback? onBackClick,
  final MediaPlaybackController? playbackController,

  /// 替换原生 video surface，widget 测试用它避开平台纹理。
  final Widget Function(
    BuildContext context,
    MediaPlaybackController controller,
  )?
  surfaceBuilder,
  required final String roomId,
}) extends StatefulWidget {
  @override
  State<LiveScreen> createState() => _LiveScreenState();
}

class _LiveScreenState() extends State<LiveScreen> {
  MediaPlaybackController? _playback;
  bool _fullscreen = false;
  MediaStream? _openedStream;

  /// 内嵌播放器最多占页面可用高度的比例，与视频页保持一致。
  static const double _maxPlayerHeightFactorPortrait = 0.6;
  static const double _maxPlayerHeightFactorLandscape = 0.68;

  @override
  void initState() {
    super.initState();
    _playback = widget.playbackController ?? MediaPlaybackController();
  }

  @override
  void dispose() {
    // 带着横屏设置离开会把整个应用留在横屏，离开时必须还原。
    if (_fullscreen) unawaited(_restorePortrait());
    if (widget.playbackController == null) {
      unawaited(_playback?.dispose());
    }
    super.dispose();
  }

  Future<void> _toggleFullscreen() async {
    setState(() => _fullscreen = !_fullscreen);
    if (_fullscreen) {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      await _restorePortrait();
    }
  }

  Future<void> _restorePortrait() async {
    await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  void _openStream(MediaStream stream, {String? title, String? creatorName}) {
    // 流地址对象变化才重新 open：初始加载与切清晰度都走这里；同一对象
    // 重复发射（如详情加载）不重复 open，避免打断当前播放。
    if (_openedStream == stream) return;
    _openedStream = stream;
    unawaited(
      _playback!.open(
        stream,
        videoId: widget.roomId,
        title: title,
        creatorName: creatorName,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final roomIdNum = int.tryParse(widget.roomId) ?? 0;

    return MultiBlocProvider(
      providers: getLiveBlocProviders(context, roomId: roomIdNum),
      child: Scaffold(
        backgroundColor: $styles.colors.surfaceContainerHighest,
        // 全屏播放时让出 AppBar 的竖向空间，退出全屏后恢复。
        appBar: _fullscreen
            ? null
            : AppBar(
                automaticallyImplyLeading: false,
                leading: widget.onBackClick == null
                    ? null
                    : IconButton(
                        onPressed: widget.onBackClick,
                        tooltip: l10n.back,
                        icon: const Icon(AppIcons.back, size: 18),
                      ),
                title: Text(l10n.liveScreenTitle),
              ),
        body: _LiveVisibilityReporter(
          child: BlocConsumer<LiveBloc, LiveState>(
            listener: (context, state) {
              // 流地址就绪或变化时开播放器（初始加载与切清晰度）。
              if (state.mediaStream != null) {
                _openStream(
                  state.mediaStream!,
                  title: state.roomDetail?.title,
                  creatorName: state.roomDetail?.anchorName,
                );
              }
            },
            builder: (context, state) {
              // 详情加载失败 → 整页换错误态（无房间信息可显示）。
              if (state.roomError != null) {
                return _ErrorView(
                  l10n: l10n,
                  onRetry: () => context.read<LiveBloc>().add(
                    LoadLiveRoomDetail(roomIdNum),
                  ),
                );
              }

              // 详情加载中（尚未成功）。
              if (state.isLoading && state.roomDetail == null) {
                return _ScrollableStatus(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      CircularProgressIndicator(
                        color: $styles.colors.accentFill,
                      ),
                      const Gap(8),
                      Text(l10n.liveRoomLoading, style: $styles.text.body),
                    ],
                  ),
                );
              }

              final detail = state.roomDetail;
              final stream = state.mediaStream;
              final streamError = state.streamError;

              final player = _PlayerArea(
                controller: _playback!,
                stream: stream,
                streamError: streamError,
                roomId: roomIdNum,
                fullscreen: _fullscreen,
                surfaceBuilder: widget.surfaceBuilder,
                onToggleFullscreen: _toggleFullscreen,
                onRetry: () =>
                    context.read<LiveBloc>().add(LoadLiveStream(roomIdNum)),
              );

              // 全屏：播放器独占整屏，房间信息留在内嵌布局里。
              if (_fullscreen) {
                return ColoredBox(
                  color: $styles.colors.scrim,
                  child: Center(child: player),
                );
              }

              return LayoutBuilder(
                builder: (context, constraints) {
                  // 1280 宽下 16:9 画面高 720，会把房间标题/主播/在线人数
                  // 全部推到折叠线以下。与视频页一致地限制播放器高度，
                  // 让首屏同时看到画面和房间身份（#891）。
                  final isLandscape =
                      constraints.maxWidth > constraints.maxHeight;
                  final maxPlayerHeight =
                      constraints.maxHeight *
                      (isLandscape
                          ? _maxPlayerHeightFactorLandscape
                          : _maxPlayerHeightFactorPortrait);
                  return CustomScrollView(
                    slivers: [
                      // 播放器区域。流地址失败只影响播放器，房间信息仍显示。
                      SliverToBoxAdapter(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxHeight: maxPlayerHeight,
                          ),
                          // 高度受限时给画面松宽度，让 16:9 通过缩小宽度保持
                          // 比例并水平居中；直接塞进 sliver 的紧宽度会把画面
                          // 压扁成视口宽 × 高度上限。
                          child: Align(
                            alignment: Alignment.center,
                            heightFactor: 1,
                            child: player,
                          ),
                        ),
                      ),
                      // 房间信息头。
                      if (detail != null)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.all($styles.insets.lg),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // 标题。
                                Text(
                                  detail.title,
                                  style: $styles.text.h3,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const Gap(8),
                                // 主播名 + 直播状态。
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        detail.anchorName,
                                        style: $styles.text.body,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                    const Gap(8),
                                    // 后台刷新后主播可能已下播，徽标随详情切换。
                                    _LiveBadge(isLive: detail.isLive),
                                  ],
                                ),
                                const Gap(8),
                                // 在线人数。
                                Row(
                                  children: [
                                    const Icon(AppIcons.viewers, size: 16),
                                    const Gap(4),
                                    Flexible(
                                      child: Text(
                                        '${VideoCard.formatViewCount(detail.online, l10n)} '
                                        '${l10n.liveViewers}',
                                        style: $styles.text.bodySmall,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                                // 分区。
                                if (detail.areaName != null)
                                  Padding(
                                    padding: const EdgeInsets.only(top: 4),
                                    child: Text(
                                      detail.areaName!,
                                      style: $styles.text.bodySmall,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

/// 把页面可见性转发给 [LiveBloc]，让它停掉/恢复房间详情的后台轮询。
///
/// 直播页是根级推入路由，被其他路由盖住时 State 仍挂载。`TickerMode` 是
/// 仓库里判断「页面是否可见」的权威信号（见 feed 的 `_RefreshOnVisible`），
/// 再叠加应用前后台状态覆盖切后台的场景。
class const _LiveVisibilityReporter({required final Widget child})
    extends StatefulWidget {
  @override
  State<_LiveVisibilityReporter> createState() =>
      _LiveVisibilityReporterState();
}

class _LiveVisibilityReporterState()
    extends State<_LiveVisibilityReporter>
    with WidgetsBindingObserver {
  bool _tickerEnabled = true;
  bool _appActive = true;
  bool? _reported;

  @override
  void initState() {
    super.initState();
    // 页面可能在应用已进入非 resumed 状态后才挂载（例如从任务切换器回来
    // 前推入路由）；不读当前状态会让轮询在后台启动。
    _appActive = _isForeground(
      WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed,
    );
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _tickerEnabled = TickerMode.valuesOf(context).enabled;
    _report();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final active = _isForeground(state);
    if (active == _appActive) return;
    _appActive = active;
    _report();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _report() {
    final visible = _tickerEnabled && _appActive;
    if (visible == _reported) return;
    _reported = visible;
    context.read<LiveBloc>().add(SetLiveVisibility(visible));
  }

  /// 只有 `resumed` 与 `inactive` 仍可能产生用户可见的帧：桌面端窗口失焦
  /// 会进入 `inactive`，此时画面仍可见，不能因此停掉轮询。
  static bool _isForeground(AppLifecycleState state) => switch (state) {
    AppLifecycleState.resumed || AppLifecycleState.inactive => true,
    AppLifecycleState.hidden ||
    AppLifecycleState.paused ||
    AppLifecycleState.detached => false,
  };

  @override
  Widget build(BuildContext context) => widget.child;
}

/// 直播状态徽标：在播显示「直播中」，刷新到已下播后显示「直播已结束」。
class const _LiveBadge({required final bool isLive}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: $styles.colors.onSurfaceVariant.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 6,
            height: 6,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: isLive
                    ? $styles.colors.accentFill
                    : $styles.colors.onSurfaceVariant,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const Gap(4),
          Text(
            isLive ? l10n.liveNow : l10n.liveRoomEnded,
            style: $styles.text.bodySmall,
          ),
        ],
      ),
    );
  }
}

/// 播放器区域：Video widget + 简单控制条（播放/暂停 + 画质 + 全屏）。
///
/// 直播不渲染进度条、弹幕、倍速——直播无续播语义。
class const _PlayerArea({
  required final MediaPlaybackController controller,
  required final MediaStream? stream,
  required final String? streamError,
  required final int roomId,
  required final bool fullscreen,
  final Widget Function(
    BuildContext context,
    MediaPlaybackController controller,
  )?
  surfaceBuilder,
  required final VoidCallback onToggleFullscreen,
  required final VoidCallback onRetry,
}) extends StatefulWidget {
  @override
  State<_PlayerArea> createState() => _PlayerAreaState();
}

class _PlayerAreaState() extends State<_PlayerArea> {
  bool _controlsVisible = true;
  Timer? _autoHideControls;

  /// 播放器实时状态快照。控制条的图标与点击行为都读它：只读一次
  /// `controller.state` 会让按钮停留在初始值（所有状态都由播放器错误
  /// 或用户交互异步驱动，不在 widget 重建时更新）。
  late PlaybackState _state = widget.controller.state;
  StreamSubscription<(bool, MediaPlaybackException?)>? _stateSubscription;

  /// 直播流解出的画面比例；未知时按 16:9 布局。
  double? _videoAspectRatio;
  StreamSubscription<double?>? _aspectRatioSubscription;

  double get _aspectRatio => _videoAspectRatio ?? 16 / 9;

  @override
  void initState() {
    super.initState();
    _controlsVisible = true;
    _listenToPlayback();
    _watchAspectRatio();
    // 全屏挂载时（进入全屏会重建本 State）也要排自动收起。
    _scheduleAutoHide();
  }

  /// 只消费播放开关与错误态；位置 tick 等无关字段变化不应重建直播播放区。
  void _listenToPlayback() {
    _stateSubscription = widget.controller.states
        .select((state) => (state.isPlaying, state.error))
        .listen((_) {
          if (!mounted) return;
          setState(() => _state = widget.controller.state);
        });
  }

  /// 跟随直播流解出的画面比例：容器与弹幕层都按它收缩，避免在黑边上绘制。
  void _watchAspectRatio() {
    _aspectRatioSubscription ??= widget.controller.videoAspectRatios.listen((
      ratio,
    ) {
      if (!mounted || ratio == null || ratio == _videoAspectRatio) return;
      setState(() => _videoAspectRatio = ratio);
    });
  }

  @override
  void didUpdateWidget(covariant _PlayerArea oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      _stateSubscription?.cancel();
      _state = widget.controller.state;
      _listenToPlayback();
      _aspectRatioSubscription?.cancel();
      _aspectRatioSubscription = null;
      _videoAspectRatio = null;
      _watchAspectRatio();
    }
    if (oldWidget.fullscreen == widget.fullscreen) return;
    // 进入全屏先让控制条可见，3 秒后自动收起；退出全屏保持常显。
    _controlsVisible = true;
    _scheduleAutoHide();
  }

  @override
  void dispose() {
    _autoHideControls?.cancel();
    _stateSubscription?.cancel();
    _aspectRatioSubscription?.cancel();
    super.dispose();
  }

  void _scheduleAutoHide() {
    _autoHideControls?.cancel();
    if (!widget.fullscreen || !_controlsVisible) return;
    _autoHideControls = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      setState(() => _controlsVisible = false);
    });
  }

  void _toggleControls() {
    setState(() => _controlsVisible = !_controlsVisible);
    // 内嵌时控制条常显，单击只切换显隐；只有全屏才自动收起。
    _scheduleAutoHide();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final stream = widget.stream;

    // 流地址错误 → 播放器区域显示错误态 + 重试。
    if (widget.streamError != null) {
      return AspectRatio(
        aspectRatio: _aspectRatio,
        child: Container(
          color: $styles.colors.surfaceContainerHighest,
          child: _ScrollableStatus(
            padding: EdgeInsets.zero,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  AppIcons.error,
                  size: 32,
                  color: $styles.colors.onSurfaceVariant,
                ),
                const Gap(8),
                Text(l10n.liveStreamError, style: $styles.text.body),
                const Gap(12),
                FilledButton(
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    widget.onRetry();
                  },
                  child: Text(l10n.retry),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // 流地址尚未就绪 → 加载态。
    if (stream == null) {
      return AspectRatio(
        aspectRatio: _aspectRatio,
        child: Container(
          color: $styles.colors.surfaceContainerHighest,
          child: const _ScrollableStatus(
            padding: EdgeInsets.zero,
            child: CircularProgressIndicator(),
          ),
        ),
      );
    }

    // 流地址就绪 → Video widget + 控制条。
    final controller = widget.controller;
    final playbackError = _state.error;

    final Widget surface =
        widget.surfaceBuilder?.call(context, controller) ??
        buildLiveVideoSurface(controller.videoController);

    // 播放器报错（地址失效、解码失败等）也必须可见：直播没有进度条，
    // 静默的黑屏等于「点了没反应」。
    final Widget? playbackErrorOverlay = playbackError == null
        ? null
        : Positioned.fill(
            child: LivePlaybackErrorOverlay(
              category: playbackError.category,
              onRetry: widget.onRetry,
            ),
          );

    return AspectRatio(
      key: const ValueKey('livePlayer'),
      aspectRatio: _aspectRatio,
      child: GestureDetector(
        onTap: _toggleControls,
        child: Stack(
          children: [
            Semantics(
              button: true,
              label: l10n.togglePlayerControls,
              onTap: _toggleControls,
              child: Container(color: $styles.colors.scrim, child: surface),
            ),
            // 播放器错误覆盖层：优先于弹幕与控制条显示。
            ?playbackErrorOverlay,
            // 直播弹幕浮层。
            if (widget.roomId > 0)
              LiveDanmakuOverlay(
                controller: controller,
                roomId: widget.roomId,
                aspectRatio: _aspectRatio,
              ),
            // 控制条：内嵌时常显，全屏时单击唤出 / 自动收起。
            if (_controlsVisible)
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: $styles.colors.scrim.withValues(alpha: 0.54),
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [
                        $styles.colors.scrim.withValues(alpha: 0.87),
                        Colors.transparent,
                      ],
                    ),
                  ),
                  child: Wrap(
                    key: const ValueKey('liveControlBar'),
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      // 播放 / 暂停。
                      IconButton(
                        tooltip: _state.isPlaying ? l10n.pause : l10n.play,
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          unawaited(
                            _state.isPlaying
                                ? controller.pause()
                                : controller.play(),
                          );
                        },
                        icon: Icon(
                          _state.isPlaying ? AppIcons.pause : AppIcons.play,
                          color: $styles.colors.onScrim,
                        ),
                      ),
                      // 画质切换。
                      LiveQualityChip(stream: stream, roomId: widget.roomId),
                      // 全屏切换。
                      IconButton(
                        tooltip: l10n.fullscreenToggle,
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          widget.onToggleFullscreen();
                        },
                        icon: Icon(
                          widget.fullscreen
                              ? AppIcons.fullscreenExit
                              : AppIcons.fullscreen,
                          color: $styles.colors.onScrim,
                        ),
                      ),
                      // 弹幕设置。
                      IconButton(
                        tooltip: l10n.danmakuSettingsTitle,
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const DanmakuSettingsScreen(),
                            ),
                          );
                        },
                        icon: Icon(
                          AppIcons.comment,
                          color: $styles.colors.onScrim,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 状态容器：内容不足一屏时居中，矮视口下可滚动查看。
class const _ScrollableStatus({
  required final Widget child,
  final EdgeInsetsGeometry? padding,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => SingleChildScrollView(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: constraints.maxHeight.isFinite ? constraints.maxHeight : 0,
        ),
        child: Center(
          child: Padding(
            padding: padding ?? EdgeInsets.all($styles.insets.lg),
            child: child,
          ),
        ),
      ),
    ),
  );
}

/// 整页错误态：详情加载失败时显示。
///
/// 原始异常不上屏（可能带签名参数），只显示本地化分类与重试。
class const _ErrorView({
  required final AppLocalizations l10n,
  required final VoidCallback onRetry,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return _ScrollableStatus(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            AppIcons.cloudOff,
            size: 48,
            color: $styles.colors.onSurfaceVariant,
          ),
          const Gap(16),
          Text(l10n.liveRoomError, style: $styles.text.h3),
          const Gap(16),
          FilledButton(
            onPressed: () {
              HapticFeedback.lightImpact();
              onRetry();
            },
            child: Text(l10n.retry),
          ),
        ],
      ),
    );
  }
}
