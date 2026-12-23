part of '../video_player.dart';

/// 控制行的统一底色与内边距。
///
/// 内嵌播放器的控制行都由本组件包一层：宽度由 [_EmbeddedPlayerLayout]
/// 收窄到画面宽度，底色铺满这一行，不会在画面外留出裸露的背景。
class const _ControlsSurface({required final Widget child})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      color: $styles.colors.surface,
      padding: EdgeInsets.symmetric(
        horizontal: $styles.insets.sm,
        vertical: $styles.insets.xs,
      ),
      child: child,
    );
  }
}

/// 播放器操作栏。
///
/// 内嵌模式下放在视频画面下方，避免控制项遮挡视频；全屏模式下仍作为
/// 可自动隐藏的浮层显示，因为全屏播放器没有可供控制栏占用的额外布局空间。
class const _PlayerControlBar({
  required final MediaPlaybackController controller,
  required final MediaStream stream,
  required final bool fullscreen,
  final int? pageIndex,
  final String? routeVideoId,
  required final VoidCallback? onToggleFullscreen,
  final VoidCallback? onMinimize,
  final VoidCallback? onExit,

  /// 内嵌模式下是否给进度条留一行。窗口矮到放不下「画面 + 两行控制」时由
  /// 调用方关掉，优先保住画面。
  final bool showProgressBar = true,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    // 内嵌播放器没有浮层控制区可挂进度条，所以进度条单独占一行（#665）。
    // 按钮不在这里：它们排在画面下方，与进度条分开（#737）。
    if (!fullscreen) {
      if (!showProgressBar) return const SizedBox.shrink();
      return _ControlsSurface(
        child: _PlaybackProgressBar(controller: controller),
      );
    }

    final l10n = AppLocalizations.of(context);
    final items = <Widget>[
      SleepTimerChip(controller: controller, onExit: onExit),
      QualityPickerChip(
        controller: controller,
        stream: stream,
        pageIndex: pageIndex,
        routeVideoId: routeVideoId,
      ),
      PlaybackSpeedChip(controller: controller),
      _DanmakuSettingsButton(),
      _FullscreenButton(fullscreen: fullscreen, onPressed: onToggleFullscreen),
      if (onMinimize != null)
        _OverlayIconButton(
          icon: AppIcons.pictureInPicture,
          tooltip: l10n?.minimize ?? 'Minimize',
          onPressed: () {
            HapticFeedback.lightImpact();
            onMinimize!();
          },
        ),
    ];
    return Wrap(
      key: const ValueKey('fullscreenControlBar'),
      alignment: WrapAlignment.end,
      spacing: 6,
      runSpacing: 6,
      children: items,
    );
  }
}

/// 内嵌播放器的次要控制：定时 / 画质 / 倍速 / 全屏。
///
/// 只负责这一组按钮本身，行底色与内边距由 [_ControlsSurface] 提供，这样同一组
/// 按钮既能单独占一行（窄画面），也能并到传输控制右侧（宽画面）。
class const _SecondaryControls({
  required final MediaPlaybackController controller,
  required final MediaStream stream,
  required final VoidCallback? onToggleFullscreen,
  final VoidCallback? onExit,
  final int? pageIndex,
  final String? routeVideoId,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        SleepTimerChip(controller: controller, onExit: onExit),
        QualityPickerChip(
          controller: controller,
          stream: stream,
          pageIndex: pageIndex,
          routeVideoId: routeVideoId,
        ),
        PlaybackSpeedChip(controller: controller),
        _DanmakuSettingsButton(),
        _FullscreenButton(fullscreen: false, onPressed: onToggleFullscreen),
      ],
    );
  }
}

/// 内嵌播放器画面下方的次要控制行：定时 / 画质 / 倍速 / 全屏。
///
/// 画面窄到放不下合并行时退回独立一行，并从左侧起排：主操作离画面最近，
/// 次要操作在下方，两行不会各自贴一侧、在中间留下大片空洞（#737）。
class const _SecondaryControlsRow({
  required final MediaPlaybackController controller,
  required final MediaStream stream,
  required final VoidCallback? onToggleFullscreen,
  final VoidCallback? onExit,
  final int? pageIndex,
  final String? routeVideoId,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return _ControlsSurface(
      child: Align(
        alignment: Alignment.centerLeft,
        child: _SecondaryControls(
          controller: controller,
          stream: stream,
          onToggleFullscreen: onToggleFullscreen,
          onExit: onExit,
          pageIndex: pageIndex,
          routeVideoId: routeVideoId,
        ),
      ),
    );
  }
}

/// 传输控制与次要控制合并成的一行。
///
/// 两行拆开时各自只用掉半行宽度，右侧空出 40%–55%；合并后传输控制贴左、
/// 次要控制贴右，省下的一行高度直接还给画面（#1144）。画面窄到放不下合并
/// 行时由调用方退回 [_TransportControls] + [_SecondaryControlsRow] 两行。
class const _CombinedControlsRow({
  required final MediaPlaybackController controller,
  required final MediaStream stream,
  required final VoidCallback? onToggleFullscreen,
  final VoidCallback? onExit,
  final int unavailableCount = 0,
  final int? pageIndex,
  final String? routeVideoId,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return _ControlsSurface(
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 6,
        runSpacing: 4,
        children: [
          _TransportControls(
            controller: controller,
            unavailableCount: unavailableCount,
          ),
          _SecondaryControls(
            controller: controller,
            stream: stream,
            onToggleFullscreen: onToggleFullscreen,
            onExit: onExit,
            pageIndex: pageIndex,
            routeVideoId: routeVideoId,
          ),
        ],
      ),
    );
  }
}

/// 打开播放器内弹幕设置面板。
///
/// 弹幕偏好属于播放体验，完整配置只从播放器进入；内嵌控制行与全屏控制条
/// 放同一个按钮，视频与直播共用同一套面板。
class const _DanmakuSettingsButton() extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _OverlayIconButton(
      icon: AppIcons.danmakuOn,
      tooltip: l10n?.danmakuSettingsTitle ?? 'Danmaku settings',
      onPressed: () {
        HapticFeedback.lightImpact();
        unawaited(showDanmakuSettingsSheet(context));
      },
    );
  }
}
