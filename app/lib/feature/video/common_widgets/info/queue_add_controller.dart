import 'package:material_ui/material_ui.dart';

import '../../../../data/repository/video_detail_repository.dart';
import '../../../../player/media_playback_controller.dart';

/// 页面级的播放队列"加入队列"动作。
///
/// 由 [VideoScreen] 通过 [QueueAddController] 提供：把 [videoId] 经
/// [VideoDetailRepository.getMediaStream] 解析为 [MediaStream] 后追加到
/// [MediaPlaybackController] 的队列末尾。解析失败返回 false，调用方
/// 自行提示。无 controller（未进入播放会话）时"加入队列"按钮隐藏。
typedef AddVideoToQueue = Future<bool> Function(
  String videoId,
  VideoDetailRepository repository,
  MediaPlaybackController controller,
);

class const QueueAddController({
  required final AddVideoToQueue addVideoToQueue,
  required super.child,
  super.key,
}) extends InheritedWidget {
  @override
  bool updateShouldNotify(QueueAddController oldWidget) =>
      addVideoToQueue != oldWidget.addVideoToQueue;
}

extension QueueAddControllerX on BuildContext {
  /// 向上查找 [QueueAddController]，未提供时为 null（"加入队列"按钮隐藏）。
  QueueAddController? get queueAddController =>
      dependOnInheritedWidgetOfExactType<QueueAddController>();
}
