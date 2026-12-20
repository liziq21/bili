import 'dart:async';
import 'dart:math' as math;

import 'package:data/data.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:gap/gap.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../design/design.dart';
import '../../../../design/motion.dart';
import '../../../../l10n/creator_audience_count_resolver.dart';
import '../../../../l10n/localization_file/app_localizations.dart';
import '../../../../main.dart';
import '../../../../routing/router.dart';
import '../../../../routing/source_link_navigation.dart';
import '../../bloc/video_bloc.dart';
import '../avatar_image.dart';
import 'video_info_formatters.dart';

/// Below this content width the creator card moves its actions under the name.
///
/// The action row (open + copy + follow) is ~176dp wide and the identity needs
/// at least the 40dp avatar plus a readable name. 340dp leaves ~100dp for the
/// name, while the previous 380dp forced the stacked layout on every two-pane
/// column narrower than ~396dp — including the 841dp foldable, where the card
/// grew to ~110dp and pushed the action bar below the fold (#1145).
const double _creatorActionsInlineMinWidth = 340;

/// The part of [_creatorActionsInlineMinWidth] that grows with the system font:
/// the minimum readable name (~100dp) and the follow label (~28dp at 1x).
///
/// The avatar, icon buttons and button padding stay fixed, so scaling the whole
/// threshold would overstate the required width at intermediate scales. Adding
/// the scaled text share keeps the same name budget at every scale and keeps
/// responding above 2x instead of capping the breakpoint (#1174).
///
/// [_creatorActionsInlineMinWidth] was calibrated while the name row still drew
/// a 14dp verification badge (plus its 4dp gap); #1217 removed that badge but
/// left the threshold alone, so the inline budget is ~18dp conservative.
///
/// Below 1x the threshold stays at [_creatorActionsInlineMinWidth]: the fixed
/// parts do not shrink with the font, so reducing the budget would understate
/// the space the text still needs.
const double _creatorActionsTextDrivenWidth = 128;

