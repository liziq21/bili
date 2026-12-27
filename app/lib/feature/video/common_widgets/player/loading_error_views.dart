part of '../video_player.dart';

class const _LoadingView() extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      color: $styles.colors.scrim,
      alignment: Alignment.center,
      child: CircularProgressIndicator(color: $styles.colors.accentFill),
    );
  }
}

class const _ErrorView({
  required final MediaPlaybackException error,
  final VoidCallback? onRetry,
  final VoidCallback? onSkip,
  final bool isRetrying = false,

  /// 自动重试的当前序号（从 1 开始）与预算上限，用于显示「正在重试 (2/3)」。
  /// 非自动重试场景为 0，此时只显示不带进度的重试提示。
  final int retryAttempt = 0,
  final int maxRetries = 0,

  /// 覆盖默认的失败提示。解码/DRM 等重试无望的类别传可操作建议，
  /// 而不是笼统的「再试一次」。
  final String? guidance,

  /// 这次失败是否由源侧风控/限流引起（见 [RateLimitedFailure]）。
  final bool rateLimited = false,

  /// 这次失败的原始对象，换了对象就放大重试冷却。
  final Object? failure,

  /// 冷却计数的分组。
  final String scope = 'video.playback',
}) extends StatelessWidget {
  /// 冷却期禁用文字相对可点状态的透明度。
  ///
  /// 禁用态用同一前景色的透明度表达，而不是换回强调色：错误面板的背景是
  /// 恒深 scrim，强调色压在它上面的对比度不足（#1318 目标四）。
  static const double _disabledLabelAlpha = 0.6;

  TextStyle _labelStyle({required bool disabled}) =>
      $styles.text.bodySmall.copyWith(
        color: $styles.colors.onScrim.withValues(
          alpha: disabled ? _disabledLabelAlpha : 1,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final category = rateLimited
        ? (l10n?.rateLimitedRetryLater ?? 'Too many requests')
        : playbackErrorCategoryLabel(l10n, error.category);
    return Container(
      color: $styles.colors.scrim,
      child: LayoutBuilder(
        builder: (context, constraints) {
          // 播放器在矮视口里会被压到不足错误文案的自然高度。用可滚动容器 +
          // 最小高度居中，既保持居中观感，也不会再触发 RenderFlex 溢出。
          final minHeight = constraints.maxHeight.isFinite
              ? math.max(0.0, constraints.maxHeight - $styles.insets.md * 2)
              : 0.0;
          return SingleChildScrollView(
            padding: EdgeInsets.all($styles.insets.md),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: minHeight),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      AppIcons.error,
                      color: $styles.colors.onScrim,
                      size: 32,
                    ),
                    const Gap(8),
                    Text(
                      category,
                      textAlign: TextAlign.center,
                      style: $styles.text.bodySmall.copyWith(
                        color: $styles.colors.onScrim,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const Gap(4),
                    if (!rateLimited)
                      Text(
                        guidance ?? l10n?.videoLoadFailed ?? 'Playback failed',
                        textAlign: TextAlign.center,
                        style: $styles.text.bodySmall.copyWith(
                          color: $styles.colors.onScrim,
                        ),
                      ),
                    if (isRetrying) ...[
                      const Gap(8),
                      Text(
                        retryAttempt > 0 && maxRetries > 0
                            ? (l10n?.playbackRetryingAttempt(
                                    retryAttempt,
                                    maxRetries,
                                  ) ??
                                  'Retrying... ($retryAttempt/$maxRetries)')
                            : (l10n?.playbackRetrying ?? 'Retrying...'),
                        style: $styles.text.bodySmall.copyWith(
                          color: $styles.colors.onScrim,
                        ),
                      ),
                    ],
                    if (onRetry != null || onSkip != null) ...[
                      const Gap(8),
                      Wrap(
                        spacing: $styles.insets.sm,
                        alignment: WrapAlignment.center,
                        children: [
                          if (onRetry != null)
                            if (rateLimited)
                              RetryCooldownBuilder(
                                rateLimited: true,
                                scope: scope,
                                failure: failure,
                                onRetry: onRetry!,
                                builder: (_, label, _, onPressed) => TextButton(
                                  onPressed: onPressed,
                                  child: Text(
                                    label,
                                    style: _labelStyle(
                                      disabled: onPressed == null,
                                    ),
                                  ),
                                ),
                              )
                            else
                              TextButton(
                                onPressed: onRetry,
                                child: Text(
                                  l10n?.retry ?? 'Retry',
                                  style: _labelStyle(disabled: false),
                                ),
                              ),
                          if (onSkip != null)
                            TextButton(
                              onPressed: onSkip,
                              child: Text(
                                l10n?.skip ?? 'Skip',
                                style: _labelStyle(disabled: false),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
