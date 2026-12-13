part of '../video_player.dart';

/// 播放器操作栏。
///
/// 内嵌模式下放在视频画面下方，避免控制项遮挡视频；全屏模式下仍作为
/// 可自动隐藏的浮层显示，因为全屏播放器没有可供控制栏占用的额外布局空间。
class const _PlayerControlBar({
  required final MediaPlaybackController controller,
  required final MediaStream stream,
  required final bool fullscreen,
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
      return Container(
        color: $styles.colors.surface,
        padding: EdgeInsets.symmetric(
          horizontal: $styles.insets.sm,
          vertical: $styles.insets.xs,
        ),
        child: _PlaybackProgressBar(controller: controller),
      );
    }

    final l10n = AppLocalizations.of(context);
    final items = <Widget>[
      SleepTimerChip(controller: controller, onExit: onExit),
      QualityPickerChip(controller: controller, stream: stream),
      PlaybackSpeedChip(controller: controller),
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

/// 内嵌播放器画面下方的次要控制行：定时 / 画质 / 倍速 / 全屏。
///
/// 排在主传输控制之后，并从左侧起排：主操作离画面最近，次要操作在下方，
/// 两行不会各自贴一侧、在中间留下大片空洞（#737）。
class const _SecondaryControlsRow({
  required final MediaPlaybackController controller,
  required final MediaStream stream,
  required final VoidCallback? onToggleFullscreen,
  final VoidCallback? onExit,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      color: $styles.colors.surface,
      padding: EdgeInsets.symmetric(
        horizontal: $styles.insets.sm,
        vertical: $styles.insets.xs,
      ),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            SleepTimerChip(controller: controller, onExit: onExit),
            QualityPickerChip(controller: controller, stream: stream),
            PlaybackSpeedChip(controller: controller),
            _FullscreenButton(fullscreen: false, onPressed: onToggleFullscreen),
          ],
        ),
      ),
    );
  }
}
