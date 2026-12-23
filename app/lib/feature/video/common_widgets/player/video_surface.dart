part of '../video_player.dart';

/// 默认画面：关闭 media_kit 内置控制层。
///
/// media_kit 的控制层自带单击、双击、滑动与长按手势，会与外层
/// [PlayerGestureLayer] 争抢手势竞技场，并多出一条进度条。应用只保留
/// 自己的控制层与手势，这里显式传入 [NoVideoControls]。
///
/// 画面按 contain 铺满容器：容器比例已跟随视频尺寸，这里显式声明避免库的
/// 默认行为与容器比例打架。
Video buildMediaKitVideoSurface(VideoController controller) => Video(
  controller: controller,
  controls: NoVideoControls,
  fit: BoxFit.contain,
);

/// 持有播放器并驱动单条媒体打开。
///
/// 独立为 [StatefulWidget] 是为了让 `open` 只在 [MediaStream] 变化时触发，
/// 而不是随父级 [BlocSelector] 的每次重建重放。
class const _VideoSurface({
  super.key,
  required final MediaPlaybackController controller,
  required final MediaStream stream,

  /// 1 起算的分 P 序号；换画质重新解析地址时带上，避免跳回第一分 P。
  final int? pageIndex,

  /// 路由打开的那条视频 id；分 P 只属于它。
  final String? routeVideoId,
  final String? videoId,
  final String? title,
  final String? creatorName,
  final String? thumbnailUrl,
  required final bool fullscreen,
  required final bool controlsVisible,
  required final Duration keyboardSeekStep,
  required final Duration keyboardSeekStepWithShift,
  required final VoidCallback? onToggleFullscreen,
  required final VoidCallback? onMinimize,
  final VoidCallback? onExit,
  required final VoidCallback onTapSurface,

  /// 竖屏 / 方形内嵌播放时的单击处理：控制栏收起时只唤出控制栏，已展开
  /// 时才切换播放暂停。为 null 时退回内嵌默认的播放暂停（#932）。
  final VoidCallback? onEmbeddedTap,

  /// 重新解析播放地址。
  ///
  /// 授权类失败（签名过期、token 被拒）重开同一地址不可能成功，必须让
  /// 源重新签发地址；其他类别才走重开当前地址。
  final VoidCallback? onRetry,
  required final Widget Function(MediaPlaybackController controller)?
  surfaceBuilder,
  final VideoQueueResult? queue,

  /// 队列已交给播放层打开时回调一次（用于启动渐进式预取）。
  final VoidCallback? onQueueOpened,
  // 画面在容器内 contain 后的宽高比；弹幕浮层据此收缩到画面矩形。
  required final double aspectRatio,
}) extends StatefulWidget {
  @override
  State<_VideoSurface> createState() => _VideoSurfaceState();
}

class _VideoSurfaceState() extends State<_VideoSurface> {
  StreamSubscription<(MediaPlaybackException?, bool, int, int)>? _subscription;
  PlaybackState? _playbackState;
  GestureSettings _gestureSettings = const GestureSettings();

  /// 队列是否已经交给播放层打开过。
  ///
  /// 预取完成后页面会带着更完整的队列结果重建本组件；已打开过就不再重开，
  /// 否则 openQueueItems 会清空进度与当前索引。
  bool _queueOpened = false;
  late final BoostRateController _boost;
  late final BrightnessService _brightnessService;

  /// 全屏左上角页面级返回按钮占用的横向空间（48dp 按钮 + 8dp 间距）。
  static const double _fullscreenLeadingReserve = 56;

  /// 已经自动重新解析过地址的那条流。
  ///
  /// 授权失败后重开同一地址必然再失败，只能让源重新签发；每条流最多自动
  /// 解析一次，避免源持续返回被拒地址时无限重试。
  MediaStream? _autoReResolvedFor;

  /// 队列模式下已经自动重新解析过的条目 id。
  ///
  /// 与单条模式的 [_autoReResolvedFor] 同理：同一条目最多自动解析一次，
  /// 源持续返回被拒地址时停下来交给用户手动 Retry。
  final Set<String> _autoReResolvedQueueItems = {};

