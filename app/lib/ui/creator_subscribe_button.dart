import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/design.dart';
import '../l10n/localization_file/app_localizations.dart';
import '../main.dart';

/// Presentational subscribe/unsubscribe toggle for a creator.
///
/// State lives with the caller: this widget only renders [isSubscribed] and
/// forwards taps through [onPressed].
class const CreatorSubscribeButton({
  super.key,
  required final bool isSubscribed,
  required final VoidCallback onPressed,
  final bool compact = false,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // Follow the same wording as the video page's creator row: one action must
    // not be called "subscribe" here and "follow" there (#925).
    final label = isSubscribed
        ? (l10n?.following ?? 'Following')
        : (l10n?.follow ?? 'Follow');

    return Tooltip(
      message: label,
      // Semantics 已带同一个 label，不排除会让读屏用户把同一句文案听两遍。
      excludeFromSemantics: true,
      child: Semantics(
        button: true,
        selected: isSubscribed,
        excludeSemantics: true,
        label: label,
        onTap: onPressed,
        child: ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: isSubscribed
                ? $styles.colors.outline.withValues(alpha: 0.3)
                : $styles.colors.accentFill,
            foregroundColor: isSubscribed
                ? $styles.colors.onSurface
                : $styles.colors.onAccentFill,
            elevation: 0,
            padding: EdgeInsets.symmetric(
              horizontal: compact ? $styles.insets.xs : $styles.insets.sm,
              vertical: $styles.insets.xxs,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular($styles.corners.lg),
            ),
          ),
          onPressed: () {
            HapticFeedback.lightImpact();
            onPressed();
          },
          icon: Icon(
            isSubscribed ? AppIcons.check : AppIcons.personAdd,
            size: compact ? 16 : 18,
          ),
          label: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: $styles.text.btn.copyWith(fontSize: compact ? 12 : 13),
          ),
        ),
      ),
    );
  }
}
