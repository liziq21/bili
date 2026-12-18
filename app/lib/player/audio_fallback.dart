/// 音频设备不可用时的兜底设置，按平台选择实现。
///
/// Web 播放器是 HTML video 元素，没有 mpv 选项可设，也没有独占音频设备，
/// 因此 Web 实现是空操作；原生实现才会设置 mpv 选项。
library;

export 'audio_fallback_web.dart'
    if (dart.library.io) 'audio_fallback_native.dart';
