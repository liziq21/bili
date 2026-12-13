import 'package:data/data.dart';
import 'package:gap/gap.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../../../l10n/localization_file/app_localizations.dart';
import '../../../main.dart';
import '../../../ui/video_card.dart';
import 'live_badge.dart';

/// 直播房间信息头：标题、主播、直播状态、在线人数与分区。
class const LiveRoomInfoHeader({
  super.key,
  required final LiveRoomDetail detail,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      padding: EdgeInsets.all($styles.insets.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 标题。
          Text(
            detail.title,
            style: $styles.text.h3,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const Gap(8),
          // 主播名 + 直播状态。
          Row(
            children: [
              Flexible(
                child: Text(
                  detail.anchorName,
                  style: $styles.text.body,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Gap(8),
              // 后台刷新后主播可能已下播，徽标随详情切换。
              LiveBadge(isLive: detail.isLive),
            ],
          ),
          const Gap(8),
          // 在线人数。
          Row(
            children: [
              const Icon(AppIcons.viewers, size: 16),
              const Gap(4),
              Flexible(
                child: Text(
                  '${VideoCard.formatViewCount(detail.online, l10n)} '
                  '${l10n.liveViewers}',
                  style: $styles.text.bodySmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          // 分区。
          if (detail.areaName != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(detail.areaName!, style: $styles.text.bodySmall),
            ),
        ],
      ),
    );
  }
}