  /// 当前播放的队列条目；无队列或下标越界时为 null。
  PlaybackQueueItem? _currentQueueItem() {
    final controller = widget.controller;
    final items = controller.queueItems;
    final index = controller.state.currentIndex;
    if (index < 0 || index >= items.length) return null;
    return items[index];
  }

  /// 队列条目的稳定键：优先用控制器分配的 id，兼容没有 id 的旧条目。
  String _queueItemKey(PlaybackQueueItem item) => item.id ?? item.videoId ?? '';

  /// 播放器当前是否由队列驱动：路由带来的队列，或单条播放后追加出来的队列。
  ///
  /// 追加出来的队列没有 [VideoQueueResult]，但播放器里已经是多条；重试与地址
  /// 刷新若按单条处理，会连带把追加的条目一起换掉。
  bool get _queuePlayback =>
      widget.queue != null || widget.controller.isQueueActive;

  /// 授权失败（签名过期、token 被拒）自动让源重新解析一次播放地址。
  ///
  /// 重开同一地址只会拿到同一个拒绝结果，所以这里不复用播放器的自动重试；
  /// 新地址到达后由本组件原地替换条目。单条模式与队列模式各限一次，源持续
  /// 返回被拒地址时停下来交给用户。
  void _maybeReResolveExpiredStream() {
    final controller = widget.controller;
    final error = controller.state.error;
    if (error == null) return;
    if (!controller.playbackRetryPolicy.shouldReResolve(error)) return;
    if (_queuePlayback) {
      // 队列模式下不退回单条回调：那条路径会按单条 open 重开，把追加的条目
      // 一起换掉。没有可解析的当前条目时与路由队列一致，交给用户重试。
      final item = _currentQueueItem();
      if (item == null || item.videoId == null) return;
      if (!_autoReResolvedQueueItems.add(_queueItemKey(item))) return;
      unawaited(_reResolveQueueItem(item));
      return;
    }
    final onRetry = widget.onRetry;
    if (onRetry == null) return;
    if (identical(_autoReResolvedFor, widget.stream)) return;
    _autoReResolvedFor = widget.stream;
    onRetry();
  }

  /// 队列模式下按当前条目重新解析地址并原地替换。
  ///
  /// 解析期间队列可能已经切走，所以按控制器分配的稳定条目 id 找回目标：
  /// 同一条视频可能在队列里出现多次，按 videoId 会改到第一次出现的那条。
  Future<void> _reResolveQueueItem(PlaybackQueueItem item) async {
    final videoId = item.videoId;
    if (videoId == null) return;
    final VideoDetailRepository repository;
    try {
      repository = context.read<VideoDetailRepository>();
    } on Object {
      return;
    }
    final result = await repository.getMediaStream(
      videoId,
      pageIndex: _pageIndexForQueueItem(item),
    );
    if (!mounted) return;
    if (result case Success(:final success)) {
      final controller = widget.controller;
      final index = controller.queueItems.indexWhere(
        (candidate) => candidate.id != null
            ? candidate.id == item.id
            : identical(candidate, item),
      );
      if (index >= 0) {
        await controller.replaceQueueItemStream(
          index,
          success,
          itemId: item.id,
          expectedStreamUrl: item.stream.videoUrl,
        );
      }
    }
  }

  /// 播放器错误页的 Retry：授权类失败重新解析地址，其余重开当前地址。
  void _retryPlayback() {
    final controller = widget.controller;
    final error = controller.state.error;
    if (_queuePlayback) {
      if (error != null &&
          controller.playbackRetryPolicy.shouldReResolve(error)) {
        final item = _currentQueueItem();
        if (item != null && item.videoId != null) {
          _autoReResolvedQueueItems.add(_queueItemKey(item));
          unawaited(_reResolveQueueItem(item));
          return;
        }
      }
      unawaited(controller.retry(controller.currentStream ?? widget.stream));
      return;
    }
    final onRetry = widget.onRetry;
    if (error != null &&
        onRetry != null &&
        controller.playbackRetryPolicy.shouldReResolve(error)) {
      onRetry();
      return;
    }
    unawaited(controller.retry(controller.currentStream ?? widget.stream));
  }

