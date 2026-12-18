import 'package:media_kit/media_kit.dart';

/// 让 mpv 在打不开音频设备时退回空音频输出。
///
/// 默认行为是整次播放判为失败：没有声卡、PipeWire 未运行、独占设备被占用
/// 都会命中，而视频轨本来可以正常解码。不设这一项时用户看到的是
/// 「视频加载失败」，画面其实可播。
///
/// 注入的播放器实现不一定是 mpv，`setProperty` 只存在于 [NativePlayer]。
Future<void> applyAudioFallback(Player player, String option) async {
  final platform = player.platform;
  if (platform is! NativePlayer) return;
  await platform.setProperty(option, 'yes');
}
