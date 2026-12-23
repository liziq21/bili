import 'dart:async';

import 'package:data/data.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:model/model.dart';
import 'package:provider/provider.dart';

import '../../../data/repository/video_detail_repository.dart';
import '../../../datastore/preferences_data_source.dart';
import '../../../l10n/localization_file/app_localizations.dart';
import '../../../main.dart';
import '../../../ui/common/quality_chip.dart';
import '../bloc/video_bloc.dart';
import '../../../player/media_playback_controller.dart';

/// 画质按钮：显示当前清晰度，点击弹底部选择器。
///
/// 选中后以目标高度重新解析地址，用新流重开播放器并续接当前进度；
/// 同时把该高度记为默认画质，下次进入本视频自动套用。无
/// [PreferencesDataSource] 或 [VideoDetailRepository] 注入（widget 测试
/// 单独使用本组件）时只切换不记忆。
class const QualityPickerChip({
  super.key,
  required final MediaPlaybackController controller,
  required final MediaStream stream,

  /// 1 起算的分 P 序号；重新解析地址时必须带上，否则换档会跳回第一分 P。
  final int? pageIndex,

  /// 路由打开的那条视频 id。
  ///
  /// [pageIndex] 只属于它：队列播到别的条目时不带分 P。
  final String? routeVideoId,

  /// 命中盒的最小高度，透传给 [QualityChip]；紧凑控制行用它撑到 48dp。
  final double? minTapTargetHeight,
}) extends StatefulWidget {
  @override
  State<QualityPickerChip> createState() => _QualityPickerChipState();
}

class _QualityPickerChipState() extends State<QualityPickerChip> {
  bool _switching = false;
  StreamSubscription<(String, String?)>? _currentItemSubscription;

  @override
  void initState() {
    super.initState();
    _listenToCurrentItem();
  }