  @override
  void initState() {
    super.initState();
    _boost = BoostRateController(widget.controller);
    _brightnessService = BrightnessService();
    _playbackState = widget.controller.state;
    // 只消费错误态与队列位置；位置 tick 等无关字段变化不应重建整个画面 Stack。
    _subscription = widget.controller.states
        .select(
          (state) => (
            state.error,
            state.isRetrying,
            state.queueLength,
            state.currentIndex,
          ),
        )
        .listen((_) {
          if (!mounted) return;
          setState(() => _playbackState = widget.controller.state);
          _maybeReResolveExpiredStream();
        });
    // 有队列时只开队列：先按单条 open 再被队列覆盖会让画面白闪一次，也会
    // 让首条进历史/进队列两次。
    unawaited(_startPlayback());
    _loadGestureSettings();
  }

  /// 打开起播来源，并在队列真正提交后再启动预取。
  ///
  /// 预取必须等 [MediaPlaybackController.openQueueItems] 完成：初次打开还没
  /// 提交时追加的条目会被这次打开覆盖，面板里留下无法播放的条目。
  Future<void> _startPlayback() async {
    final opened = await _openQueueIfNeeded();
    if (!mounted) return;
    if (opened) {
      _queueOpened = true;
      widget.onQueueOpened?.call();
    } else {
      await widget.controller.open(
        widget.stream,
        videoId: widget.videoId,
        title: widget.title,
        creatorName: widget.creatorName,
        thumbnailUrl: widget.thumbnailUrl,
      );
      if (!mounted) return;
    }
    unawaited(_restoreSavedRate());
    unawaited(_applyPreferredQuality());
  }

  /// 该队列条目的取流应带上哪个分 P。
  ///
  /// 路由的分 P 只属于路由视频自己：追加进来的队列条目是别的视频，套用它会
  /// 打开用户没有要求的内容。队列条目也没有分 P 维度，别的视频一律取默认分 P。
  int? _pageIndexForQueueItem(PlaybackQueueItem? item) {
    final routeVideoId = widget.routeVideoId ?? widget.videoId;
    return item == null || item.videoId == routeVideoId
        ? widget.pageIndex
        : null;
  }

  /// 当前播放的队列条目是否就是路由起播的那条（没有条目时视为是）。
  bool _currentQueueItemIsRouteVideo() {
    final items = widget.controller.queueItems;
    if (items.isEmpty) return true;
    final index = widget.controller.state.currentIndex;
    if (index < 0 || index >= items.length) return true;
    final id = items[index].videoId;
    return id == null || id == widget.videoId;
  }

  /// 把已解析的播放队列交给播放层，返回是否真的打开了队列。
  ///
  /// 队列只开一次：后续 [didUpdateWidget] 里标题/封面等元数据变化走
  /// `updateCurrentQueueItemMetadata`，不重新打开，否则每帧都会重建播放列表。
  Future<bool> _openQueueIfNeeded() async {
    final queue = widget.queue;
    if (queue == null || queue.items.isEmpty) return false;
    final items = [
      for (final item in queue.items)
        PlaybackQueueItem(stream: item.stream, videoId: item.videoId),
    ];
    final start = queue.startIndex.clamp(0, items.length - 1).toInt();
    await widget.controller.openQueueItems(items, index: start);
    return true;
  }

  Future<void> _loadGestureSettings() async {
    try {
      final settings = await GestureSettings.load(
        context.read<PreferencesDataSource>(),
      );
      if (!mounted) return;
      setState(() => _gestureSettings = settings);
    } on Object catch (_) {}
  }

  /// 套用上次记住的默认倍速。
  ///
  /// PreferencesDataSource 由页面级注入；单独使用本组件的 widget 测试
  /// 没有该注入，此时跳过（只影响默认倍速记忆，不影响当次播放）。
  Future<void> _restoreSavedRate() async {
    try {
      final result = await context.read<PreferencesDataSource>().get(
        PreferencesKey.playbackRate,
      );
      if (!mounted) return;
      switch (result) {
        case Success(:final success):
          if (success != 1.0) {
            unawaited(widget.controller.setRate(success));
          }
        case Error():
          break;
      }
    } catch (_) {}
  }

