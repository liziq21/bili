import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../../../l10n/localization_file/app_localizations.dart';
import '../../../main.dart';
import '../../../ui/common/rate_limit_retry.dart';
import '../../../ui/common/scroll_safe_center.dart';

/// 状态页正文：图标 + 居中说明 + 可选操作。
///
/// 只负责内容本身，滚动与内边距留在调用点：分页指示器由父级
/// `SliverFillRemaining` 滚动，页面级状态用 [ScrollSafeCenter]。
class const _StatusMessage({
  required final IconData icon,
  required final String message,
  final Widget? action,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, color: $styles.colors.outline),
        SizedBox(height: $styles.insets.xs),
        Text(
          message,
          textAlign: TextAlign.center,
          style: $styles.text.body.copyWith(
            color: $styles.colors.onSurfaceVariant,
          ),
        ),
        if (action case final action?) ...[
          SizedBox(height: $styles.insets.xs),
          action,
        ],
      ],
    );
  }
}

class const ChannelSectionError({
  super.key,
  required final Object? error,
  required final VoidCallback onRetry,
  required final String scope,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final rateLimited = isRateLimited(error);
    // 分页库把首屏错误态放进 SliverFillRemaining，父级已经负责滚动；这里只
    // 补内边距，再套滚动容器会和外层 CustomScrollView 抢手势。
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: $styles.insets.sm),
        child: _StatusMessage(
          icon: AppIcons.error,
          message: rateLimited
              ? l10n.rateLimitedRetryLater
              : l10n.loadFailedRetryLater,
          action: RetryCooldownButton(
            rateLimited: rateLimited,
            scope: scope,
            failure: error,
            onRetry: onRetry,
          ),
        ),
      ),
    );
  }
}

class const ChannelSectionPageError({
  super.key,
  required final Object? error,
  required final VoidCallback onRetry,
  required final String scope,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final rateLimited = isRateLimited(error);
    return Padding(
      padding: EdgeInsets.all($styles.insets.sm),
      child: Center(
        // 限流时也保留入口，只是先走冷却倒计时：分页失败后用户仍然要能接着
        // 往下翻，只是不能立刻重发同一个被拒的请求。
        child: RetryCooldownInlineButton(
          rateLimited: rateLimited,
          scope: scope,
          failure: error,
          onRetry: onRetry,
          label: rateLimited
              ? l10n.rateLimitedRetryLater
              : l10n.moreLoadFailedRetry,
        ),
      ),
    );
  }
}

class const ChannelVideosEmpty({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // 同 [ChannelSectionError]：父级 SliverFillRemaining 负责滚动，这里只补内边距。
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: $styles.insets.sm),
        child: _StatusMessage(
          icon: AppIcons.videoLibrary,
          message: l10n.channelVideosEmpty,
        ),
      ),
    );
  }
}

class const ChannelVideosUnsupported({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ScrollSafeCenter(
      padding: EdgeInsets.all($styles.insets.lg),
      child: _StatusMessage(
        icon: AppIcons.videoLibrary,
        message: l10n.channelVideosUnsupported,
      ),
    );
  }
}

class const ChannelPlaylistsEmpty({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // 同 [ChannelSectionError]：父级 SliverFillRemaining 负责滚动，这里只补内边距。
    return Center(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: $styles.insets.sm),
        child: _StatusMessage(
          icon: AppIcons.videoLibrary,
          message: l10n.channelPlaylistsEmpty,
        ),
      ),
    );
  }
}

class const ProfileLoadError({
  super.key,
  required final VoidCallback onRetry,
  required final Object? error,
  required final String scope,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final rateLimited = isRateLimited(error);
    // 资料页错误态挂在 Scaffold body 下：高度有界但不滚动，矮横屏或大字号
    // 时需要它自己滚动。
    return ScrollSafeCenter(
      padding: EdgeInsets.all($styles.insets.lg),
      child: _StatusMessage(
        icon: AppIcons.error,
        message: rateLimited
            ? l10n.rateLimitedRetryLater
            : l10n.loadFailedRetryLater,
        action: RetryCooldownButton(
          rateLimited: rateLimited,
          scope: scope,
          failure: error,
          onRetry: onRetry,
        ),
      ),
    );
  }
}
