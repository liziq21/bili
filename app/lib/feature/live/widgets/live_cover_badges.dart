import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../../../main.dart';

/// 直播封面上的应用自绘角标：左「直播中」，右观看人数。
///
/// 上游把时长/角标烧进封面图里，应用无法移除；这两个角标让「正在直播」成为
/// 卡片上最显眼的信息（#869 / LIZ-282）。首页直播区块与搜索结果直播页共用，
/// 两处不要各自拼一套。
///
/// 两个角标放在同一个 [Wrap] 里而不是各自定位：放大字号后二者总宽可能超过
/// 窄封面，独立定位会互相遮挡；Wrap 让放不下的那个换行，两者始终可读。
class const LiveCoverBadges({
  super.key,
  required final bool isLive,
  required final String liveLabel,
  final String? viewerCountLabel,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final count = viewerCountLabel;
    return Wrap(
      spacing: $styles.insets.xs,
      runSpacing: $styles.insets.xxs,
      alignment: isLive ? WrapAlignment.spaceBetween : WrapAlignment.end,
      children: [
        if (isLive) _LiveNowPill(liveLabel),
        if (count != null) _ViewerCountPill(count),
      ],
    );
  }
}

/// 封面左上角的「直播中」标识：红点 + 文案，压在 [AppColors.scrim] 上。
class const _LiveNowPill(final String label) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return _CoverPill(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 6,
            height: 6,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: $styles.colors.accentFill,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: $styles.text.bodySmall.copyWith(
                color: $styles.colors.onScrim,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 封面右上角的观看人数：人形图标 + 紧凑计数。
class const _ViewerCountPill(final String count) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return _CoverPill(
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(AppIcons.viewers, size: 12, color: $styles.colors.onScrim),
          const SizedBox(width: 3),
          Flexible(
            child: Text(
              count,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: $styles.text.bodySmall.copyWith(
                color: $styles.colors.onScrim,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 封面角标的共同外壳：恒深底 + 浅色前景，保证压在任意封面上都可读。
class const _CoverPill({required final Widget child}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: $styles.colors.scrim,
        borderRadius: BorderRadius.circular($styles.corners.sm),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: $styles.insets.xs,
          vertical: $styles.insets.xxs,
        ),
        child: child,
      ),
    );
  }
}