  /// 套用上次记住的默认画质。
  ///
  /// 整档记忆：先读源侧清晰度 id 精确匹配，id 缺失或源里已不存在该档时退回
  /// 记住的高度。当前流已是目标档时什么也不做，不重复解析。
  /// 无 PreferencesDataSource / VideoDetailRepository 注入时跳过。
  ///
  /// 队列播放时只替换当前条目的地址（[MediaPlaybackController.replaceQueueItemStream]），
  /// 不能用单条 `open`：那会清空队列、把整队重置成一条。
  Future<void> _applyPreferredQuality() async {
    try {
      final preferences = context.read<PreferencesDataSource>();
      int? preferredHeight;
      int? preferredStreamId;
      final heightResult = await preferences.get(
        PreferencesKey.preferredQualityHeight,
      );
      if (!mounted) return;
      switch (heightResult) {
        case Success(:final success):
          preferredHeight = success;
        case Error():
          break;
      }
      final streamIdResult = await preferences.get(
        PreferencesKey.preferredQualityStreamId,
      );
      if (!mounted) return;
      switch (streamIdResult) {
        case Success(:final success):
          preferredStreamId = success;
        case Error():
          break;
      }
      if (preferredHeight == null && preferredStreamId == null) return;

      final controller = widget.controller;
      final queueActive =
          widget.queue != null && controller.state.queueLength > 0;
      final queueIndex = controller.state.currentIndex;
      final queueItems = controller.queueItems;
      final queueItem =
          queueActive && queueIndex >= 0 && queueIndex < queueItems.length
          ? queueItems[queueIndex]
          : null;
      final currentStream =
          queueItem?.stream ?? controller.currentStream ?? widget.stream;

      // 当前已在目标档：id 相同即同一档，缺 id 时退回按高度比。
      if (preferredStreamId != null &&
          currentStream.streamId == preferredStreamId) {
        return;
      }
      if (preferredStreamId == null &&
          preferredHeight == currentStream.height) {
        return;
      }
      final videoId =
          queueItem?.videoId ??
          context.read<VideoBloc>().state.videoDetail?.video.id;
      if (videoId == null) return;
      final repository = context.read<VideoDetailRepository>();
      unawaited(
        _resolvePreferredQuality(
          repository: repository,
          videoId: videoId,
          preferHeight: preferredHeight,
          preferStreamId: preferredStreamId,
          queueItem: queueItem,
        ),
      );
    } catch (_) {}
  }

  /// 解析记住的画质并接到当前会话上。
  ///
  /// 队列模式按条目 id 找回当前条目再原地替换，避免解析期间队列切走时改错条目。
  Future<void> _resolvePreferredQuality({
    required VideoDetailRepository repository,
    required String videoId,
    required int? preferHeight,
    required int? preferStreamId,
    required PlaybackQueueItem? queueItem,
  }) async {
    final result = await repository.getMediaStream(
      videoId,
      preferHeight: preferHeight,
      preferStreamId: preferStreamId,
      pageIndex: _pageIndexForQueueItem(queueItem),
    );
    if (!mounted) return;
    switch (result) {
      case Success(:final success):
        final controller = widget.controller;
        if (queueItem != null) {
          final index = controller.queueItems.indexWhere(
            (candidate) => candidate.id != null
                ? candidate.id == queueItem.id
                : identical(candidate, queueItem),
          );
          if (index >= 0) {
            await controller.replaceQueueItemStream(
              index,
              success,
              itemId: queueItem.id,
              expectedStreamUrl: queueItem.stream.videoUrl,
            );
          }
          return;
        }
        controller.restorePositionSeconds = controller.state.position.inSeconds;
        await controller.open(
          success,
          videoId: widget.videoId,
          title: widget.title,
          creatorName: widget.creatorName,
          thumbnailUrl: widget.thumbnailUrl,
        );
        if (!mounted) return;
        context.read<VideoBloc>().add(MediaStreamChanged(success));
      case Error():
        break;
    }
  }

