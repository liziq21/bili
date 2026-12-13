import 'package:data/data.dart';
import 'package:gap/gap.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../../../design/design.dart';
import '../../../../l10n/localization_file/app_localizations.dart';
import '../../../../main.dart';
import '../../../../ui/video_card.dart';
import '../../../../utils/text.dart';
import '../../bloc/video_bloc.dart';
import 'video_info_formatters.dart';

class const VideoHeaderSection({super.key}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    // ⚡ Bolt Optimization: Scoped selector for the header-only fields (title,
    // stats, id, copyright). Prevents the header from rebuilding when the user
    // likes, favorites, or subscribes.
    final header = context
        .select<VideoBloc, ({VideoModel? video, VideoCopyright? copyright})>((
          bloc,
        ) {
          final detail = bloc.state.videoDetail;
          return (video: detail?.video, copyright: detail?.copyright);
        });
    final video = header.video;
    if (video == null) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _VideoTitle(title: video.title),
        Gap($styles.insets.xs),
        _VideoStats(video: video, copyright: header.copyright, l10n: l10n),
      ],
    );
  }
}

class const _VideoTitle({required final String title}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final titleStyle = $styles.text.h3.copyWith(
      color: $styles.colors.onSurfaceStrong,
      fontWeight: FontWeight.bold,
      height: 1.3,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final textScaler = MediaQuery.textScalerOf(context);
        final textDirection = Directionality.of(context);
        bool fits(String group) {
          if (!constraints.hasBoundedWidth) return true;
          final painter = TextPainter(
            text: TextSpan(text: group, style: titleStyle),
            textDirection: textDirection,
            textScaler: textScaler,
            maxLines: 1,
          )..layout();
          final width = painter.width;
          painter.dispose();
          return width <= constraints.maxWidth;
        }

        return Text(
          keepBracketGroupsUnbroken(title, protectGroup: fits),
          style: titleStyle,
        );
      },
    );
  }
}

/// 播放、弹幕、发布时间、投稿类型与 BV 号。
///
/// 只渲染接口真实给出的字段：缺失的段直接隐藏，而不是填一个看起来像真数据的
/// 示例值——用户无法分辨哪个数字是假的。
///
/// 字段之间只用间距分组，不插「·」：Wrap 按宽度决定换行，任何与字段绑在一起的
/// 分隔符都会在换行时落到行首或行尾（BV 号换行后行首残留一个孤立的「·」）。
/// 间距对换行位置不敏感，图标与 chip 底色也足够区分相邻字段。
class const _VideoStats({
  required final VideoModel video,
  required final VideoCopyright? copyright,
  required final AppLocalizations l10n,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Wrap(
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: $styles.insets.xs,
    runSpacing: $styles.insets.xxs,
    children: _statsOf(),
  );

  /// 统计行里实际可渲染的段，按「播放、弹幕、发布时间、投稿类型、BV 号」
  /// 排序。缺失的段整段不出现，调用方按顺序平铺，不会留下孤立的分隔符。
  List<Widget> _statsOf() {
    final viewCount = video.viewCount;
    final danmakuCount = video.danmakuCount;
    final uploadedAt = VideoCard.formatRelativeDate(video.uploadDate, l10n);
    final copyrightLabel = switch (copyright) {
      VideoCopyright.original => l10n.copyrightOriginal,
      VideoCopyright.repost => l10n.copyrightRepost,
      null => null,
    };

    return [
      if (viewCount != null)
        _StatsRow(
          icon: AppIcons.visibility,
          color: $styles.colors.accentFill,
          text: l10n.viewCountLabel(formatVideoInfoCount(viewCount, l10n)),
        ),
      if (danmakuCount != null)
        _StatsRow(
          icon: AppIcons.comment,
          color: $styles.colors.secondary,
          text: l10n.danmakuCountLabel(
            formatVideoInfoCount(danmakuCount, l10n),
          ),
        ),
      if (uploadedAt.isNotEmpty) _StatsText(text: uploadedAt),
      if (copyrightLabel != null)
        _StatsChip(text: copyrightLabel, color: $styles.colors.tertiary),
      if (_isBiliVideoId(video.id))
        _StatsChip(text: video.id, color: $styles.colors.onSurfaceVariant),
    ];
  }
}

class const _StatsText({required final String text}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Text(
    text,
    style: $styles.text.metaDense.copyWith(
      color: $styles.colors.onSurfaceVariant,
    ),
  );
}

class const _StatsRow({
  required final IconData icon,
  required final Color color,
  required final String text,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 14, color: color),
      Gap($styles.insets.xxs),
      _StatsText(text: text),
    ],
  );
}

class const _StatsChip({required final String text, required final Color color})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: $styles.colors.surfaceContainerHighest.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular($styles.corners.sm),
    ),
    child: Text(text, style: $styles.text.buttonDense.copyWith(color: color)),
  );
}

/// 是否是 B 站面向用户的视频编号（BV 号）。
///
/// 这一格是「BV 号」专用：其他来源的 ID 是内部标识（YouTube 的 11 位 videoId），
/// 摆出来既读不懂也没法用来查找，所以按编号形态判断而不是按来源名分支。
bool _isBiliVideoId(String id) => RegExp(r'^BV[0-9A-Za-z]{10}$').hasMatch(id);
