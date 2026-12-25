import 'dart:async';

import 'package:data/data.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:gap/gap.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../datastore/preferences_data_source.dart';
import '../../../../design/design.dart';
import '../../../../domain/effective_source_capabilities.dart';
import '../../../../domain/product_feature.dart';
import '../../../../design/motion.dart';
import '../../../../l10n/localization_file/app_localizations.dart';
import '../../../../main.dart';
import '../../bloc/video_bloc.dart';
import '../../video_playlist_action.dart';
import 'video_info_formatters.dart';

class const ActionButtonsSection({
  super.key,

  /// 由路由层组装的「加入本地播放列表」入口；为 null 时按钮不响应点击。
  final AddVideoToPlaylistCallback? onAddToPlaylist,
}) extends StatefulWidget {
  @override
  State<ActionButtonsSection> createState() => _ActionButtonsSectionState();
}

class _ActionButtonsSectionState()
    extends State<ActionButtonsSection>
    with AutomaticKeepAliveClientMixin {
  /// 弹幕总开关，唯一事实源是持久化设置 [PreferencesKey.danmakuEnabled]。
  ///
  /// 播放器浮层读的是同一个 key，所以这里的开关与「弹幕设置」页的开关
  /// 是同一个值。本地字段只是该 key 的镜像。
  bool _danmakuEnabled = true;
  PreferencesDataSource? _preferences;
  StreamSubscription<bool>? _danmakuSubscription;

  // This section is a direct child of the ListView at line 96. A child that
  // does not request keep-alive is disposed once the recommendations list
  // scrolls it past the cache extent, which resets the toggle to its default.
  // Measured on the app fixture: with a 100px-tall viewport, two scrolls to the
  // bottom and back return the toggle to "弹幕开".
  @override
  bool get wantKeepAlive => true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_preferences != null) return;
    final preferences = context.read<PreferencesDataSource?>();
    if (preferences == null) return;
    _preferences = preferences;
    // 订阅而不是只读一次：设置页改过开关后返回，这里的文案要跟着变。
    _danmakuSubscription = preferences
        .streamOf(PreferencesKey.danmakuEnabled)
        .listen(_onDanmakuPreferenceChanged);
  }

  @override
  void dispose() {
    _danmakuSubscription?.cancel();
    super.dispose();
  }

  void _onDanmakuPreferenceChanged(bool enabled) {
    if (!mounted || _danmakuEnabled == enabled) return;
    setState(() => _danmakuEnabled = enabled);
  }

  void _toggleDanmaku() {
    HapticFeedback.selectionClick();
    final next = !_danmakuEnabled;
    setState(() => _danmakuEnabled = next);
    final preferences = _preferences;
    // 没有偏好存储（预览、隔离 widget 测试）时只能停在本地状态；应用内
    // 始终注入该 provider，浮层会收到同一 key 的变更并立即停止绘制。
    if (preferences != null) {
      unawaited(preferences.set(PreferencesKey.danmakuEnabled, next));
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final l10n = AppLocalizations.of(context)!;
    // 来源没有声明弹幕能力时（YouTube 就是这样）不渲染这个开关：没有弹幕
    // 可关，它只会翻转一个与渲染无关的值。
    final supportsDanmaku =
        context.read<EffectiveSourceCapabilities?>()?.allows(
          ProductFeature.videoDanmaku,
        ) ??
        false;
    // ⚡ Bolt Optimization: Scoped selector for action metrics (likes, favorites, shares).
    // Rebuilds ONLY this action bar when like/favorite status changes, without rebuilding
    // the title, creator info, synopsis, or recommendation list.
    final metrics = context.select<VideoBloc, _ActionMetrics?>((bloc) {
      final detail = bloc.state.videoDetail;
      if (detail == null) return null;
      return (
        likeCount: detail.likeCount,
        favoriteCount: detail.favoriteCount,
        shareCount: detail.shareCount,
        isLiked: detail.isLiked,
        isFavorited: detail.isFavorited,
      );
    });

    if (metrics == null) return const SizedBox.shrink();
    final video = context.select<VideoBloc, VideoModel?>(
      (bloc) => bloc.state.videoDetail?.video,
    );
    if (video == null) return const SizedBox.shrink();

    // 写失败只提示一句，不动页面内容：乐观更新已被 bloc 回滚，详情仍在屏上，
    // 把它并入加载失败通道会把整页顶成「视频加载失败」，与刚发生的写操作无关。
    return BlocListener<VideoBloc, VideoState>(
      listenWhen: (previous, current) =>
          current.actionFailure != null &&
          previous.actionFailure != current.actionFailure,
      listener: (context, state) {
        final failure = state.actionFailure;
        if (failure == null) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(switch (failure) {
                VideoActionFailure.favorite => l10n.favoriteFailed,
                VideoActionFailure.follow => l10n.followFailed,
                VideoActionFailure.localLibraryUnavailable =>
                  l10n.localLibraryUnavailable,
              }),
              duration: $styles.snackBarDuration,
            ),
          );
      },
      child: _ActionButtonsRow(
        metrics: metrics,
        video: video,
        supportsDanmaku: supportsDanmaku,
        danmakuEnabled: _danmakuEnabled,
        onToggleDanmaku: _toggleDanmaku,
        onAddToPlaylist: widget.onAddToPlaylist,
        l10n: l10n,
      ),
    );
  }
}

