import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:gap/gap.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../../../l10n/localization_file/app_localizations.dart';
import '../../../main.dart';

class const VideoPlayerPlaceholder({
  super.key,
  final String? thumbnailUrl,
  final String? title,
  final double aspectRatio = 16 / 9,
}) extends StatefulWidget {
  @override
  State<VideoPlayerPlaceholder> createState() => _VideoPlayerPlaceholderState();
}

class _VideoPlayerPlaceholderState() extends State<VideoPlayerPlaceholder> {
  static const List<String> _qualityIds = ['4K 60FPS', '1080P', '720P', '480P'];

  bool _isPlaying = false;
  double _progress = 0.25;
  String _selectedQuality = _qualityIds.first;

  void _togglePlay() {
    HapticFeedback.lightImpact();
    setState(() => _isPlaying = !_isPlaying);
  }

  void _changeProgress(double value) {
    HapticFeedback.selectionClick();
    setState(() => _progress = value);
  }

  void _selectQuality(String quality) {
    setState(() => _selectedQuality = quality);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final qualityLabels = <String, String>{
      '4K 60FPS': '4K 60FPS',
      '1080P': l10n?.highBitrate1080 ?? '1080P',
      '720P': '720P',
      '480P': '480P',
    };
    return AspectRatio(
      aspectRatio: widget.aspectRatio,
      child: Container(
        color: $styles.colors.scrim,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned.fill(
              child: _PlaceholderBackdrop(thumbnailUrl: widget.thumbnailUrl),
            ),
            _PlaceholderTopBar(title: widget.title, l10n: l10n),
            _PlaceholderCenterPlay(
              isPlaying: _isPlaying,
              l10n: l10n,
              onToggle: _togglePlay,
            ),
            _PlaceholderBottomBar(
              isPlaying: _isPlaying,
              progress: _progress,
              selectedQuality: _selectedQuality,
              qualityIds: _qualityIds,
              qualityLabels: qualityLabels,
              l10n: l10n,
              onTogglePlay: _togglePlay,
              onProgressChanged: _changeProgress,
              onQualitySelected: _selectQuality,
            ),
          ],
        ),
      ),
    );
  }
}

/// 缩略图 + 渐变蒙层，铺满播放器占位区。
class const _PlaceholderBackdrop({required final String? thumbnailUrl})
    extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final thumbnailUrl = this.thumbnailUrl;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (thumbnailUrl != null && thumbnailUrl.isNotEmpty)
          // ⚡ Bolt Optimization: Cap thumbnail image decode resolution using memCacheWidth: 720.
          // Prevents decoding raw high-res 1080p/4K network preview images into uncompressed GPU RAM,
          // saving ~10MB-25MB RAM per player view while preserving high-DPI crisp visual detail.
          CachedNetworkImage(
            imageUrl: thumbnailUrl,
            memCacheWidth: 720,
            fit: BoxFit.cover,
            errorBuilder: (context, url, error) =>
                Container(color: $styles.colors.surfaceContainerHighest),
          )
        else
          Container(color: $styles.colors.surfaceContainerHighest),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [
                $styles.colors.scrim.withValues(alpha: 0.7),
                Colors.transparent,
                $styles.colors.scrim.withValues(alpha: 0.85),
              ],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              stops: const [0.0, 0.4, 1.0],
            ),
          ),
        ),
      ],
    );
  }
}

