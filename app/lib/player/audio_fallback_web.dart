import 'package:media_kit/media_kit.dart';

/// Web 端没有 mpv 选项可设，也没有独占音频设备，兜底无事可做。
Future<void> applyAudioFallback(Player player, String option) async {}
