import 'package:data/data.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:gap/gap.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../domain/content_filter_rules.dart';
import '../../../../l10n/localization_file/app_localizations.dart';
import '../../../../main.dart';
import '../../bloc/video_bloc.dart';
import 'related_video_card.dart';

class const RecommendationsSection({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final data = context
        .select<
          VideoBloc,
          ({List<VideoModel>? relatedVideos, ContentFilterRules rules})
        >(
          (bloc) => (
            relatedVideos: bloc.state.videoDetail?.relatedVideos,
            rules: bloc.state.contentFilterRules,
          ),
        );
    final relatedVideos = data.relatedVideos;

    if (relatedVideos == null || relatedVideos.isEmpty) {
      return Padding(
        padding: EdgeInsets.all($styles.insets.sm),
        child: Text(
          l10n.noRecommendations,
          style: $styles.text.bodySmall.copyWith(
            color: $styles.colors.onSurfaceVariant,
          ),
        ),
      );
    }

    // Local display filtering only; recommendations have no source pagination,
    // so no fake load-more entry is offered here.
    final visible = data.rules.filter(relatedVideos, (video) => video.title);
    if (visible.isEmpty) {
      return Padding(
        padding: EdgeInsets.all($styles.insets.sm),
        child: Text(
          l10n.recommendationsFiltered,
          style: $styles.text.bodySmall.copyWith(
            color: $styles.colors.onSurfaceVariant,
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final video in visible)
          RelatedVideoCard(key: ValueKey(video.id), video: video),
      ],
    );
  }
}

class const RecommendationsHeader({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Row(
      children: [
        Container(
          width: 4,
          height: 14,
          decoration: BoxDecoration(
            color: $styles.colors.accentFill,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const Gap(6),
        // 标题独占剩余宽度：2 倍字号 + 英文文案在窄列里放不下一行，收起为
        // 单条 Row 子节点会成为溢出源。
        Flexible(
          child: Text(
            l10n.relatedVideos,
            style: $styles.text.title2.copyWith(
              color: $styles.colors.onSurfaceStrong,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ],
    );
  }
}
