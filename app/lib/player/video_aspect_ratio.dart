import 'dart:async';

import 'package:media_kit/media_kit.dart';

/// 当前媒体的显示宽高比。
///
/// 来源是播放器解出的视频尺寸（含旋转），未知时为 null。竖屏/方形投稿的
/// 容器比例必须由它决定，写死 16:9 会让画面缩成容器里的一小块。
final class VideoAspectRatioTracker() {
  final StreamController<double?> _controller =
      StreamController<double?>.broadcast();
  double? _ratio;
  bool _accepting = true;

  /// 当前比例，未知时为 null。
  double? get ratio => _ratio;

  /// 比例变化流；只在比例真的变化时发事件。
  Stream<double?> get changes => _controller.stream;

  /// 是否接受播放器上报的尺寸。
  bool get isAccepting => _accepting;

  /// 开始接受上报。
  void accept() => _accepting = true;

  /// 停止接受上报。
  ///
  /// 换源期间播放器仍可能把上一条媒体解出的尺寸发过来；那些事件不带媒体
  /// 身份，只能在装载窗口内一律丢掉，否则上一条的形状会盖住这一条。
  void ignore() => _accepting = false;

  /// 记录播放器上报的尺寸或比例。
  ///
  /// `dw`/`dh` 是已按像素宽高比校正的显示尺寸，但**不含**旋转：竖拍视频
  /// 以 1920×1080 编码 + `rotate: 90` 到达时，画面实际是竖的，容器比例得
  /// 跟着换向，否则播放器会把竖画面塞进横容器。
  void update(VideoParams params) {
    if (!_accepting) return;
    final width = params.dw ?? params.w;
    final height = params.dh ?? params.h;
    final quarterTurn = (params.rotate ?? 0).abs() % 180 == 90;
    final double? ratio;
    if (width != null && height != null && width > 0 && height > 0) {
      ratio = quarterTurn ? height / width : width / height;
    } else {
      final declared = params.aspect;
      // 只有比例没有尺寸时，旋转信息同样要生效：竖拍视频的声明比例是横的。
      ratio = declared == null || declared <= 0
          ? null
          : (quarterTurn ? 1 / declared : declared);
    }
    if (ratio == null || ratio == _ratio) return;
    _ratio = ratio;
    if (!_controller.isClosed) _controller.add(ratio);
  }

  /// 清空比例：上一条视频的形状不能留给下一条。
  ///
  /// 播放器解出新尺寸之前订阅者回落到 16:9。
  void reset() {
    if (_ratio == null) return;
    _ratio = null;
    if (!_controller.isClosed) _controller.add(null);
  }

  /// 释放变化流。
  Future<void> dispose() => _controller.close();
}