/// 顶部返回按钮与标题预览。
class const _PlaceholderTopBar({
  required final String? title,
  required final AppLocalizations? l10n,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Positioned(
      top: 8,
      left: 12,
      right: 12,
      child: Row(
        children: [
          IconButton(
            icon: Icon(AppIcons.back, color: $styles.colors.onScrim),
            tooltip: l10n?.back ?? 'Back',
            onPressed: () {
              HapticFeedback.lightImpact();
              if (Navigator.canPop(context)) {
                Navigator.pop(context);
              }
            },
          ),
          const Gap(4),
          Expanded(
            child: Text(
              title ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: $styles.text.title2.copyWith(
                color: $styles.colors.onScrim,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 中央播放/暂停按钮。
class const _PlaceholderCenterPlay({
  required final bool isPlaying,
  required final AppLocalizations? l10n,
  required final VoidCallback onToggle,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return IconButton(
      iconSize: 56,
      tooltip: isPlaying ? (l10n?.pause ?? 'Pause') : (l10n?.play ?? 'Play'),
      icon: Icon(
        isPlaying ? AppIcons.pauseCircle : AppIcons.playCircleFilled,
        color: $styles.colors.accentFill,
      ),
      onPressed: onToggle,
    );
  }
}

/// 底部控制条：播放、时间、进度、清晰度与全屏。
class const _PlaceholderBottomBar({
  required final bool isPlaying,
  required final double progress,
  required final String selectedQuality,
  required final List<String> qualityIds,
  required final Map<String, String> qualityLabels,
  required final AppLocalizations? l10n,
  required final VoidCallback onTogglePlay,
  required final ValueChanged<double> onProgressChanged,
  required final ValueChanged<String> onQualitySelected,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: $styles.insets.xs,
          vertical: $styles.insets.xxs,
        ),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Colors.transparent,
              $styles.colors.scrim.withValues(alpha: 0.9),
            ],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: Row(
          children: [
            _PlaceholderPlayButton(
              isPlaying: isPlaying,
              l10n: l10n,
              onPressed: onTogglePlay,
            ),
            Text(
              '03:12 / 12:00',
              style: $styles.text.metaDense.copyWith(
                color: $styles.colors.onScrim,
              ),
            ),
            Expanded(
              child: _PlaceholderProgressSlider(
                progress: progress,
                l10n: l10n,
                onChanged: onProgressChanged,
              ),
            ),
            _PlaceholderQualityMenu(
              selectedQuality: selectedQuality,
              qualityIds: qualityIds,
              qualityLabels: qualityLabels,
              l10n: l10n,
              onSelected: onQualitySelected,
            ),
            _PlaceholderFullscreenButton(l10n: l10n),
          ],
        ),
      ),
    );
  }
}

class const _PlaceholderPlayButton({
  required final bool isPlaying,
  required final AppLocalizations? l10n,
  required final VoidCallback onPressed,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return IconButton(
      iconSize: 22,
      tooltip: isPlaying ? (l10n?.pause ?? 'Pause') : (l10n?.play ?? 'Play'),
      icon: Icon(
        isPlaying ? AppIcons.pause : AppIcons.play,
        color: $styles.colors.onScrim,
      ),
      onPressed: onPressed,
    );
  }
}

class const _PlaceholderProgressSlider({
  required final double progress,
  required final AppLocalizations? l10n,
  required final ValueChanged<double> onChanged,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return SliderTheme(
      data: SliderThemeData(
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5),
        trackHeight: 3,
        activeTrackColor: $styles.colors.accentFill,
        inactiveTrackColor: $styles.colors.onScrim.withValues(alpha: 0.3),
        thumbColor: $styles.colors.accentFill,
      ),
      child: MergeSemantics(
        child: Semantics(
          label: l10n?.progress ?? 'Progress',
          child: Slider(
            value: progress,
            semanticFormatterCallback: (double val) =>
                '${(val * 100).round()}%',
            onChanged: onChanged,
          ),
        ),
      ),
    );
  }
}

class const _PlaceholderQualityMenu({
  required final String selectedQuality,
  required final List<String> qualityIds,
  required final Map<String, String> qualityLabels,
  required final AppLocalizations? l10n,
  required final ValueChanged<String> onSelected,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      initialValue: selectedQuality,
      tooltip: l10n?.switchAction ?? 'Switch source',
      onSelected: onSelected,
      itemBuilder: (context) => qualityIds
          .map(
            (quality) => PopupMenuItem(
              value: quality,
              child: Text(
                qualityLabels[quality]!,
                style: $styles.text.bodySmall.copyWith(
                  color: quality == selectedQuality
                      ? $styles.colors.accentText
                      : $styles.colors.onSurface,
                ),
              ),
            ),
          )
          .toList(),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          border: Border.all(color: $styles.colors.secondary),
          borderRadius: BorderRadius.circular($styles.corners.sm),
        ),
        child: Text(
          qualityLabels[selectedQuality]!,
          style: $styles.text.buttonDenseSmall.copyWith(
            color: $styles.colors.onScrim,
          ),
        ),
      ),
    );
  }
}

class const _PlaceholderFullscreenButton({
  required final AppLocalizations? l10n,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return IconButton(
      iconSize: 20,
      tooltip: l10n?.fullscreen ?? 'Fullscreen',
      icon: Icon(AppIcons.fullscreen, color: $styles.colors.onScrim),
      onPressed: () {
        HapticFeedback.lightImpact();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n?.fullscreenToggle ?? 'Toggle fullscreen'),
            duration: $styles.snackBarDuration,
          ),
        );
      },
    );
  }
}
