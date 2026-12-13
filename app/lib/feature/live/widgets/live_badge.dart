import 'package:gap/gap.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/localization_file/app_localizations.dart';
import '../../../main.dart';

/// 直播状态徽标：在播显示「直播中」，刷新到已下播后显示「直播已结束」。
class const LiveBadge({super.key, required final bool isLive})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: $styles.colors.onSurfaceVariant.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 6,
            height: 6,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: isLive
                    ? $styles.colors.accentFill
                    : $styles.colors.onSurfaceVariant,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const Gap(4),
          Text(
            isLive ? l10n.liveNow : l10n.liveRoomEnded,
            style: $styles.text.bodySmall,
          ),
        ],
      ),
    );
  }
}
