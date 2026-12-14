import 'package:data/data.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';

import 'media_edl.dart';

/// 原生播放器的所有者：创建、媒体构造、传输命令与释放。
///
/// 控制器只编排「什么时候播什么」；播放器资源、EDL 地址构造和 mpv 选项
/// 集中在这里，播放器生命周期不再散落在状态逻辑中。
final class PlaybackTransport([PlatformPlayer? platformPlayer]) {
  /// 测试注入的播放器实现，为 null 时用真实的原生播放器。
  final PlatformPlayer? _platformPlayer = platformPlayer;

  /// 惰性建 Player：原生库须先初始化，故由 [_createPlayer] 承担。
  late final Player _player = _createPlayer(_platformPlayer);

  /// 原生播放器是否已被访问过（late final 首次取值即初始化）。
  ///
  /// 供 [dispose] 判断是否需要释放：无头测试里从不打开媒体时不该拉起原生库。
  bool _touched = false;

  /// 视频渲染控制器，交给 `Video` 组件使用。
  late final VideoController videoController = VideoController(_instance);

  /// 播放器选项只设置一次；重复 open 不必再发一遍。
  Future<void>? _audioFallbackFuture;

  static const _audioFallbackOption = 'audio-fallback-to-null';

  Player get _instance {
    _touched = true;
    return _player;
  }

  /// 原生播放器是否已被创建。
  bool get isTouched => _touched;

  /// 播放器事件流。
  PlayerStream get stream => _instance.stream;

  static Player _createPlayer(PlatformPlayer? platformPlayer) {
    if (platformPlayer != null) return Player(platformPlayer: platformPlayer);
    MediaKit.ensureInitialized();
    return Player();
  }

  /// 把一条媒体拼成播放器可打开的 [Media]。
  ///
  /// [itemId] 写进 [Media.extras]：播放器发出的 playlist 事件因此自带条目
  /// 身份，删除或拖拽前面的条目后也能找回当前条目。
  Media mediaOf(MediaStream stream, String itemId) => Media(
    MediaEdl.uriOf(stream),
    httpHeaders: stream.headers,
    extras: {'itemId': itemId},
  );

  /// 打开一条媒体或整条播放列表。
  Future<void> open(Playable playable) async {
    await _applyAudioFallback();
    await _instance.open(playable);
  }

  /// 暂停。
  Future<void> pause() => _instance.pause();

  /// 继续播放。
  Future<void> play() => _instance.play();

  /// 播放与暂停互切。
  Future<void> playOrPause() => _instance.playOrPause();

  /// 跳转到指定位置。
  Future<void> seek(Duration position) => _instance.seek(position);

  /// 设置音量，取值 0 到 1。
  ///
  /// 播放器库的量程是 0 到 100，此处对外用 0 到 1 并在转发前换算。
  Future<void> setVolume(double volume) => _instance.setVolume(volume * 100);

  /// 设置播放速率，1.0 为正常速度。
  Future<void> setRate(double rate) => _instance.setRate(rate);

  /// 跳到下一条。
  Future<void> next() => _instance.next();

  /// 跳到上一条。
  Future<void> previous() => _instance.previous();

  /// 跳到播放列表中的指定序号。
  Future<void> jump(int index) => _instance.jump(index);

  /// 设置播放列表模式。
  Future<void> setPlaylistMode(PlaylistMode mode) =>
      _instance.setPlaylistMode(mode);

  /// 向播放列表追加一条媒体。
  Future<void> add(Media media) => _instance.add(media);

  /// 移除播放列表中指定序号的条目。
  Future<void> remove(int index) => _instance.remove(index);

  /// 移动播放列表条目。
  Future<void> move(int from, int to) => _instance.move(from, to);

  /// 释放原生播放器资源；从未创建过时不做事。
  Future<void> dispose() async {
    if (!_touched) return;
    await _player.dispose();
  }

  /// 让 mpv 在打不开音频设备时退回空音频输出。
  ///
  /// 默认行为是整次播放判为失败：没有声卡、PipeWire 未运行、独占设备被占用
  /// 都会命中，而视频轨本来可以正常解码。不设这一项时用户看到的是
  /// 「视频加载失败」，画面其实可播。
  Future<void> _applyAudioFallback() =>
      _audioFallbackFuture ??= _setAudioFallback();

  Future<void> _setAudioFallback() async {
    final platform = _instance.platform;
    if (platform is! NativePlayer) return;
    await platform.setProperty(_audioFallbackOption, 'yes');
  }
}
