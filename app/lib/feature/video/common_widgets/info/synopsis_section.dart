import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:gap/gap.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../design/motion.dart';
import '../../../../l10n/localization_file/app_localizations.dart';
import '../../../../main.dart';
import '../../bloc/video_bloc.dart';
import '../video_description_text.dart';

class const SynopsisSection({super.key}) extends StatefulWidget {
  @override
  State<SynopsisSection> createState() => _SynopsisSectionState();
}

class _SynopsisSectionState()
    extends State<SynopsisSection>
    with AutomaticKeepAliveClientMixin {
  bool _isDescExpanded = false;

  // Same reason as _ActionButtonsSectionState: a ListView child without
  // keep-alive loses this flag when it is scrolled out of the cache extent.
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final l10n = AppLocalizations.of(context)!;
    // ⚡ Bolt Optimization: Scoped selector for video description.
    // Localizes expansion state (_isDescExpanded) so toggling synopsis does not rebuild
    // surrounding widgets (header, creator info, recommendations).
    final desc = context.select<VideoBloc, String?>(
      (bloc) => bloc.state.videoDetail?.video.desc,
    );
    // 来源没有简介时没有可摘要的内容；渲染演示文案会冒充该视频的简介。
    if (desc == null || desc.trim().isEmpty) {
      return const SizedBox.shrink();
    }

    return Container(
      padding: EdgeInsets.all($styles.insets.xs),
      decoration: BoxDecoration(
        color: $styles.colors.surface,
        borderRadius: BorderRadius.circular($styles.corners.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SynopsisHeader(
            isExpanded: _isDescExpanded,
            onToggle: _toggleExpanded,
            l10n: l10n,
          ),
          const Gap(6),
          AnimatedSize(
            duration: $styles.motion.standard,
            curve: Motion.easingEmphasized,
            alignment: Alignment.topCenter,
            child: VideoDescriptionText(
              text: desc,
              isExpanded: _isDescExpanded,
            ),
          ),
        ],
      ),
    );
  }

  void _toggleExpanded() {
    HapticFeedback.lightImpact();
    setState(() => _isDescExpanded = !_isDescExpanded);
  }
}

class const _SynopsisHeader({
  required final bool isExpanded,
  required final VoidCallback onToggle,
  required final AppLocalizations l10n,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      Text(
        l10n.synopsisSectionTitle,
        style: $styles.text.labelDense.copyWith(
          color: $styles.colors.onSurfaceStrong,
        ),
      ),
      _SynopsisToggle(isExpanded: isExpanded, onToggle: onToggle, l10n: l10n),
    ],
  );
}

class const _SynopsisToggle({
  required final bool isExpanded,
  required final VoidCallback onToggle,
  required final AppLocalizations l10n,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    expanded: isExpanded,
    label: isExpanded ? l10n.collapseSynopsis : l10n.expandSynopsis,
    tooltip: isExpanded ? l10n.collapseSynopsis : l10n.expandSynopsis,
    child: InkWell(
      onTap: onToggle,
      borderRadius: BorderRadius.circular($styles.corners.sm),
      // 文字用 `bodyDense`（13px）；命中区撑到 44×44（WCAG 2.5.5，与
      // `_OverlayIconButton` 同口径）。InkWell 必须包住 ConstrainedBox，
      // 否则它只按文字大小命中，上下边缘点不到。
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        child: Center(
          widthFactor: 1.0,
          heightFactor: 1.0,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            child: ExcludeSemantics(
              child: Text(
                isExpanded ? l10n.collapse : l10n.expandSynopsis,
                style: $styles.text.bodyDense.copyWith(
                  color: $styles.colors.accentText,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