typedef _ActionMetrics = ({
  int? likeCount,
  int? favoriteCount,
  int? shareCount,
  bool isLiked,
  bool isFavorited,
});

/// 操作按钮行：点赞只读，收藏 / 加入播放列表 / 分享 / 弹幕开关可交互。
class const _ActionButtonsRow({
  required final _ActionMetrics metrics,
  required final VideoModel video,
  required final bool supportsDanmaku,
  required final bool danmakuEnabled,
  required final VoidCallback onToggleDanmaku,
  required final AddVideoToPlaylistCallback? onAddToPlaylist,
  required final AppLocalizations l10n,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(vertical: $styles.insets.xs),
    // 320dp + 2 倍字号下五个按钮放不进一行（实测溢出 0.5px），Wrap 让超出的
    // 按钮换行而不是被裁切；单行时 spaceAround 的分布与 Row 一致。
    child: SizedBox(
      width: double.infinity,
      child: Wrap(
        alignment: WrapAlignment.spaceAround,
        children: [
          _likeButton(),
          _favoriteButton(context),
          _playlistButton(context),
          _shareButton(context),
          if (supportsDanmaku) _danmakuButton(),
        ],
      ),
    ),
  );

  // 只读客户端不向平台写点赞（docs/product-boundary.md），数据源
  // 也没有本地记账：把它渲染成可点按钮只会「乐观置位→立刻回滚」，
  // 用户看到的是一个永远点不亮的控件。这里只展示计数。
  Widget _likeButton() => _ActionButton(
    icon: AppIcons.like,
    activeIcon: AppIcons.likeSelected,
    label: formatVideoInfoCount(metrics.likeCount, l10n),
    actionName: l10n.like,
    isActive: metrics.isLiked,
    color: $styles.colors.accentFill,
    tooltip: l10n.likeReadOnly,
  );

  /// 收藏 = 写本地书签。平台侧收藏是写操作，不在产品范围内
  /// （docs/product-boundary.md §3），所以这里没有远端写路径可退。
  Widget _favoriteButton(BuildContext context) => _ActionButton(
    icon: AppIcons.favorite,
    activeIcon: AppIcons.favoriteSelected,
    label: formatVideoInfoCount(metrics.favoriteCount, l10n),
    actionName: l10n.favorite,
    isActive: metrics.isFavorited,
    color: $styles.colors.tertiary,
    onTap: () {
      context.read<VideoBloc>().add(const ToggleVideoFavorite());
    },
  );

  Widget _playlistButton(BuildContext context) => _ActionButton(
    icon: AppIcons.libraryAdd,
    activeIcon: AppIcons.libraryAdd,
    label: l10n.list,
    actionName: l10n.addToPlaylist,
    tooltip: l10n.addToLocalPlaylist,
    isActive: false,
    color: $styles.colors.secondary,
    onTap: switch (onAddToPlaylist) {
      final picker? => () {
        final sourceId = context.read<MediaSource?>()?.id;
        if (sourceId == null) return;
        unawaited(picker(context, sourceId: sourceId, video: video));
      },
      null => null,
    },
  );

  // 分享 = 复制当前视频链接：只读客户端不拉起外部浏览器（没有
  // url_launcher 依赖），与简介外链、UP 主主页链接走同一条路——写进
  // 剪贴板，由用户自己粘到浏览器。
  Widget _shareButton(BuildContext context) => _ActionButton(
    icon: AppIcons.share,
    activeIcon: AppIcons.shareSelected,
    label: formatVideoInfoCount(metrics.shareCount, l10n),
    actionName: l10n.share,
    tooltip: l10n.shareVideo,
    isActive: false,
    color: $styles.colors.accentFill,
    onTap: () => unawaited(_copyVideoLink(context)),
  );

  /// 复制视频链接。写入成功才提示「已复制」；失败时给出失败反馈，避免用户
  /// 以为链接已在剪贴板里。
  Future<void> _copyVideoLink(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await Clipboard.setData(ClipboardData(text: video.url));
    } on Object {
      if (!context.mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(l10n.copyLinkFailed),
          duration: $styles.snackBarDuration,
        ),
      );
      return;
    }
    if (!context.mounted) return;
    messenger.showSnackBar(
      SnackBar(
        content: Text(l10n.trackCopiedToClipboard),
        duration: $styles.snackBarDuration,
      ),
    );
  }

  Widget _danmakuButton() => _ActionButton(
    icon: danmakuEnabled ? AppIcons.danmakuOn : AppIcons.danmakuOff,
    activeIcon: AppIcons.danmakuOn,
    label: danmakuEnabled ? l10n.danmakuStateOn : l10n.danmakuStateOff,
    actionName: l10n.danmaku,
    tooltip: danmakuEnabled ? l10n.danmakuActionOff : l10n.danmakuActionOn,
    isActive: danmakuEnabled,
    color: $styles.colors.accentFill,
    onTap: onToggleDanmaku,
  );
}

