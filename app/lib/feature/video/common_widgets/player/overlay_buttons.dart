part of '../video_player.dart';

/// 长按 2x 期间的临时标记。
class const _BoostBadge() extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: $styles.colors.scrim.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        '2x',
        style: $styles.text.bodySmall.copyWith(color: $styles.colors.onScrim),
      ),
    );
  }
}

/// 全屏 / 退出全屏按钮。
class const _FullscreenButton({
  required final bool fullscreen,
  required final VoidCallback? onPressed,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return _OverlayIconButton(
      icon: fullscreen ? AppIcons.fullscreenExit : AppIcons.fullscreen,
      tooltip: fullscreen
          ? (l10n?.exitFullscreen ?? 'Exit fullscreen')
          : (l10n?.fullscreen ?? 'Fullscreen'),
      onPressed: onPressed == null
          ? null
          : () {
              HapticFeedback.lightImpact();
              onPressed!();
            },
    );
  }
}

/// 画面浮层上的图标按钮：半透明圆角底 + 点击态。
///
/// 视觉尺寸保持 30×30（18 图标 + 6 内边距），命中区扩到 48×48 以满足
/// WCAG 2.5.5 与 #1216 的 48dp 触控目标；两者分离，放大触控目标不会让
/// 半透明底遮住更多画面。
class const _OverlayIconButton({
  required final IconData icon,
  required final String tooltip,
  required final VoidCallback? onPressed,
}) extends StatelessWidget {
  static const double _visualSize = 30;
  static const double _tapTargetSize = 48;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: tooltip,
      // excludeSemantics 会丢弃 InkWell 的 tap 动作，必须在语义节点上声明。
      onTap: onPressed,
      excludeSemantics: true,
      child: Tooltip(
        message: tooltip,
        child: SizedBox.square(
          dimension: _tapTargetSize,
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              onTap: onPressed,
              customBorder: const CircleBorder(),
              child: Center(
                // 用 Ink 把可见底画进 ink 层，按压高亮与波纹才会叠在其上
                // （design-system R2.5）；普通 Container 会盖住反馈。
                child: Ink(
                  width: _visualSize,
                  height: _visualSize,
                  decoration: BoxDecoration(
                    color: $styles.colors.scrim.withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Center(
                    child: Icon(icon, size: 18, color: $styles.colors.onScrim),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