  @override
  void didUpdateWidget(covariant _VideoSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 队列后带到（页面异步解析完成后才传下来）：补开一次并结束，不先按单条
    // open。已是同一队列则不重开：openQueueItems 会清空进度与当前索引。
    if (widget.queue != null &&
        !identical(widget.queue, oldWidget.queue) &&
        !_queueOpened) {
      if (widget.queue!.items.isNotEmpty) {
        unawaited(
          _openQueueIfNeeded().then((opened) {
            if (!mounted || !opened) return;
            _queueOpened = true;
            widget.onQueueOpened?.call();
          }),
        );
        return;
      }
    }
    if (widget.stream != oldWidget.stream && widget.queue == null) {
      widget.controller.open(
        widget.stream,
        videoId: widget.videoId,
        title: widget.title,
        creatorName: widget.creatorName,
        thumbnailUrl: widget.thumbnailUrl,
      );
      return;
    }
    if (widget.videoId != oldWidget.videoId ||
        widget.title != oldWidget.title ||
        widget.creatorName != oldWidget.creatorName ||
        widget.thumbnailUrl != oldWidget.thumbnailUrl) {
      // 这份元数据属于路由起播的那条视频。队列已经切到下一条时套上去会把
      // 当前条目的 id 改成起播视频，之后保存的进度就记到别人名下。
      if (_currentQueueItemIsRouteVideo()) {
        widget.controller.updateCurrentQueueItemMetadata(
          videoId: widget.videoId,
          title: widget.title,
          creatorName: widget.creatorName,
          thumbnailUrl: widget.thumbnailUrl,
        );
      }
    }
  }