  @override
  void didUpdateWidget(covariant QualityPickerChip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      unawaited(_currentItemSubscription?.cancel());
      _listenToCurrentItem();
    }
  }

  @override
  void dispose() {
    unawaited(_currentItemSubscription?.cancel());
    super.dispose();
  }

  /// 队列切条或原地换流后刷新按钮标签。
  ///
  /// 内嵌模式下控制栏与 [_VideoSurface] 是兄弟节点，后者监听 `currentIndex`
  /// 的 `setState` 不会重建这里；宽高比相同的两条视频连 [_VideoPlayer] 的
  /// 比例重建也不会发生。只订阅条目身份与地址，进度 tick 不触发重建。
  void _listenToCurrentItem() {
    _currentItemSubscription = widget.controller.states
        .map(
          (state) =>
              (state.currentItemId, widget.controller.currentStream?.videoUrl),
        )
        .distinct()
        .listen((_) {
          if (mounted) setState(() {});
        });
  }

  /// 当前实际在播的流。
  ///
  /// 队列切到其他条目后父级不会重建本组件，[QualityPickerChip.stream] 仍停在
  /// 起播条目；画质选项与「是否已是目标档」必须读控制器的当前条目，否则会按
  /// 上一条的档位提前返回或列出上一条的档位。
  MediaStream get _activeStream => widget.controller.isQueueActive
      ? widget.controller.currentStream ?? widget.stream
      : widget.stream;

  /// 当前播放的队列条目；单条播放、无队列或下标越界时为 null。
  PlaybackQueueItem? _currentQueueItem() {
    final controller = widget.controller;
    if (!controller.isQueueActive) return null;
    final items = controller.queueItems;
    final index = controller.state.currentIndex;
    if (index < 0 || index >= items.length) return null;
    return items[index];
  }

  /// 分 P 序号只属于路由视频，队列播到其他条目时不能套用。
  int? _pageIndexForItem(PlaybackQueueItem? item) =>
      item == null || item.videoId == widget.routeVideoId
      ? widget.pageIndex
      : null;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final currentLabel = _currentLabel(l10n);
    final qualityLabel = l10n?.qualitySelect ?? 'Quality';

    return QualityChip(
      label: qualityLabel,
      currentLabel: currentLabel,
      isBusy: _switching,
      minTapTargetHeight: widget.minTapTargetHeight,
      onOpen: () => _showQualityPicker(context),
    );
  }

  /// 当前档标签：与候选项取同一来源，保证列表标记与按钮文案一致。
  String _currentLabel(AppLocalizations? l10n) {
    final height = _activeStream.height;
    if (height == null) return l10n?.auto ?? 'Auto';
    final qualityLabel = _activeStream.qualityLabel;
    if (qualityLabel != null && qualityLabel.isNotEmpty) return qualityLabel;
    return _heightLabel(height);
  }

  /// 高度 → 标签：先查候选列表里同高度的条目，取不到用 `{height}P`。
  String _heightLabel(int height) {
    for (final option in _activeStream.alternatives) {
      if (option.height == height) return option.label;
    }
    return '${height}P';
  }

  /// 弹窗里要列的全部档位：当前档 + 候选，按高度降序。
  ///
  /// 列表行只展示标签、码率，必要时补编码/帧率。同一档位可能在候选里重复
  /// 出现（实测一个视频有三行「流畅 360P 0.2 Mbps」），码率经一位小数格式化
  /// 后相同、且编码与帧率也相同的行对用户完全不可区分，因此按「渲染结果」
  /// 去重；若重复项里包含当前在播的那一档，保留它，保证勾选标记落在正确行。
  List<MediaQualityOption> get _allOptions {
    final stream = _activeStream;
    final height = stream.height;
    final current = height == null
        ? null
        : MediaQualityOption(
            height: height,
            label: _currentLabel(AppLocalizations.of(context)),
            streamId: stream.streamId,
            bitrate: stream.bitrate,
            codecs: stream.codecs,
            frameRate: stream.frameRate,
          );
    final options = <MediaQualityOption>[...stream.alternatives];
    if (current != null) options.add(current);
    options.sort(_compareOptions);

    final deduped = <MediaQualityOption>[];
    final indexByRenderedRow = <String, int>{};
    for (final option in options) {
      final key = _renderedRowKey(option);
      final existingIndex = indexByRenderedRow[key];
      if (existingIndex == null) {
        indexByRenderedRow[key] = deduped.length;
        deduped.add(option);
      } else if (_isCurrent(option) && !_isCurrent(deduped[existingIndex])) {
        deduped[existingIndex] = option;
      }
    }
    // 替换成当前档可能改变该行的高度，去重后重新排序。
    deduped.sort(_compareOptions);
    return deduped;
  }

  /// 高度降序；同高度按码率降序，让高码率档排在前面且顺序稳定。
  static int _compareOptions(MediaQualityOption a, MediaQualityOption b) {
    final byHeight = (b.height ?? 0).compareTo(a.height ?? 0);
    if (byHeight != 0) return byHeight;
    return (b.bitrate ?? 0).compareTo(a.bitrate ?? 0);
  }

  /// 一行实际渲染出来的内容：标签 + 码率文案 + 编码 + 帧率。
  ///
  /// 码率取格式化后的文案而不是原始值：119861 与 105025 都显示为
  /// 「0.1 Mbps」，用原始值做键会让两行看起来一样的选项同时留下。
  static String _renderedRowKey(MediaQualityOption option) => [
    option.label,
    _bitrateLabel(option.bitrate) ?? '',
    _codecLabel(option.codecs) ?? '',
    option.frameRate?.trim() ?? '',
  ].join('\u0000');

  static String? _bitrateLabel(int? bitrate) =>
      bitrate == null ? null : '${(bitrate / 1000000).toStringAsFixed(1)} Mbps';

  /// 编码标识归一成用户认得的名字；未知编码原样显示。
  static String? _codecLabel(String? codecs) {
    final value = codecs?.trim();
    if (value == null || value.isEmpty) return null;
    final lower = value.toLowerCase();
    if (lower.startsWith('avc') || lower.startsWith('h264')) return 'AVC';
    if (lower.startsWith('hev') ||
        lower.startsWith('hvc') ||
        lower.startsWith('h265')) {
      return 'HEVC';
    }
    if (lower.startsWith('av01') || lower.startsWith('av1')) return 'AV1';
    return value;
  }

  static String? _frameRateLabel(String? frameRate) {
    final value = frameRate?.trim();
    if (value == null || value.isEmpty) return null;
    return '$value fps';
  }

  /// 行副标题：码率必显；同一标签有多行时再补编码与帧率，用来区分同高度
  /// 的多路流。
  static String? _optionSubtitle(
    MediaQualityOption option, {
    required bool distinguish,
  }) {
    final bitrate = _bitrateLabel(option.bitrate);
    final codec = distinguish ? _codecLabel(option.codecs) : null;
    final fps = distinguish ? _frameRateLabel(option.frameRate) : null;
    final parts = <String>[?bitrate, ?codec, ?fps];
    return parts.isEmpty ? null : parts.join(' | ');
  }

  void _showQualityPicker(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final options = _allOptions;
    final currentHeight = _activeStream.height;
    // 菜单里的档位属于打开时的这条；自动播到下一条后不能把旧档位套上去。
    final shownItem = _currentQueueItem();
    final labelCounts = <String, int>{};
    for (final option in options) {
      labelCounts.update(option.label, (count) => count + 1, ifAbsent: () => 1);
    }

    showModalBottomSheet<void>(
      context: context,
      builder: (sheetContext) {
        return SafeArea(
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                // 与 Material ListTile 的固定内容内边距对齐，不随布局尺度缩放（R2.4）。
                padding: EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: $styles.insets.sm,
                ),
                child: Text(
                  l10n?.qualitySelect ?? 'Quality',
                  style: $styles.text.bodySmallBold,
                ),
              ),
              if (options.isEmpty)
                ListTile(
                  title: Text(
                    l10n?.singleQualityOnly ?? 'Only one quality available',
                  ),
                ),
              for (final option in options)
                _optionTile(
                  sheetContext: sheetContext,
                  option: option,
                  selected: _isCurrent(option, fallbackHeight: currentHeight),
                  subtitle: _optionSubtitle(
                    option,
                    distinguish: (labelCounts[option.label] ?? 0) > 1,
                  ),
                  shownItem: shownItem,
                ),
            ],
          ),
        );
      },
    );
  }

  /// 一档画质。选中态、副标题与读屏语义由 [QualityOptionTile] 统一。
  Widget _optionTile({
    required BuildContext sheetContext,
    required MediaQualityOption option,
    required bool selected,
    required String? subtitle,
    required PlaybackQueueItem? shownItem,
  }) => QualityOptionTile(
    label: option.label,
    subtitle: subtitle,
    selected: selected,
    onSelected: () {
      Navigator.of(sheetContext).pop();
      _applyQuality(option, shownItem: shownItem);
    },
  );

  /// 以目标高度重新解析地址，重开播放器并续接当前进度。
  ///
  /// 队列播放时只作用于当前条目：按该条目的 id 解析，再原地替换它的地址，
  /// 其余条目与播放位置都保留。走单条路径会按路由视频重开，把追加进来的
  /// 队列一起换掉。
  Future<void> _applyQuality(
    MediaQualityOption option, {
    PlaybackQueueItem? shownItem,
  }) async {
    final controller = widget.controller;
    final queueItem = _currentQueueItem();
    if (controller.isQueueActive && queueItem == null) return;
    // 菜单打开后自动播到了下一条：选项属于上一条，不能把它的档位套到新条目。
    if (controller.isQueueActive &&
        shownItem != null &&
        shownItem.id != queueItem?.id) {
      return;
    }
    if (_isCurrent(option)) return;

    // 队列播放时只认当前条目：解析不到条目就什么都不做，退回路由视频的单条
    // 路径会重开整条播放列表，把队列一起换掉。
    final videoId = controller.isQueueActive
        ? queueItem?.videoId
        : context.read<VideoBloc>().state.videoDetail?.video.id;
    if (videoId == null) return;

    setState(() => _switching = true);
    try {
      final repository = context.read<VideoDetailRepository>();
      final result = await repository.getMediaStream(
        videoId,
        preferHeight: option.height,
        preferStreamId: option.streamId,
        pageIndex: _pageIndexForItem(queueItem),
      );
      if (!mounted) return;
      switch (result) {
        case Success(:final success):
          // 解析期间用户可能追加了视频并激活了队列：此时仍按单条发状态会让
          // 播放层重开单条流，把刚追加的条目清空，所以按解析时那条视频找回
          // 队列条目原地替换。
          final target =
              queueItem ??
              (controller.isQueueActive ? _queueItemForVideo(videoId) : null);
          if (target == null && controller.isQueueActive) break;
          if (target != null) {
            // 解析期间队列可能已经切走：按控制器分配的稳定条目 id 找回目标，
            // 同一条视频可能在队列里出现多次。
            final index = controller.queueItems.indexWhere(
              (candidate) => candidate.id != null
                  ? candidate.id == target.id
                  : identical(candidate, target),
            );
            if (index < 0) break;
            // 替换当前条目时控制器会按新地址重开并续接播放位置。
            await controller.replaceQueueItemStream(
              index,
              success,
              itemId: target.id,
              expectedStreamUrl: target.stream.videoUrl,
            );
          } else {
            // 续接：由 _VideoSurface 在收到新状态后统一重开播放器，避免这里
            // 先 open 一次、状态更新触发 didUpdateWidget 又 open 一次。
            controller.restorePositionSeconds =
                controller.state.position.inSeconds;
            context.read<VideoBloc>().add(MediaStreamChanged(success));
          }
          _persistDefaultQuality(option);
        case Error():
          break;
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _switching = false);
    }
  }

  /// 队列里属于 [videoId] 的条目：优先当前条目，其次按顺序找第一条。
  PlaybackQueueItem? _queueItemForVideo(String videoId) {
    final items = widget.controller.queueItems;
    final index = widget.controller.state.currentIndex;
    if (index >= 0 && index < items.length && items[index].videoId == videoId) {
      return items[index];
    }
    for (final item in items) {
      if (item.videoId == videoId) return item;
    }
    return null;
  }

  /// 档位是否就是当前在播的那一档。
  ///
  /// 有源侧 id 时按 id 比：同高度可能有多个码率，只看高度会把两档当成一档。
  bool _isCurrent(MediaQualityOption option, {int? fallbackHeight}) {
    final stream = _activeStream;
    if (option.streamId != null && stream.streamId != null) {
      return option.streamId == stream.streamId;
    }
    final height = option.height;
    return height == (fallbackHeight ?? stream.height);
  }

  /// 把选中的整档记为默认画质。无 PreferencesDataSource 注入时跳过。
  ///
  /// id 与高度都写：id 用于精确匹配，高度留给源不认得该 id 的情况。
  void _persistDefaultQuality(MediaQualityOption option) {
    try {
      final preferences = context.read<PreferencesDataSource>();
      preferences.set(PreferencesKey.preferredQualityHeight, option.height);
      preferences.set(PreferencesKey.preferredQualityStreamId, option.streamId);
    } catch (_) {}
  }
}
