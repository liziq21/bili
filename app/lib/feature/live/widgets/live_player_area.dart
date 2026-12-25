import 'dart:async';

import 'package:data/data.dart';
import 'package:flutter/services.dart';
import 'package:gap/gap.dart';
import 'package:media_kit_video/media_kit_video.dart' hide VideoState;
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../design/design.dart';
import '../../../domain/effective_source_capabilities.dart';
import '../../../domain/product_feature.dart';
import '../../../l10n/localization_file/app_localizations.dart';
import '../../../main.dart';
import '../../../player/danmaku/danmaku_settings_sheet.dart';
import '../../../player/media_playback_controller.dart';
import '../../../player/playback_error.dart';
import '../live_danmaku_overlay.dart';
import '../live_playback_error_overlay.dart';
import '../live_quality_picker.dart';
import 'live_status_views.dart';

/// 默认画面：关闭 media_kit 内置控制层。
///
/// 内置控制层会画一条全窗口宽的进度条与「当前时间 / 总时长」，直播流没有
/// 可拖动的时间轴，这些信息既无意义，又会与自绘控制条叠在一起。
Video buildLiveVideoSurface(VideoController controller) => Video(
  controller: controller,
  controls: NoVideoControls,
  fit: BoxFit.contain,
);

/// 播放器区域：Video widget + 简单控制条（播放/暂停 + 画质 + 全屏）。
///
/// 直播不渲染进度条、弹幕、倍速——直播无续播语义。
class const LivePlayerArea({
  super.key,
  required final MediaPlaybackController controller,
  required final MediaStream? stream,
  required final String? streamError,
  required final bool streamAvailable,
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
  State<LivePlayerArea> createState() => _LivePlayerAreaState();
}

class _LivePlayerAreaState() extends State<LivePlayerArea> {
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
  void didUpdateWidget(covariant LivePlayerArea oldWidget) {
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

  void _togglePlay() {
    HapticFeedback.lightImpact();
    unawaited(
      _state.isPlaying ? widget.controller.pause() : widget.controller.play(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final stream = widget.stream;

    // 来源没有直播流能力：不是加载失败，重试也不会成功。
    if (!widget.streamAvailable) {
      return AspectRatio(
        aspectRatio: _aspectRatio,
        child: Container(
          color: $styles.colors.surfaceContainerHighest,
          child: const _StreamUnsupportedStatus(),
        ),
      );
    }

    // 流地址错误 → 播放器区域显示错误态 + 重试。
    if (widget.streamError != null) {
      return AspectRatio(
        aspectRatio: _aspectRatio,
        child: Container(
          color: $styles.colors.surfaceContainerHighest,
          child: _StreamErrorStatus(onRetry: widget.onRetry),
        ),
      );
    }

    // 流地址尚未就绪 → 加载态。
    if (stream == null) {
      return AspectRatio(
        aspectRatio: _aspectRatio,
        child: Container(
          color: $styles.colors.surfaceContainerHighest,
          child: const LiveScrollableStatus(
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
            // 播放器报错（地址失效、解码失败等）也必须可见：直播没有进度条，
            // 静默的黑屏等于「点了没反应」。
            if (playbackError != null)
              Positioned.fill(
                child: LivePlaybackErrorOverlay(
                  category: playbackError.category,
                  onRetry: widget.onRetry,
                ),
              ),
            // 直播弹幕浮层。来源不支持或用户关闭直播弹幕时不渲染。
            if (widget.roomId > 0 &&
                (context.read<EffectiveSourceCapabilities?>()?.allows(
                      ProductFeature.liveDanmaku,
                    ) ??
                    true))
              LiveDanmakuOverlay(
                controller: controller,
                roomId: widget.roomId,
                aspectRatio: _aspectRatio,
              ),
            // 控制条：内嵌时常显，全屏时单击唤出 / 自动收起。
            if (_controlsVisible)
              _LiveControlBar(
                stream: stream,
                roomId: widget.roomId,
                fullscreen: widget.fullscreen,
                isPlaying: _state.isPlaying,
                onTogglePlay: _togglePlay,
                onToggleFullscreen: widget.onToggleFullscreen,
              ),
          ],
        ),
      ),
    );
  }
}

/// 来源缺少直播流能力时的播放器占位：只说明原因，不提供无效重试。
class const _StreamUnsupportedStatus() extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return LiveScrollableStatus(
      padding: EdgeInsets.zero,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(AppIcons.info, size: 32, color: $styles.colors.onSurfaceVariant),
          const Gap(8),
          Text(l10n.liveStreamUnsupported, style: $styles.text.body),
        ],
      ),
    );
  }
}

/// 流地址失败时的播放器占位：错误文案 + 重试。
class const _StreamErrorStatus({required final VoidCallback onRetry})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return LiveScrollableStatus(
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
              onRetry();
            },
            child: Text(l10n.retry),
          ),
        ],
      ),
    );
  }
}

/// 播放器底部控制条：播放/暂停、画质、全屏、弹幕设置。
class const _LiveControlBar({
  required final MediaStream stream,
  required final int roomId,
  required final bool fullscreen,
  required final bool isPlaying,
  required final VoidCallback onTogglePlay,
  required final VoidCallback onToggleFullscreen,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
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
              tooltip: isPlaying ? l10n.pause : l10n.play,
              onPressed: onTogglePlay,
              icon: Icon(
                isPlaying ? AppIcons.pause : AppIcons.play,
                color: $styles.colors.onScrim,
              ),
            ),
            // 画质切换。
            LiveQualityChip(stream: stream, roomId: roomId),
            // 全屏切换。
            IconButton(
              tooltip: l10n.fullscreenToggle,
              onPressed: () {
                HapticFeedback.lightImpact();
                onToggleFullscreen();
              },
              icon: Icon(
                fullscreen ? AppIcons.fullscreenExit : AppIcons.fullscreen,
                color: $styles.colors.onScrim,
              ),
            ),
            // 弹幕设置：与视频播放器共用同一套播放器内面板。
            IconButton(
              tooltip: l10n.danmakuSettingsTitle,
              onPressed: () {
                HapticFeedback.lightImpact();
                unawaited(showDanmakuSettingsSheet(context));
              },
              icon: Icon(AppIcons.comment, color: $styles.colors.onScrim),
            ),
          ],
        ),
      ),
    );
  }
}
