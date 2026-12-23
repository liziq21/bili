part of '../video_player.dart';

/// 控制行的统一底色与内边距。
///
/// 内嵌播放器的控制行都由本组件包一层：宽度由 [_EmbeddedPlayerLayout]
/// 收窄到画面宽度，底色铺满这一行，不会在画面外留出裸露的背景。
class const _ControlsSurface({
  required final Widget child,

  /// 行内边距的横向密度；紧凑控制行用更窄的边距把七项主操作塞进一行。
  final bool dense = false,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      color: $styles.colors.surface,
      padding: EdgeInsets.symmetric(
        horizontal: dense ? $styles.insets.xs : $styles.insets.sm,
        vertical: dense ? $styles.insets.xxs : $styles.insets.xs,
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

/// 紧凑控制行：进度条下方只用一行放下主操作，低频操作收进溢出菜单。
///
/// 折叠屏展开态（左栏宽度约 440–470dp）放不下十项全展开的合并行，但也不该
/// 退回三行、让右侧空出半行（#1216）。这里按维护者决策 D 划分：
/// 主行常驻「上一集 / 播放暂停 / 下一集 / 队列入口 / 画质 / 倍速 / 全屏」，
/// 循环模式、定时关闭、弹幕设置进 [_ControlOverflowMenu]。
///
/// 下界由调用方按实测宽度判断（见 `_controlsDensity`），这里只负责排版。
class const _CompactControlsRow({
  required final MediaPlaybackController controller,
  required final MediaStream stream,
  required final VoidCallback? onToggleFullscreen,
  final VoidCallback? onExit,
  final int unavailableCount = 0,
  final int? pageIndex,
  final String? routeVideoId,
}) extends StatelessWidget {
  /// 紧凑行里所有控件的命中高度下限（WCAG 2.5.5 / 决策 D 第 5 条）。
  static const double _compactTapTarget = 48;

  @override
  Widget build(BuildContext context) {
    return _ControlsSurface(
      dense: true,
      // 左传输簇固定宽度，右组占剩余空间并靠右：档位标签来自源侧
      // accept_description（`1080P 高码率` 比 `1080P` 宽 70dp 以上），不能
      // 由它把全屏与「更多操作」挤出画面，空间不够时让标签自己截断。
      child: Row(
        spacing: $styles.insets.xxs / 2,
        children: [
          _TransportControls(
            controller: controller,
            unavailableCount: unavailableCount,
            includeQueueMode: false,
          ),
          Expanded(
            child: Align(
              alignment: Alignment.centerRight,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: $styles.insets.xxs / 2,
                children: [
                  Flexible(
                    child: QualityPickerChip(
                      controller: controller,
                      stream: stream,
                      pageIndex: pageIndex,
                      routeVideoId: routeVideoId,
                      minTapTargetHeight: _compactTapTarget,
                    ),
                  ),
                  PlaybackSpeedChip(
                    controller: controller,
                    minTapTargetHeight: _compactTapTarget,
                  ),
                  _FullscreenButton(
                    fullscreen: false,
                    onPressed: onToggleFullscreen,
                  ),
                  _ControlOverflowMenu(controller: controller, onExit: onExit),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 播放器溢出菜单：承载紧凑行放不下的低频操作。
///
/// 每一项都复用原控件的语义，不复制逻辑：循环模式走同一个
/// `setQueueMode` 三态轮转，定时关闭复用 [SleepTimerChip] 的选择器与计时
/// 状态，弹幕设置仍打开同一个设置面板（#1216）。
class const _ControlOverflowMenu({
  required final MediaPlaybackController controller,
  final VoidCallback? onExit,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return MenuAnchor(
      // 菜单右缘对齐菜单按钮，避免用写死的负偏移把菜单推出画面。
      style: const MenuStyle(alignment: Alignment.bottomRight),
      menuChildren: [
        _QueueModeMenuItem(controller: controller),
        SleepTimerChip(
          controller: controller,
          onExit: onExit,
          asMenuItem: true,
        ),
        MenuItemButton(
          leadingIcon: Icon(
            AppIcons.danmakuOn,
            color: $styles.colors.onSurfaceVariant,
          ),
          onPressed: () {
            HapticFeedback.lightImpact();
            unawaited(showDanmakuSettingsSheet(context));
          },
          child: Text(l10n?.danmakuSettingsTitle ?? 'Danmaku settings'),
        ),
      ],
      builder: (context, menu, _) => _OverlayIconButton(
        icon: AppIcons.moreVert,
        tooltip: l10n?.moreActions ?? 'More actions',
        onPressed: () {
          HapticFeedback.lightImpact();
          menu.isOpen ? menu.close() : menu.open();
        },
      ),
    );
  }
}

/// 循环模式菜单项：与传输控制里的三态按钮同一套语义。
///
/// 只在队列真正驱动播放时出现——单条视频没有可循环的条目，与按钮的显示
/// 条件保持一致。菜单项要显示当前档位，所以订阅队列状态重建。
class const _QueueModeMenuItem({
  required final MediaPlaybackController controller,
}) extends StatefulWidget {
  @override
  State<_QueueModeMenuItem> createState() => _QueueModeMenuItemState();
}

class _QueueModeMenuItemState() extends State<_QueueModeMenuItem> {
  StreamSubscription<List<PlaybackQueueItem>>? _queueSubscription;
  StreamSubscription<PlaybackQueueMode>? _modeSubscription;
  late PlaybackQueueMode _mode;
  late bool _queueActive;

  @override
  void initState() {
    super.initState();
    _mode = widget.controller.state.queueMode;
    _queueActive = widget.controller.isQueueActive;
    _queueSubscription = widget.controller.queueItemStates.listen((_) {
      if (!mounted) return;
      setState(() => _queueActive = widget.controller.isQueueActive);
    });
    _modeSubscription = widget.controller.states
        .map((state) => state.queueMode)
        .listen((mode) {
          if (!mounted || mode == _mode) return;
          setState(() => _mode = mode);
        });
  }

  @override
  void dispose() {
    _queueSubscription?.cancel();
    _modeSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_queueActive) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    return MenuItemButton(
      leadingIcon: Icon(
        _queueModeIcon(_mode),
        color: $styles.colors.onSurfaceVariant,
      ),
      onPressed: () {
        HapticFeedback.lightImpact();
        widget.controller.setQueueMode(_nextQueueMode(_mode));
      },
      child: Text(_queueModeTooltip(l10n, _mode)),
    );
  }
}