class const _ActionButton({
  required final IconData icon,
  required final IconData activeIcon,
  required final String label,
  required final String actionName,
  required final bool isActive,
  required final Color color,

  /// `null` 表示该动作在当前产品边界下不可执行：渲染成只读指标，不响应点击。
  final VoidCallback? onTap,
  final String? tooltip,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // 计数未知时 label 为空串：不渲染计数文字，读屏也只念动作名。
    final hasLabel = label.isNotEmpty;
    final semanticLabel = hasLabel ? '$actionName $label' : actionName;
    final computedTooltip =
        tooltip ?? (isActive ? l10n.cancelAction(actionName) : actionName);
    final enabled = onTap != null;
    // `excludeSemantics: true` drops the InkWell's tap action, so the same
    // callback has to be declared on the Semantics node as well.
    void handleTap() {
      HapticFeedback.lightImpact();
      onTap!();
    }

    final content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: $styles.motion.standard,
            curve: Motion.easingStandard,
            width: 38,
            height: 38,
            // 只读指标不画按钮底：圆形底框是「可点击」的视觉信号，给一个
            // 永远不会响应的控件套上它，用户会一直点。可交互按钮保留底框。
            decoration: enabled
                ? BoxDecoration(
                    color: isActive
                        ? color.withValues(alpha: 0.15)
                        : $styles.colors.outline.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  )
                : null,
            child: AnimatedSwitcher(
              duration: $styles.motion.standard,
              switchInCurve: Motion.easingEmphasized,
              switchOutCurve: Motion.easingDecelerate,
              transitionBuilder: (child, animation) =>
                  ScaleTransition(scale: animation, child: child),
              child: Icon(
                isActive ? activeIcon : icon,
                key: ValueKey(isActive),
                size: 20,
                color: isActive ? color : $styles.colors.onSurfaceVariant,
              ),
            ),
          ),
          if (hasLabel) ...[
            const Gap(4),
            Text(
              label,
              style: $styles.text.metaDense.copyWith(
                color: isActive ? color : $styles.colors.onSurfaceVariant,
                fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ],
        ],
      ),
    );

    return Tooltip(
      message: computedTooltip,
      // Semantics 上已带同一个 tooltip 标签，不排除会让读屏用户听到两遍。
      excludeFromSemantics: true,
      child: Semantics(
        button: enabled,
        enabled: enabled,
        selected: enabled ? isActive : null,
        excludeSemantics: true,
        label: semanticLabel,
        tooltip: computedTooltip,
        onTap: enabled ? handleTap : null,
        child: enabled
            ? InkWell(
                onTap: handleTap,
                borderRadius: BorderRadius.circular($styles.corners.lg),
                child: content,
              )
            : content,
      ),
    );
  }
}