class const CreatorProfileSection({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // ⚡ Bolt Optimization: Scoped selector for creator profile and subscription state.
    // Keeps creator profile widget isolated so like/favorite toggles do not rebuild it.
    final creatorData = context
        .select<VideoBloc, ({CreatorProfile? creator, bool isSubscribed})?>((
          bloc,
        ) {
          final detail = bloc.state.videoDetail;
          if (detail == null) return null;
          return (creator: detail.creator, isSubscribed: detail.isSubscribed);
        });

    if (creatorData == null || creatorData.creator == null) {
      return const SizedBox.shrink();
    }

    final creator = creatorData.creator!;
    final isSubscribed = creatorData.isSubscribed;
    final sourceId = context.read<MediaSource?>()?.id;

    // 头像与昵称整块可点：进入 UP 主空间页。新路由是当前 Navigator 下的
    // 兄弟 scope，不继承本页的来源实例，所以必须显式带上当前来源 ID。
    // 关注按钮留在 InkWell 外，免得点关注时连带跳页。
    final identity = InkWell(
      onTap: () {
        HapticFeedback.lightImpact();
        context.navigateToSpace(creator.id, source: sourceId);
      },
      borderRadius: BorderRadius.circular($styles.corners.sm),
      child: Row(
        children: [
          _creatorAvatar(creator, isSubscribed),
          Gap($styles.insets.xs),
          Expanded(
            child: _creatorNames(context, creator, l10n, sourceId: sourceId),
          ),
        ],
      ),
    );
    final openProfile = _openCreatorProfileButton(
      context,
      l10n,
      creator,
      sourceId: sourceId,
    );
    final copyLink = _copyCreatorLinkButton(context, l10n, creator);
    final follow = _followButton(context, l10n, creator, isSubscribed);

    return Container(
      // 纵向只留 4dp：卡片里已经有 48dp 的按钮触控盒，再叠 8dp 会让
      // 窄列下的卡片无谓变高。
      padding: EdgeInsets.symmetric(
        horizontal: $styles.insets.xs,
        vertical: $styles.insets.xxs,
      ),
      decoration: BoxDecoration(
        color: $styles.colors.surface,
        borderRadius: BorderRadius.circular($styles.corners.md),
        border: Border.all(
          color: $styles.colors.outline.withValues(alpha: 0.2),
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final textScale = MediaQuery.textScalerOf(context).scale(1);
          final textGrowth = math.max(0.0, textScale - 1);
          final inlineMinWidth =
              _creatorActionsInlineMinWidth +
              _creatorActionsTextDrivenWidth * textGrowth;
          if (constraints.maxWidth >= inlineMinWidth) {
            return Row(
              children: [
                Expanded(child: identity),
                Gap($styles.insets.xs),
                openProfile,
                copyLink,
                follow,
              ],
            );
          }
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              identity,
              // 不再额外留 Gap：按钮的 48dp 触控盒本身已有 12dp 内缩，
              // 再加间距会把两行推得更开。
              Wrap(
                alignment: WrapAlignment.end,
                spacing: $styles.insets.xs,
                children: [openProfile, copyLink, follow],
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _creatorAvatar(CreatorProfile creator, bool isSubscribed) {
    return Stack(
      children: [
        AvatarImage(imageUrl: creator.thumbnailUrl, radius: 20, iconSize: 24),
        // 订阅角标只在已关注时出现：未关注也画一个「✓」会和右侧「+ 关注」
        // 按钮自相矛盾，点击关注/取消也看不出任何变化。
        if (isSubscribed)
          Positioned(
            bottom: 0,
            right: 0,
            child: Container(
              key: const Key('creatorSubscriptionBadge'),
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(
                color: $styles.colors.accentFill,
                shape: BoxShape.circle,
              ),
              child: Icon(
                AppIcons.check,
                size: 10,
                color: $styles.colors.onAccentFill,
              ),
            ),
          ),
      ],
    );
  }

  Widget _creatorNames(
    BuildContext context,
    CreatorProfile creator,
    AppLocalizations l10n, {
    required String? sourceId,
  }) {
    final subscribers = creator.subscribers;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 不渲染认证勾标：`CreatorProfile` 没有认证字段，视频详情端点
        // （`/x/web-interface/view` 的 `owner`）也不返回认证状态。无条件画
        // 一个勾标等于替平台声明一个它从没给过的状态。
        Text(
          creator.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: $styles.text.bodySmallBold.copyWith(
            color: $styles.colors.onSurfaceStrong,
          ),
        ),
        // 关注数只有接口给了才显示；详情端点不带这个字段时整行省略，
        // 不用示例数字冒充。
        if (subscribers != null)
          Text(
            (context.read<CreatorAudienceCountResolver?>() ??
                    fallbackCreatorAudienceCountResolver)
                .audienceCountLabel(
                  context,
                  sourceId: sourceId,
                  count: formatVideoInfoCount(subscribers, l10n),
                ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: $styles.text.metaDense.copyWith(
              color: $styles.colors.onSurfaceVariant,
            ),
          ),
      ],
    );
  }

  /// 打开 UP 主空间页。
  ///
  /// 链接由来源包随 [CreatorProfile.profileUrl] 给出；来源没有主页概念时整个
  /// 按钮不渲染，而不是按某个平台的域名拼一个可能无效的地址。打开走应用统一
  /// 的链接入口：来源 resolver 认识它时站内打开，否则交给系统浏览器。
  Widget _openCreatorProfileButton(
    BuildContext context,
    AppLocalizations l10n,
    CreatorProfile creator, {
    required String? sourceId,
  }) {
    final profileUrl = creator.profileUrl;
    if (profileUrl == null) return const SizedBox.shrink();
    return IconButton(
      tooltip: l10n.openCreatorProfile,
      iconSize: 18,
      icon: Icon(AppIcons.openInNew, color: $styles.colors.onSurfaceVariant),
      onPressed: () {
        HapticFeedback.lightImpact();
        unawaited(
          context.openSourceLink(profileUrl, currentSourceId: sourceId),
        );
      },
    );
  }

  /// 复制 UP 主空间页链接，和「打开主页」是两个独立动作：复制不会导航，
  /// 打开也不会改写剪贴板。
  Widget _copyCreatorLinkButton(
    BuildContext context,
    AppLocalizations l10n,
    CreatorProfile creator,
  ) {
    final profileUrl = creator.profileUrl;
    if (profileUrl == null) return const SizedBox.shrink();
    return IconButton(
      tooltip: l10n.copyCreatorLink,
      iconSize: 18,
      icon: Icon(AppIcons.copy, color: $styles.colors.onSurfaceVariant),
      onPressed: () {
        HapticFeedback.lightImpact();
        unawaited(_copyCreatorLink(context, l10n, profileUrl));
      },
    );
  }

  /// 复制 UP 主主页链接。与视频分享按钮同一套处理：等待写入、失败给失败
  /// 反馈、卸载后不再操作 UI。
  Future<void> _copyCreatorLink(
    BuildContext context,
    AppLocalizations l10n,
    String url,
  ) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      await Clipboard.setData(ClipboardData(text: url));
    } on Object {
      if (!context.mounted) return;
      messenger?.showSnackBar(
        SnackBar(
          content: Text(l10n.copyLinkFailed),
          duration: $styles.snackBarDuration,
        ),
      );
      return;
    }
    if (!context.mounted) return;
    messenger?.showSnackBar(
      SnackBar(
        content: Text(l10n.trackCopiedToClipboard),
        duration: $styles.snackBarDuration,
      ),
    );
  }

  /// 关注 = 写本地订阅。平台侧关注是写操作，不在产品范围内
  /// （docs/product-boundary.md §3），所以这里没有远端写路径可退。
  Widget _followButton(
    BuildContext context,
    AppLocalizations l10n,
    CreatorProfile creator,
    bool isSubscribed,
  ) {
    return Tooltip(
      message: isSubscribed ? l10n.unfollowCreator : l10n.followCreator,
      // label 已含动作与创作者名；视觉 Tooltip 不参与语义，避免读屏重复播报。
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        selected: isSubscribed,
        excludeSemantics: true,
        label: isSubscribed
            ? l10n.followingCreatorNamed(creator.name)
            : l10n.followCreatorNamed(creator.name),
        onTap: () {
          HapticFeedback.lightImpact();
          context.read<VideoBloc>().add(const ToggleCreatorSubscribe());
        },
        child: AnimatedContainer(
          duration: $styles.motion.standard,
          curve: Motion.easingStandard,
          child: ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: isSubscribed
                  ? $styles.colors.outline.withValues(alpha: 0.3)
                  : $styles.colors.accentFill,
              // 未关注分支用 accentFill 的配对前景 onAccentFill：
              // onScrim 是「压在 scrim 上的白」，深色主题下 accentFill 是
              // 浅色 primary，白压浅蓝只有约 1.6:1。
              foregroundColor: isSubscribed
                  ? $styles.colors.onSurface
                  : $styles.colors.onAccentFill,
              elevation: 0,
              padding: EdgeInsets.symmetric(
                horizontal: $styles.insets.xs,
                vertical: $styles.insets.xxs,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular($styles.corners.lg),
              ),
            ),
            onPressed: () {
              HapticFeedback.lightImpact();
              context.read<VideoBloc>().add(const ToggleCreatorSubscribe());
            },
            icon: AnimatedSwitcher(
              duration: $styles.motion.standard,
              switchInCurve: Motion.easingEmphasized,
              switchOutCurve: Motion.easingDecelerate,
              transitionBuilder: (child, animation) =>
                  ScaleTransition(scale: animation, child: child),
              child: Icon(
                isSubscribed ? AppIcons.check : AppIcons.add,
                key: ValueKey(isSubscribed),
                size: 16,
              ),
            ),
            label: Text(
              isSubscribed ? l10n.following : l10n.follow,
              style: $styles.text.buttonDense,
            ),
          ),
        ),
      ),
    );
  }
}
