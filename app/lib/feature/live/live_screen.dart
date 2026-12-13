import 'dart:async';

import 'package:data/data.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/design.dart';
import '../../l10n/localization_file/app_localizations.dart';
import '../../main.dart';
import '../video/player/media_playback_controller.dart';
import 'bloc/live_bloc.dart';
import 'bloc/providers.dart';
import 'widgets/live_screen_body.dart';
import 'widgets/live_visibility_reporter.dart';

export 'widgets/live_player_area.dart' show buildLiveVideoSurface;

/// 直播页：房间信息头 + media_kit 播放器。
///
/// 直播不做队列、不做进度、不做弹幕（直播无续播语义）。
/// 播放器不复用 [VideoPlayer]：后者绑定 [VideoBloc]，直播页用独立的
/// [LiveBloc] + [MediaPlaybackController]，仅保留播放/暂停/全屏三件事。
class const LiveScreen({
  super.key,
  final VoidCallback? onBackClick,
  final MediaPlaybackController? playbackController,

  /// 替换原生 video surface，widget 测试用它避开平台纹理。
  final Widget Function(
    BuildContext context,
    MediaPlaybackController controller,
  )?
  surfaceBuilder,
  required final String roomId,
}) extends StatefulWidget {
  @override
  State<LiveScreen> createState() => _LiveScreenState();
}

class _LiveScreenState() extends State<LiveScreen> {
  MediaPlaybackController? _playback;
  bool _fullscreen = false;
  MediaStream? _openedStream;

  @override
  void initState() {
    super.initState();
    _playback = widget.playbackController ?? MediaPlaybackController();
  }

  @override
  void dispose() {
    // 带着横屏设置离开会把整个应用留在横屏，离开时必须还原。
    if (_fullscreen) unawaited(_restorePortrait());
    if (widget.playbackController == null) {
      unawaited(_playback?.dispose());
    }
    super.dispose();
  }

  Future<void> _toggleFullscreen() async {
    setState(() => _fullscreen = !_fullscreen);
    if (_fullscreen) {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      await _restorePortrait();
    }
  }

  Future<void> _restorePortrait() async {
    await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  void _openStream(MediaStream stream, {String? title, String? creatorName}) {
    // 流地址对象变化才重新 open：初始加载与切清晰度都走这里；同一对象
    // 重复发射（如详情加载）不重复 open，避免打断当前播放。
    if (_openedStream == stream) return;
    _openedStream = stream;
    unawaited(
      _playback!.open(
        stream,
        videoId: widget.roomId,
        title: title,
        creatorName: creatorName,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final roomIdNum = int.tryParse(widget.roomId) ?? 0;

    return MultiBlocProvider(
      providers: getLiveBlocProviders(context, roomId: roomIdNum),
      child: Scaffold(
        backgroundColor: $styles.colors.surfaceContainerHighest,
        // 全屏播放时让出 AppBar 的竖向空间，退出全屏后恢复。
        appBar: _fullscreen
            ? null
            : AppBar(
                automaticallyImplyLeading: false,
                leading: widget.onBackClick == null
                    ? null
                    : IconButton(
                        onPressed: widget.onBackClick,
                        tooltip: l10n.back,
                        icon: const Icon(AppIcons.back, size: 18),
                      ),
                title: Text(l10n.liveScreenTitle),
              ),
        body: LiveVisibilityReporter(
          child: BlocConsumer<LiveBloc, LiveState>(
            listener: (context, state) {
              // 流地址就绪或变化时开播放器（初始加载与切清晰度）。
              if (state.mediaStream != null) {
                _openStream(
                  state.mediaStream!,
                  title: state.roomDetail?.title,
                  creatorName: state.roomDetail?.anchorName,
                );
              }
            },
            builder: (context, state) => LiveScreenBody(
              state: state,
              roomId: roomIdNum,
              controller: _playback!,
              fullscreen: _fullscreen,
              surfaceBuilder: widget.surfaceBuilder,
              onToggleFullscreen: _toggleFullscreen,
              onRetryRoom: () =>
                  context.read<LiveBloc>().add(LoadLiveRoomDetail(roomIdNum)),
              onRetryStream: () =>
                  context.read<LiveBloc>().add(LoadLiveStream(roomIdNum)),
            ),
          ),
        ),
      ),
    );
  }
}