  @override
  void dispose() {
    _boost.dispose();
    _subscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = _playbackState;
    final hasError = state != null && state.error != null;
    final mediaPadding = MediaQuery.paddingOf(context);
    final l10n = AppLocalizations.of(context);
    final videoId = context.select<VideoBloc, String?>(
      (bloc) => bloc.state.videoDetail?.video.id,
    );
    final gestureLayer = PlayerGestureLayer(
      controller: widget.controller,
      brightnessService: _brightnessService,
      boost: _boost,
      seekEnabled: _gestureSettings.seekEnabled,
      volumeEnabled: _gestureSettings.volumeEnabled,
      brightnessEnabled: _gestureSettings.brightnessEnabled,
      boostEnabled: _gestureSettings.boostEnabled,
      // 全屏单击唤出 / 收起控制层；内嵌单击切换播放暂停，触屏与
      // 只用鼠标的用户不必依赖键盘空格（#888）。竖屏 / 方形内嵌的
      // 浮层收起时，第一次单击只唤出控制栏（#932）。
      onTap: widget.fullscreen
          ? widget.onTapSurface
          : widget.onEmbeddedTap ??
                () => unawaited(widget.controller.playOrPause()),
      onDoubleTapScreen: widget.onToggleFullscreen,
      child: PlayerKeyboardShortcuts(
        controller: widget.controller,
        fullscreen: widget.fullscreen,
        seekStep: widget.keyboardSeekStep,
        seekStepWithShift: widget.keyboardSeekStepWithShift,
        onToggleFullscreen: widget.onToggleFullscreen,
        child:
            widget.surfaceBuilder?.call(widget.controller) ??
            buildMediaKitVideoSurface(widget.controller.videoController),
      ),
    );
    return Stack(
      alignment: Alignment.center,
      children: [
        Positioned.fill(
          // 只有全屏单击才是「显示 / 隐藏控制栏」；内嵌单击是播放暂停，
          // 套同一个名称会把按钮说错（WCAG 2.5.3）。内嵌场景由常显的
          // 控制栏提供带名称的播放 / 进度按钮（#1173）。
          child: widget.fullscreen
              ? Semantics(
                  button: true,
                  label: l10n?.togglePlayerControls,
                  child: gestureLayer,
                )
              : gestureLayer,
        ),
        if (videoId != null)
          DanmakuOverlay(
            controller: widget.controller,
            videoId: videoId,
            pageIndex: widget.pageIndex,
            aspectRatio: widget.aspectRatio,
          ),
        if (widget.fullscreen)
          Positioned(
            top: mediaPadding.top + $styles.insets.xs,
            right: mediaPadding.right + $styles.insets.xs,
            // 自动隐藏只把控制栏收起，不卸载：卸载会重建整条控制栏，
            // 里面的倒计时状态随之丢失。用透明度而非 Visibility 保留语义树，
            // 收起时由 IgnorePointer 放行画面手势（#1173）。
            child: _OverlayVisibility(
              visible: widget.controlsVisible,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  // 左上角的返回按钮不在本组件里；给页面级返回入口留出
                  // 按钮宽度和间距，窄屏下控制栏才不会压到它上面。
                  maxWidth: math.max(
                    0.0,
                    MediaQuery.sizeOf(context).width -
                        mediaPadding.horizontal -
                        $styles.insets.xs * 2 -
                        _fullscreenLeadingReserve,
                  ),
                ),
                child: _PlayerControlBar(
                  controller: widget.controller,
                  stream: widget.stream,
                  fullscreen: true,
                  pageIndex: widget.pageIndex,
                  routeVideoId: widget.routeVideoId,
                  onToggleFullscreen: widget.onToggleFullscreen,
                  onMinimize: widget.onMinimize,
                  onExit: widget.onExit,
                ),
              ),
            ),
          ),
        // 全屏底部进度条：位置 / 可拖动进度 / 总时长。之前全屏只有右上角
        // 四个 chip，看不到播放位置也无法拖动（#890）。
        if (widget.fullscreen)
          Positioned(
            left: mediaPadding.left,
            right: mediaPadding.right,
            bottom: mediaPadding.bottom,
            child: _OverlayVisibility(
              visible: widget.controlsVisible,
              child: Container(
                color: $styles.colors.surface,
                padding: EdgeInsets.symmetric(
                  horizontal: $styles.insets.sm,
                  vertical: $styles.insets.xs,
                ),
                child: _PlaybackProgressBar(controller: widget.controller),
              ),
            ),
          ),
        ListenableBuilder(
          listenable: _boost,
          builder: (context, _) => _boost.boosted
              ? const Positioned(bottom: 16, child: _BoostBadge())
              : const SizedBox.shrink(),
        ),
        if (hasError)
          Positioned.fill(
            child: _ErrorView(
              error: state.error!,
              isRetrying: state.isRetrying,
              retryAttempt: state.retryAttempt,
              maxRetries: widget.controller.playbackRetryPolicy.maxRetries,
              guidance: _playbackGuidance(
                AppLocalizations.of(context),
                state.error!,
              ),
              onRetry: _retryPlayback,
              onSkip: _canSkip(state)
                  ? () => unawaited(widget.controller.next())
                  : null,
            ),
          ),
      ],
    );
  }

  /// 解码/DRM 失败重开同一地址不会成功，给用户可操作的下一步而不是「再试一次」。
  String? _playbackGuidance(
    AppLocalizations? l10n,
    MediaPlaybackException error,
  ) => switch (error.category) {
    PlaybackErrorCategory.decoder || PlaybackErrorCategory.drm =>
      l10n?.playbackErrorUnrecoverable ??
          "This video can't be played here. Try another one.",
    _ => null,
  };

  bool _canSkip(PlaybackState state) =>
      state.queueLength > 0 && state.currentIndex < state.queueLength - 1;
}

/// 全屏浮层的显隐封装：视觉上隐藏但保留语义树，同时放行画面手势并把
/// 隐藏的按钮移出 Tab 序列。`Visibility` 做不到保留语义，`Opacity` 又不会
/// 处理点击与焦点，所以这里三者一起用（#1173）。
class const _OverlayVisibility({
  required final bool visible,
  required final Widget child,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => IgnorePointer(
    ignoring: !visible,
    child: ExcludeFocus(
      excluding: !visible,
      child: Opacity(
        opacity: visible ? 1 : 0,
        alwaysIncludeSemantics: true,
        child: child,
      ),
    ),
  );
}
