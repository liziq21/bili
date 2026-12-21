import 'dart:async';

import 'package:app/player/media_playback_controller.dart';
import 'package:app/player/playback_error.dart';
import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:media_kit/media_kit.dart';

/// 只实现被观察的那几个流的假播放器。
///
/// 播放器库以「事件流」而非轮询状态的方式通知变化，故测试要复现真实的
/// 事件序列——包括某些状态变化**不会**再次发事件这一点。
// ignore_for_file: close_sinks

class _FakePlatformPlayer() extends Fake implements PlatformPlayer {
  this {
    // 位置参数顺序取自 PlayerStream 构造器签名，未被观察的流给空流。
    stream = PlayerStream(
      _playlist.stream,
      _playing.stream,
      _completed.stream,
      _position.stream,
      _duration.stream,
      _volume.stream,
      _rate.stream,
      _pitch.stream,
      _buffering.stream,
      _bufferingPercentage.stream,
      _buffer.stream,
      _playlistMode.stream,
      _shuffle.stream,
      _audioParams.stream,
      _videoParams.stream,
      _audioBitrate.stream,
      _audioDevice.stream,
      _audioDevices.stream,
      _track.stream,
      _tracks.stream,
      _width.stream,
      _height.stream,
      _subtitle.stream,
      _log.stream,
      _error.stream,
    );
  }

  final _playlist = StreamController<Playlist>.broadcast();
  final _playing = StreamController<bool>.broadcast();
  final _completed = StreamController<bool>.broadcast();
  final _position = StreamController<Duration>.broadcast();
  final _duration = StreamController<Duration>.broadcast();
  final _volume = StreamController<double>.broadcast();
  final _rate = StreamController<double>.broadcast();
  final _pitch = StreamController<double>.broadcast();
  final _buffering = StreamController<bool>.broadcast();
  final _buffer = StreamController<Duration>.broadcast();
  final _bufferingPercentage = StreamController<double>.broadcast();
  final _playlistMode = StreamController<PlaylistMode>.broadcast();
  final _shuffle = StreamController<bool>.broadcast();
  final _audioParams = StreamController<AudioParams>.broadcast();
  final _videoParams = StreamController<VideoParams>.broadcast();
  final _audioBitrate = StreamController<double?>.broadcast();
  final _audioDevice = StreamController<AudioDevice>.broadcast();
  final _audioDevices = StreamController<List<AudioDevice>>.broadcast();
  final _track = StreamController<Track>.broadcast();
  final _tracks = StreamController<Tracks>.broadcast();
  final _width = StreamController<int?>.broadcast();
  final _height = StreamController<int?>.broadcast();
  final _subtitle = StreamController<List<String>>.broadcast();
  final _log = StreamController<PlayerLog>.broadcast();
  final _error = StreamController<String>.broadcast();

  @override
  late PlayerState state;

  @override
  late PlayerStream stream;

  /// 记录收到的音量，换算前的原值。
  final List<double> volumeCalls = [];

  /// 记录收到的播放速率。
  final List<double> rateCalls = [];

  /// 记录收到的媒体地址。
  final List<String> openedUris = [];

  void Function()? onOpen;

  /// 记录收到的请求头。
  final List<Map<String, String>> openedHeaders = [];

  /// 投喂播放开关变化。
  void emitPlaying(bool value) => _playing.add(value);

  /// 投喂缓冲开关变化。
  void emitBuffering(bool value) => _buffering.add(value);

  /// 投喂播放位置变化。
  void emitPosition(Duration value) => _position.add(value);

  /// 投喂媒体时长变化。
  void emitDuration(Duration value) => _duration.add(value);

  /// 投喂播放器解出的视频尺寸。
  void emitVideoParams(VideoParams value) => _videoParams.add(value);

  /// 投喂播放速率变化。
  void emitRate(double value) => _rate.add(value);

  /// 投喂播放错误。
  void emitError(String value) => _error.add(value);

  /// 投喂队列变化。
  void emitPlaylist(Playlist value) => _playlist.add(value);

  /// 投喂队列模式变化。
  void emitPlaylistMode(PlaylistMode value) => _playlistMode.add(value);

  /// 记录收到的队列。
  final List<Playlist> openedPlaylists = [];

  /// 记录单条打开的媒体，用于断言播放器侧拿到的条目身份。
  final List<Media> openedMedias = [];

  /// 非空时 [add] 会等它完成，用来把追加卡在播放器调用中间。
  Completer<void>? addGate;

  /// `restorePositionSeconds` 的落点：队列与单条都经这里 seek。
  final List<Duration> seekCalls = [];

  @override
  Future<void> seek(Duration position) async => seekCalls.add(position);

  /// 记录收到的跳转、追加、移除、移动、模式设置调用。
  final List<int> nextCalls = [];
  final List<int> previousCalls = [];
  final List<int> jumpCalls = [];
  final List<Media> addedMedias = [];
  final List<int> removedIndexes = [];
  final List<({int from, int to})> movedItems = [];
  final List<PlaylistMode> setPlaylistModeCalls = [];

  @override
  Future<void> open(
    Playable playable, {
    bool play = true,
    bool synchronized = true,
  }) async {
    onOpen?.call();
    if (playable is Media) {
      openedMedias.add(playable);
      openedUris.add(playable.uri);
      openedHeaders.add(playable.httpHeaders ?? const {});
    } else if (playable is Playlist) {
      openedPlaylists.add(playable);
      for (final media in playable.medias) {
        openedUris.add(media.uri);
        openedHeaders.add(media.httpHeaders ?? const {});
      }
    }
  }

  @override
  Future<void> setVolume(double volume, {bool synchronized = true}) async {
    volumeCalls.add(volume);
  }

  @override
  Future<void> setRate(double rate, {bool synchronized = true}) async {
    rateCalls.add(rate);
  }

  @override
  Future<void> next() async => nextCalls.add(0);

  @override
  Future<void> previous() async => previousCalls.add(0);

  @override
  Future<void> jump(int index) async => jumpCalls.add(index);

  @override
  Future<void> add(Media media) async {
    final gate = addGate;
    if (gate != null) await gate.future;
    addedMedias.add(media);
  }

  @override
  Future<void> remove(int index) async => removedIndexes.add(index);

  @override
  Future<void> move(int from, int to) async =>
      movedItems.add((from: from, to: to));

  @override
  Future<void> setPlaylistMode(PlaylistMode mode) async =>
      setPlaylistModeCalls.add(mode);

  @override
  Future<void> dispose() async {
    for (final controller in <StreamController<dynamic>>[
      _playlist,
      _playing,
      _completed,
      _position,
      _duration,
      _volume,
      _rate,
      _pitch,
      _buffering,
      _buffer,
      _bufferingPercentage,
      _playlistMode,
      _shuffle,
      _audioParams,
      _videoParams,
      _audioBitrate,
      _audioDevice,
      _audioDevices,
      _track,
      _tracks,
      _width,
      _height,
      _subtitle,
      _log,
      _error,
    ]) {
      await controller.close();
    }
  }
}

/// 播放列表里各条目的地址，按播放顺序。
List<String> _urisOf(Playlist playlist) => [
  for (final media in playlist.medias) media.uri,
];

/// 收集状态流，供断言用。
class _Recorder() {
  final List<PlaybackState> states = [];
  late final StreamSubscription<PlaybackState> _subscription;

  void attach(Stream<PlaybackState> stream) {
    _subscription = stream.listen(states.add);
  }

  PlaybackState get last => states.last;

  Future<void> close() => _subscription.cancel();
}

void main() {
  late _FakePlatformPlayer fake;
  late MediaPlaybackController controller;
  late _Recorder recorder;

  setUp(() {
    fake = _FakePlatformPlayer();
    controller = MediaPlaybackController(fake);
    recorder = _Recorder()..attach(controller.states);
  });

  tearDown(() async {
    await recorder.close();
    await controller.dispose();
  });

  group('video aspect ratio', () {
    test('a portrait video reports its own shape', () async {
      await controller.open(
        MediaStream(videoUrl: 'https://cdn.example.com/1.m4s'),
      );
      fake.emitVideoParams(const VideoParams(w: 1080, h: 1920));
      await pumpEventQueue();

      expect(controller.videoAspectRatio, closeTo(1080 / 1920, 0.0001));
    });

    test('rotation metadata turns the shape a quarter turn', () async {
      await controller.open(
        MediaStream(videoUrl: 'https://cdn.example.com/1.m4s'),
      );
      // 竖拍视频以横尺寸编码 + rotate: 90 到达。
      fake.emitVideoParams(const VideoParams(w: 1920, h: 1080, rotate: 90));
      await pumpEventQueue();

      expect(controller.videoAspectRatio, closeTo(1080 / 1920, 0.0001));
    });

    test(
      'a declared aspect without sizes still follows the rotation',
      () async {
        await controller.open(
          MediaStream(videoUrl: 'https://cdn.example.com/1.m4s'),
        );
        // 只有 aspect 没有宽高时，声明比例是编码方向（横的）。
        fake.emitVideoParams(const VideoParams(aspect: 16 / 9, rotate: 90));
        await pumpEventQueue();

        expect(controller.videoAspectRatio, closeTo(9 / 16, 0.0001));
      },
    );

    test('opening the next media clears the previous shape', () async {
      await controller.open(
        MediaStream(videoUrl: 'https://cdn.example.com/1.m4s'),
      );
      fake.emitVideoParams(const VideoParams(w: 1080, h: 1920));
      await pumpEventQueue();
      expect(controller.videoAspectRatio, isNotNull);

      final emitted = <double?>[];
      final subscription = controller.videoAspectRatios.listen(emitted.add);
      addTearDown(subscription.cancel);

      await controller.open(
        MediaStream(videoUrl: 'https://cdn.example.com/2.m4s'),
      );
      await pumpEventQueue();

      // 新尺寸到达前回落到占位比例，而不是沿用上一条的竖屏形状。
      expect(controller.videoAspectRatio, isNull);
      expect(emitted, contains(null));
    });

    test('params arriving while a media loads are ignored', () async {
      await controller.open(
        MediaStream(videoUrl: 'https://cdn.example.com/1.m4s'),
      );
      fake.emitVideoParams(const VideoParams(w: 1080, h: 1920));
      await pumpEventQueue();
      final portrait = controller.videoAspectRatio;

      // 换源装载期间到达的尺寸属于上一条媒体，不能覆盖当前形状。
      final opening = controller.open(
        MediaStream(videoUrl: 'https://cdn.example.com/2.m4s'),
      );
      fake.emitVideoParams(const VideoParams(w: 640, h: 480));
      await opening;
      await pumpEventQueue();

      expect(controller.videoAspectRatio, isNull);
      expect(controller.videoAspectRatio, isNot(portrait));
    });
  });

  group('MediaPlaybackController.open', () {
    test(
      'passes the EDL address and the request headers to the player',
      () async {
        await controller.open(
          MediaStream(
            videoUrl: 'https://cdn.example.com/v.m4s',
            audioUrl: 'https://cdn.example.com/a.m4s',
            headers: {'Referer': 'https://www.bilibili.com'},
          ),
        );

        expect(fake.openedUris, hasLength(1));
        expect(fake.openedUris.single, startsWith('edl://'));
        expect(fake.openedUris.single, isNot(contains('\n')));
        expect(
          fake.openedHeaders.single['Referer'],
          'https://www.bilibili.com',
        );
      },
    );

    test(
      'a single-file stream opens the raw address with its headers',
      () async {
        await controller.open(
          MediaStream(
            videoUrl: 'https://live.example.com/room/index.m3u8',
            headers: {'Referer': 'https://live.bilibili.com'},
          ),
        );

        expect(fake.openedUris, hasLength(1));
        // 直播 HLS 是单条 m3u8：不经 EDL，地址原样交给播放器。
        expect(
          fake.openedUris.single,
          'https://live.example.com/room/index.m3u8',
        );
        expect(
          fake.openedHeaders.single['Referer'],
          'https://live.bilibili.com',
        );
      },
    );

    test('the state after opening is reset, not carried over from the previous media', () async {
      await controller.open(
        MediaStream(videoUrl: 'https://cdn.example.com/1.m4s'),
      );
      fake.emitPosition(const Duration(seconds: 30));
      fake.emitDuration(const Duration(minutes: 5));
      fake.emitPlaying(true);
      await pumpEventQueue();

      await controller.open(
        MediaStream(videoUrl: 'https://cdn.example.com/2.m4s'),
      );
      await pumpEventQueue();

      expect(recorder.last.position, Duration.zero);
      expect(recorder.last.duration, Duration.zero);
      expect(recorder.last.isPlaying, isFalse);
    });

    test('opening again clears the error of the previous media', () async {
      await controller.open(
        MediaStream(videoUrl: 'https://cdn.example.com/1.m4s'),
      );
      fake.emitError('403 forbidden');
      await pumpEventQueue();
      expect(recorder.last.error?.message, '403 forbidden');

      await controller.open(
        MediaStream(videoUrl: 'https://cdn.example.com/2.m4s'),
      );
      await pumpEventQueue();

      expect(recorder.last.error, isNull);
    });

    test('strips the signed stream URL from the reported error', () async {
      await controller.open(
        MediaStream(videoUrl: 'https://cdn.example.com/1.m4s'),
      );
      fake.emitError(
        'Failed to open '
        'https://cdn.example.com/live.m3u8?sign=abc&expires=1700&trid=x: '
        'Connection timed out',
      );
      await pumpEventQueue();

      // The UI reads this message, so it must not carry the signature.
      final message = recorder.last.error!.message;
      expect(message, isNot(contains('sign=')));
      expect(message, isNot(contains('cdn.example.com')));
      // Connection failures stay retryable even with media-kit's prefix.
      expect(recorder.last.error!.category, PlaybackErrorCategory.network);
    });

    test('ignores an error emitted while switching media', () async {
      await controller.open(
        MediaStream(videoUrl: 'https://cdn.example.com/1.m4s'),
      );
      fake.onOpen = () => fake.emitError('stale network timeout');

      await controller.open(
        MediaStream(videoUrl: 'https://cdn.example.com/2.m4s'),
      );
      await pumpEventQueue();

      expect(controller.state.error, isNull);
    });
  });

  group('MediaPlaybackController reported playing state', () {
    // 播放器的播放开关在整个缓冲期间不变，因此缓冲结束时其播放状态流
    // 不会再发一次事件。只在缓冲事件里把播放状态置 false，会让状态永久
    // 卡在「未播放」。
    test(
      'recovers to playing when buffering ends without a new playing event',
      () async {
        await controller.open(
          MediaStream(videoUrl: 'https://cdn.example.com/v.m4s'),
        );

        fake.emitPlaying(true);
        await pumpEventQueue();
        expect(recorder.last.isPlaying, isTrue);

        fake.emitBuffering(true);
        await pumpEventQueue();
        expect(recorder.last.isPlaying, isFalse);
        expect(recorder.last.isBuffering, isTrue);

        // 缓冲结束，但播放开关未变，故这里没有新的 playing 事件。
        fake.emitBuffering(false);
        await pumpEventQueue();
        expect(recorder.last.isBuffering, isFalse);
        expect(recorder.last.isPlaying, isTrue);
      },
    );

    test(
      'is not playing while buffering even if the playing switch stays on',
      () async {
        await controller.open(
          MediaStream(videoUrl: 'https://cdn.example.com/v.m4s'),
        );

        fake.emitPlaying(true);
        fake.emitBuffering(true);
        await pumpEventQueue();

        expect(recorder.last.isPlaying, isFalse);
        expect(recorder.last.isBuffering, isTrue);
      },
    );

    test('is not playing when the player is paused', () async {
      await controller.open(
        MediaStream(videoUrl: 'https://cdn.example.com/v.m4s'),
      );

      fake.emitPlaying(true);
      await pumpEventQueue();
      fake.emitPlaying(false);
      await pumpEventQueue();

      expect(recorder.last.isPlaying, isFalse);
    });
  });

  group('MediaPlaybackController error retention', () {
    // 错误是异步抛出的，位置与时长更新仍会持续到达。错误若被这些更新
    // 冲掉，消费者可能永远看不到。
    test('a position update does not erase the error', () async {
      await controller.open(
        MediaStream(videoUrl: 'https://cdn.example.com/v.m4s'),
      );
      fake.emitError('EDL parsing failed');
      await pumpEventQueue();

      fake.emitPosition(const Duration(seconds: 5));
      await pumpEventQueue();

      expect(recorder.last.error?.message, 'EDL parsing failed');
    });

    test('a duration and a buffering update do not erase the error', () async {
      await controller.open(
        MediaStream(videoUrl: 'https://cdn.example.com/v.m4s'),
      );
      fake.emitError('403 forbidden');
      await pumpEventQueue();

      fake.emitDuration(const Duration(minutes: 3));
      fake.emitBuffering(true);
      await pumpEventQueue();

      expect(recorder.last.error?.message, '403 forbidden');
    });
  });

  group('MediaPlaybackController automatic retry', () {
    test('retries network failures with the configured budget', () async {
      final retryFake = _FakePlatformPlayer();
      final retryingController = MediaPlaybackController(
        retryFake,
        const PlaybackRetryPolicy(maxRetries: 2, initialDelay: Duration.zero),
      );
      final stream = MediaStream(videoUrl: 'https://cdn.example.com/v.m4s');
      addTearDown(retryingController.dispose);

      await retryingController.open(stream);
      retryFake.emitError('network timeout');
      await pumpEventQueue();

      expect(retryFake.openedUris, hasLength(2));
      expect(retryingController.state.isRetrying, isTrue);
      expect(retryingController.state.retryAttempt, 1);

      retryFake.emitError('connection reset');
      await pumpEventQueue();
      expect(retryFake.openedUris, hasLength(3));
      expect(retryingController.state.retryAttempt, 2);

      retryFake.emitError('host unreachable');
      await pumpEventQueue();
      expect(retryFake.openedUris, hasLength(3));
      expect(retryingController.state.isRetrying, isFalse);
      expect(
        retryingController.state.error?.category,
        PlaybackErrorCategory.network,
      );
    });

    test('does not automatically retry non-network failures', () async {
      final retryFake = _FakePlatformPlayer();
      final retryingController = MediaPlaybackController(
        retryFake,
        const PlaybackRetryPolicy(maxRetries: 2, initialDelay: Duration.zero),
      );
      final stream = MediaStream(videoUrl: 'https://cdn.example.com/v.m4s');
      addTearDown(retryingController.dispose);

      await retryingController.open(stream);
      retryFake.emitError('decoder rejected codec');
      await pumpEventQueue();

      expect(retryFake.openedUris, hasLength(1));
      expect(
        retryingController.state.error?.category,
        PlaybackErrorCategory.decoder,
      );
      expect(retryingController.state.isRetrying, isFalse);
    });

    test('clears the retry state after playback resumes', () async {
      final retryFake = _FakePlatformPlayer();
      final retryingController = MediaPlaybackController(
        retryFake,
        const PlaybackRetryPolicy(initialDelay: Duration(seconds: 1)),
      );
      final stream = MediaStream(videoUrl: 'https://cdn.example.com/v.m4s');
      addTearDown(retryingController.dispose);

      await retryingController.open(stream);
      retryFake.emitError('network timeout');
      await pumpEventQueue();
      expect(retryingController.state.isRetrying, isTrue);

      retryFake.emitPlaying(true);
      await pumpEventQueue();
      await Future<void>.delayed(const Duration(seconds: 1));
      await pumpEventQueue();

      expect(retryingController.state.error, isNull);
      expect(retryingController.state.isRetrying, isFalse);
      expect(retryingController.state.retryAttempt, 0);
      expect(retryFake.openedUris, hasLength(1));
    });

    test('clears the error after a scheduled retry resumes playback', () async {
      final retryFake = _FakePlatformPlayer();
      final retryingController = MediaPlaybackController(
        retryFake,
        const PlaybackRetryPolicy(initialDelay: Duration(seconds: 1)),
      );
      final stream = MediaStream(videoUrl: 'https://cdn.example.com/v.m4s');
      addTearDown(retryingController.dispose);

      await retryingController.open(stream);
      retryFake.emitError('network timeout');
      await pumpEventQueue();
      // 等待重试期间又来一次不可重试的错误：遮罩切成解码错误，定时器仍在。
      retryFake.emitError('decoder rejected codec');
      await pumpEventQueue();
      expect(retryingController.state.isRetrying, isFalse);

      await Future<void>.delayed(const Duration(seconds: 1));
      await pumpEventQueue();
      expect(retryFake.openedUris, hasLength(2));

      retryFake.emitPlaying(true);
      await pumpEventQueue();

      expect(retryingController.state.error, isNull);
      expect(retryingController.state.isRetrying, isFalse);
      expect(retryingController.state.retryAttempt, 0);
    });

    test('tracks the current stream when a queue item changes', () async {
      final queueFake = _FakePlatformPlayer();
      final queueController = MediaPlaybackController(queueFake);
      final first = MediaStream(videoUrl: 'https://example.com/first.m4s');
      final second = MediaStream(videoUrl: 'https://example.com/second.m4s');
      addTearDown(queueController.dispose);

      await queueController.openQueue([first, second]);
      expect(queueController.currentStream, same(first));

      queueFake.emitPlaylist(
        Playlist([
          Media('https://example.com/first.m4s'),
          Media('https://example.com/second.m4s'),
        ], index: 1),
      );
      await pumpEventQueue();

      expect(queueController.currentStream, same(second));

      await queueController.retry(queueController.currentStream!);
      expect(queueFake.openedUris.last, contains('second.m4s'));
      expect(queueFake.openedPlaylists.last.index, 1);
    });

    test(
      'an index-only playlist event keeps the current stream for retry',
      () async {
        final queueFake = _FakePlatformPlayer();
        final queueController = MediaPlaybackController(
          queueFake,
          const PlaybackRetryPolicy(
            maxRetries: 2,
            initialDelay: Duration(milliseconds: 10),
          ),
        );
        final first = MediaStream(videoUrl: 'https://example.com/first.m4s');
        final second = MediaStream(videoUrl: 'https://example.com/second.m4s');
        addTearDown(queueController.dispose);

        await queueController.openQueueItems([
          PlaybackQueueItem(stream: first, videoId: 'first'),
          PlaybackQueueItem(stream: second, videoId: 'second'),
        ], index: 1);
        final secondId = queueController.queueItems[1].id!;
        final opensBefore = queueFake.openedUris.length;

        queueFake.emitError('network timeout');
        await pumpEventQueue();
        expect(queueController.state.isRetrying, isTrue);

        // 原生播放器先发出「second 现在在下标 0」的事件，本地列表还没删掉
        // 前一条；此时不能按新下标从旧列表读到 first 的流。
        queueFake.emitPlaylist(
          Playlist([
            Media(
              'https://example.com/second.m4s',
              extras: {'itemId': secondId},
            ),
          ], index: 0),
        );
        await pumpEventQueue();
        await Future<void>.delayed(const Duration(milliseconds: 30));

        expect(queueFake.openedUris.length, opensBefore + 2);
        expect(queueFake.openedUris.last, contains('second.m4s'));
      },
    );
  });

  group('MediaPlaybackController.setVolume', () {
    // 播放器库的量程是 0–100，本类对外声明 0–1。
    test('converts the 0-1 input to the 0-100 scale of the player', () async {
      await controller.setVolume(1);
      await controller.setVolume(0.5);
      await controller.setVolume(0);

      expect(fake.volumeCalls, [100.0, 50.0, 0.0]);
    });
  });

  group('MediaPlaybackController.isQueueActive', () {
    test('a single media is not a playback queue', () async {
      await controller.open(
        MediaStream(videoUrl: 'https://cdn.example.com/v.m4s'),
      );

      // 单条 open 也会把当前媒体放进 queueItems，不能用它判断有没有队列。
      expect(controller.queueItems, hasLength(1));
      expect(controller.isQueueActive, isFalse);
    });

    test('opening a queue activates the queue transport', () async {
      await controller.openQueue([
        MediaStream(videoUrl: 'https://cdn.example.com/1.m4s'),
      ]);

      expect(controller.isQueueActive, isTrue);
    });

    test('reopening a single media deactivates the queue again', () async {
      await controller.openQueue([
        MediaStream(videoUrl: 'https://cdn.example.com/1.m4s'),
        MediaStream(videoUrl: 'https://cdn.example.com/2.m4s'),
      ]);

      await controller.open(
        MediaStream(videoUrl: 'https://cdn.example.com/v.m4s'),
      );

      expect(controller.isQueueActive, isFalse);
    });

    test('adding to a single video queue activates the transport', () async {
      await controller.open(
        MediaStream(videoUrl: 'https://cdn.example.com/v.m4s'),
      );

      // 相关视频卡片的「加入队列」走 addToQueue，不经过 openQueueItems。
      await controller.addToQueue(
        MediaStream(videoUrl: 'https://cdn.example.com/next.m4s'),
      );

      expect(controller.queueItems, hasLength(2));
      expect(controller.isQueueActive, isTrue);
    });

    test('removing the last queue item leaves no queue to drive', () async {
      await controller.openQueue([
        MediaStream(videoUrl: 'https://cdn.example.com/1.m4s'),
      ]);

      await controller.removeFromQueue(0);

      expect(controller.queueItems, isEmpty);
      expect(controller.isQueueActive, isFalse);
    });
  });

  group('MediaPlaybackController appended queue', () {
    // 「单条 open + 加入队列」是相关视频卡片形成的队列。它必须与
    // openQueueItems 打开的活动队列走同一套恢复路径，否则一次重试就会把
    // 播放器缩回单条，而本地队列条目还在。
    test('retry reopens every appended item in order', () async {
      await controller.open(
        MediaStream(videoUrl: 'https://cdn.example.com/v.m4s'),
      );
      await controller.addToQueue(
        MediaStream(videoUrl: 'https://cdn.example.com/next.m4s'),
      );

      await controller.retry(controller.currentStream!);

      // 重试必须按队列重开播放列表，而不是把播放器缩回单条。
      expect(fake.openedPlaylists, hasLength(1));
      expect(_urisOf(fake.openedPlaylists.last), [
        'https://cdn.example.com/v.m4s',
        'https://cdn.example.com/next.m4s',
      ]);
      expect(fake.openedPlaylists.last.index, 0);
    });

    test('an automatic retry keeps the appended queue', () async {
      final retryFake = _FakePlatformPlayer();
      final retryingController = MediaPlaybackController(
        retryFake,
        const PlaybackRetryPolicy(maxRetries: 1, initialDelay: Duration.zero),
      );
      addTearDown(retryingController.dispose);
      await retryingController.open(
        MediaStream(videoUrl: 'https://cdn.example.com/v.m4s'),
      );
      await retryingController.addToQueue(
        MediaStream(videoUrl: 'https://cdn.example.com/next.m4s'),
      );

      retryFake.emitError('network timeout');
      await pumpEventQueue();

      expect(retryFake.openedPlaylists, hasLength(1));
      expect(_urisOf(retryFake.openedPlaylists.last), [
        'https://cdn.example.com/v.m4s',
        'https://cdn.example.com/next.m4s',
      ]);
    });

    test('refreshing the current item keeps the appended queue', () async {
      await controller.open(
        MediaStream(videoUrl: 'https://cdn.example.com/v.m4s'),
      );
      await controller.addToQueue(
        MediaStream(videoUrl: 'https://cdn.example.com/next.m4s'),
      );
      final currentId = controller.queueItems.first.id;

      await controller.replaceQueueItemStream(
        0,
        MediaStream(videoUrl: 'https://cdn.example.com/v-480.m4s', height: 480),
        itemId: currentId,
      );

      // 地址刷新同样按活动队列重开：只换当前条目，追加的条目仍在。
      expect(fake.openedPlaylists, hasLength(1));
      expect(_urisOf(fake.openedPlaylists.last), [
        'https://cdn.example.com/v-480.m4s',
        'https://cdn.example.com/next.m4s',
      ]);
      expect(controller.state.currentIndex, 0);
    });

    test('the appended queue reports its length', () async {
      await controller.open(
        MediaStream(videoUrl: 'https://cdn.example.com/v.m4s'),
      );
      await controller.addToQueue(
        MediaStream(videoUrl: 'https://cdn.example.com/next.m4s'),
      );

      expect(controller.state.queueLength, 2);
    });

    test('a single open keeps the item identity the player reports', () async {
      await controller.open(
        MediaStream(videoUrl: 'https://cdn.example.com/v.m4s'),
      );

      // 本地条目、对外状态与播放器条目必须是同一个身份。否则按队列重建播放
      // 列表后，播放器会把同一条当成换条：重置重试预算，并让「播完这条再停」
      // 的睡眠定时提前暂停。
      final itemId = controller.queueItems.single.id;
      expect(controller.state.currentItemId, itemId);
      expect(fake.openedMedias.single.extras?['itemId'], itemId);
    });

    test('a retry keeps the current item identity', () async {
      await controller.open(
        MediaStream(videoUrl: 'https://cdn.example.com/v.m4s'),
      );
      await controller.addToQueue(
        MediaStream(videoUrl: 'https://cdn.example.com/next.m4s'),
      );
      final itemId = controller.state.currentItemId;

      await controller.retry(controller.currentStream!);
      fake.emitPlaylist(
        Playlist([
          Media(
            'https://cdn.example.com/v.m4s',
            extras: {'itemId': controller.queueItems[0].id},
          ),
          Media(
            'https://cdn.example.com/next.m4s',
            extras: {'itemId': controller.queueItems[1].id},
          ),
        ], index: 0),
      );
      await pumpEventQueue();

      expect(controller.state.currentItemId, itemId);
    });

    test('a retry during an in-flight add keeps the appended item', () async {
      await controller.open(
        MediaStream(videoUrl: 'https://cdn.example.com/v.m4s'),
      );
      fake.addGate = Completer<void>();
      final add = controller.addToQueue(
        MediaStream(videoUrl: 'https://cdn.example.com/next.m4s'),
      );
      await pumpEventQueue();

      // 追加还停在播放器调用里：此时重试若按未激活的队列重开单条，追加随后
      // 落到播放器，两边条目数就不一致。重试必须排在队列变更之后。
      final retry = controller.retry(controller.currentStream!);
      fake.addGate!.complete();
      await add;
      await retry;

      expect(_urisOf(fake.openedPlaylists.last), [
        'https://cdn.example.com/v.m4s',
        'https://cdn.example.com/next.m4s',
      ]);
    });

    test('removing the appended item keeps the queue active', () async {
      await controller.open(
        MediaStream(videoUrl: 'https://cdn.example.com/v.m4s'),
      );
      await controller.addToQueue(
        MediaStream(videoUrl: 'https://cdn.example.com/next.m4s'),
      );

      await controller.removeFromQueue(1);

      // 播放器里还剩下一条，队列保持激活：控制行按钮与队列面板按活动队列
      // 呈现，不会因为删掉最后一条追加条目而闪没。
      expect(controller.queueItems, hasLength(1));
      expect(controller.isQueueActive, isTrue);
    });
  });

  group('MediaPlaybackController.openQueue', () {
    test(
      'a queue item error surfaces after the player switches items',
      () async {
        await controller.openQueue([
          MediaStream(videoUrl: 'https://cdn.example.com/1.m4s'),
          MediaStream(videoUrl: 'https://cdn.example.com/2.m4s'),
        ]);
        // 切到第二条会推进 _openGeneration；旧错误订阅若仍按旧 generation
        // 过滤，新条目的错误就被静默丢弃。
        fake.emitPlaylist(
          Playlist([
            Media('https://cdn.example.com/1.m4s'),
            Media('https://cdn.example.com/2.m4s'),
          ], index: 1),
        );
        await pumpEventQueue();
        fake.emitError('HTTP error 403 Forbidden');
        await pumpEventQueue();

        expect(
          recorder.last.error?.category,
          PlaybackErrorCategory.authorization,
        );
      },
    );
    test('switching queue items clears the previous item error', () async {
      await controller.openQueue([
        MediaStream(videoUrl: 'https://cdn.example.com/1.m4s'),
        MediaStream(videoUrl: 'https://cdn.example.com/2.m4s'),
      ]);
      fake.emitError('HTTP error 403 Forbidden');
      await pumpEventQueue();
      expect(
        controller.state.error?.category,
        PlaybackErrorCategory.authorization,
      );

      // 错误属于上一条；切到新条目后不能把旧错误当成新条目的错误去重解流。
      fake.emitPlaylist(
        Playlist([
          Media('https://cdn.example.com/1.m4s'),
          Media('https://cdn.example.com/2.m4s'),
        ], index: 1),
      );
      await pumpEventQueue();

      expect(controller.state.error, isNull);
      expect(controller.state.isRetrying, isFalse);
      expect(controller.state.retryAttempt, 0);
    });
    test('removing an earlier item keeps the current item error', () async {
      await controller.openQueueItems([
        PlaybackQueueItem(
          stream: MediaStream(videoUrl: 'https://cdn.example.com/1.m4s'),
          videoId: 'a',
        ),
        PlaybackQueueItem(
          stream: MediaStream(videoUrl: 'https://cdn.example.com/2.m4s'),
          videoId: 'b',
        ),
      ], index: 1);
      fake.emitError('HTTP error 403 Forbidden');
      await pumpEventQueue();
      expect(
        controller.state.error?.category,
        PlaybackErrorCategory.authorization,
      );

      // 删除前面的条目只会让当前条目下标前移，媒体本身没变；错误属于当前
      // 条目，重试入口不能因此消失。
      final bId = controller.queueItems[1].id!;
      await controller.removeFromQueue(0);
      fake.emitPlaylist(
        Playlist([
          Media('https://cdn.example.com/2.m4s', extras: {'itemId': bId}),
        ], index: 0),
      );
      await pumpEventQueue();

      expect(controller.state.currentIndex, 0);
      expect(
        controller.state.error?.category,
        PlaybackErrorCategory.authorization,
      );
    });
    test(
      'builds an EDL media per queue item and keeps the given order',
      () async {
        await controller.openQueue([
          MediaStream(
            videoUrl: 'https://cdn.example.com/1v.m4s',
            audioUrl: 'https://cdn.example.com/1a.m4s',
            headers: {'Referer': 'https://www.bilibili.com'},
          ),
          // 单文件项不经 EDL，直接使用原始地址。
          MediaStream(videoUrl: 'https://cdn.example.com/2.m4s'),
        ]);

        expect(fake.openedPlaylists, hasLength(1));
        expect(fake.openedPlaylists.single.medias, hasLength(2));
        expect(fake.openedPlaylists.single.index, 0);
        // 音视频分离项拼成 EDL；单文件项保持原始地址。
        expect(fake.openedUris[0], startsWith('edl://'));
        expect(fake.openedUris[1], 'https://cdn.example.com/2.m4s');
        for (final uri in fake.openedUris) {
          expect(uri, isNot(contains('\n')));
        }
        // 队列项的请求头随各自媒体下发，不共用。
        expect(fake.openedHeaders[0]['Referer'], 'https://www.bilibili.com');
        expect(fake.openedHeaders[1], isEmpty);
      },
    );

    test('seeks to the saved position after opening the queue', () async {
      controller.restorePositionSeconds = 42;

      await controller.openQueue([
        MediaStream(videoUrl: 'https://cdn.example.com/1.m4s'),
        MediaStream(videoUrl: 'https://cdn.example.com/2.m4s'),
      ], index: 1);

      // 「播放全部」也要续播：进度在 open 前写入，队列不能吞掉它。
      expect(fake.seekCalls, [const Duration(seconds: 42)]);
      expect(controller.restorePositionSeconds, 0);
    });

    test('passes the requested starting index to the player', () async {
      await controller.openQueue([
        MediaStream(videoUrl: 'https://cdn.example.com/1.m4s'),
        MediaStream(videoUrl: 'https://cdn.example.com/2.m4s'),
      ], index: 1);

      expect(fake.openedPlaylists.single.index, 1);
    });

    test(
      'playlist updates surface as queue length and current index',
      () async {
        await controller.openQueue([
          MediaStream(videoUrl: 'https://cdn.example.com/1.m4s'),
          MediaStream(videoUrl: 'https://cdn.example.com/2.m4s'),
        ]);
        fake.emitPlaylist(
          Playlist([
            Media('https://cdn.example.com/1.m4s'),
            Media('https://cdn.example.com/2.m4s'),
          ], index: 0),
        );
        await pumpEventQueue();
        expect(recorder.last.queueLength, 2);
        expect(recorder.last.currentIndex, 0);

        // 播放器把指针挪到第三条：长度与序号都从 playlist 流流出。
        fake.emitPlaylist(
          Playlist([
            Media('https://cdn.example.com/1.m4s'),
            Media('https://cdn.example.com/2.m4s'),
            Media('https://cdn.example.com/3.m4s'),
          ], index: 2),
        );
        await pumpEventQueue();

        expect(recorder.last.queueLength, 3);
        expect(recorder.last.currentIndex, 2);
      },
    );
  });

  group('MediaPlaybackController queue edits', () {
    test('addToQueue forwards the media with its own headers', () async {
      await controller.addToQueue(
        MediaStream(
          videoUrl: 'https://cdn.example.com/v.m4s',
          headers: {'Referer': 'https://www.bilibili.com'},
        ),
      );

      expect(fake.addedMedias, hasLength(1));
      // 单文件流直接使用原始地址，不再套 EDL。
      expect(fake.addedMedias.single.uri, 'https://cdn.example.com/v.m4s');
      expect(
        fake.addedMedias.single.httpHeaders?['Referer'],
        'https://www.bilibili.com',
      );
    });

    test(
      'removeFromQueue, moveQueueItem and jumps forward the indexes',
      () async {
        await controller.removeFromQueue(2);
        await controller.moveQueueItem(0, 1);
        await controller.jumpTo(3);
        await controller.next();
        await controller.previous();

        expect(fake.removedIndexes, [2]);
        // moveQueueItem 的 `to` 是移除后的最终下标；播放器的 playlist-move
        // 取移除前下标，向下移动要 +1。
        expect(fake.movedItems, [(from: 0, to: 2)]);
        expect(fake.jumpCalls, [3]);
        expect(fake.nextCalls, hasLength(1));
        expect(fake.previousCalls, hasLength(1));
      },
    );

    test(
      'moveQueueItem keeps the local order aligned with the player',
      () async {
        await controller.openQueueItems([
          PlaybackQueueItem(
            stream: MediaStream(videoUrl: 'https://example.com/a.m4s'),
            videoId: 'a',
          ),
          PlaybackQueueItem(
            stream: MediaStream(videoUrl: 'https://example.com/b.m4s'),
            videoId: 'b',
          ),
          PlaybackQueueItem(
            stream: MediaStream(videoUrl: 'https://example.com/c.m4s'),
            videoId: 'c',
          ),
        ]);

        // 把 a 拖到末尾：最终下标 2，本地列表 [b, c, a]，播放器收到移除前下标 3。
        await controller.moveQueueItem(0, 2);
        expect(controller.queueItems.map((item) => item.videoId).toList(), [
          'b',
          'c',
          'a',
        ]);
        expect(fake.movedItems.last, (from: 0, to: 3));

        // 再拖回开头：最终下标 0，本地列表 [a, b, c]，播放器收到 0。
        await controller.moveQueueItem(2, 0);
        expect(controller.queueItems.map((item) => item.videoId).toList(), [
          'a',
          'b',
          'c',
        ]);
        expect(fake.movedItems.last, (from: 2, to: 0));
      },
    );

    test('appendQueueItems grows the queue without reopening it', () async {
      await controller.openQueueItems([
        PlaybackQueueItem(
          stream: MediaStream(videoUrl: 'https://example.com/a.m4s'),
          videoId: 'a',
        ),
      ]);
      final opensBefore = fake.openedPlaylists.length;

      await controller.appendQueueItems([
        PlaybackQueueItem(
          stream: MediaStream(videoUrl: 'https://example.com/b.m4s'),
          videoId: 'b',
        ),
      ]);

      expect(controller.queueItems.map((item) => item.videoId).toList(), [
        'a',
        'b',
      ]);
      expect(fake.addedMedias, hasLength(1));
      // 预取只追加，不重开播放列表，正在播的条目与位置不受影响。
      expect(fake.openedPlaylists, hasLength(opensBefore));
    });
  });

  group('MediaPlaybackController.replaceQueueItemStream', () {
    test(
      'replaces the current item in place and keeps order, index and position',
      () async {
        await controller.openQueueItems([
          PlaybackQueueItem(
            stream: MediaStream(videoUrl: 'https://example.com/a.m4s'),
            videoId: 'a',
          ),
          PlaybackQueueItem(
            stream: MediaStream(videoUrl: 'https://example.com/b.m4s'),
            videoId: 'b',
          ),
        ], index: 1);
        fake.emitPosition(const Duration(seconds: 30));
        await pumpEventQueue();

        final replacement = MediaStream(
          videoUrl: 'https://example.com/b-480.m4s',
          height: 480,
        );
        await controller.replaceQueueItemStream(1, replacement);

        // 条目身份、顺序与当前下标都不变，只有地址换成了新档。
        expect(controller.queueItems.map((item) => item.videoId).toList(), [
          'a',
          'b',
        ]);
        expect(controller.queueItems[1].stream.videoUrl, contains('b-480'));
        expect(controller.state.currentIndex, 1);
        expect(controller.state.currentItemId, isNotEmpty);
        // 按新地址重开整个播放列表，仍停在当前条目，并 seek 回原位置。
        expect(fake.openedPlaylists, hasLength(2));
        expect(fake.openedPlaylists.last.index, 1);
        expect(fake.openedUris.last, contains('b-480'));
        expect(fake.seekCalls, contains(const Duration(seconds: 30)));
      },
    );

    test(
      'a replaced non-current item reopens with the new address when selected',
      () async {
        await controller.openQueueItems([
          PlaybackQueueItem(
            stream: MediaStream(videoUrl: 'https://example.com/a.m4s'),
            videoId: 'a',
          ),
          PlaybackQueueItem(
            stream: MediaStream(videoUrl: 'https://example.com/b.m4s'),
            videoId: 'b',
          ),
        ], index: 0);

        final replacement = MediaStream(
          videoUrl: 'https://example.com/b-480.m4s',
          height: 480,
        );
        await controller.replaceQueueItemStream(1, replacement);

        // 非当前条目换地址不打断正在播放的条目：只更新本地队列，不重开。
        expect(fake.openedPlaylists, hasLength(1));
        expect(controller.queueItems[1].stream.videoUrl, contains('b-480'));

        // 切到该条目时用新地址重开，底层播放列表不能继续用旧地址。
        fake.emitPlaylist(
          Playlist([
            Media('https://example.com/a.m4s'),
            Media('https://example.com/b.m4s'),
          ], index: 1),
        );
        await pumpEventQueue();

        expect(fake.openedPlaylists, hasLength(2));
        expect(fake.openedPlaylists.last.index, 1);
        expect(fake.openedUris.last, contains('b-480'));
      },
    );

    test('replacing by item id follows the entry across a move', () async {
      await controller.openQueueItems([
        PlaybackQueueItem(
          stream: MediaStream(videoUrl: 'https://example.com/a.m4s'),
          videoId: 'a',
        ),
        PlaybackQueueItem(
          stream: MediaStream(videoUrl: 'https://example.com/b.m4s'),
          videoId: 'b',
        ),
        PlaybackQueueItem(
          stream: MediaStream(videoUrl: 'https://example.com/c.m4s'),
          videoId: 'c',
        ),
      ], index: 0);
      final bId = controller.queueItems[1].id!;
      await controller.moveQueueItem(1, 2);
      expect(controller.queueItems.map((item) => item.videoId).toList(), [
        'a',
        'c',
        'b',
      ]);

      // 调用方手里的下标还是移动前的 1（现在是 C）；按 id 必须改到 B。
      await controller.replaceQueueItemStream(
        1,
        MediaStream(videoUrl: 'https://example.com/b-480.m4s', height: 480),
        itemId: bId,
      );

      expect(controller.queueItems[1].stream.videoUrl, contains('c.m4s'));
      expect(controller.queueItems[2].stream.videoUrl, contains('b-480'));
    });

    test('metadata updates keep the queue item id', () async {
      await controller.openQueueItems([
        PlaybackQueueItem(
          stream: MediaStream(videoUrl: 'https://example.com/a.m4s'),
          videoId: 'a',
        ),
      ]);
      final id = controller.queueItems.single.id;
      expect(id, isNotNull);

      controller.updateQueueItemMetadata(videoId: 'a', title: 'A title');

      expect(controller.queueItems.single.id, id);
      await controller.replaceQueueItemStream(
        0,
        MediaStream(videoUrl: 'https://example.com/a-480.m4s', height: 480),
        itemId: id,
      );
      expect(controller.queueItems.single.stream.videoUrl, contains('a-480'));
      expect(controller.queueItems.single.title, 'A title');
    });

    test('a stale resolution cannot overwrite a newer stream', () async {
      await controller.openQueueItems([
        PlaybackQueueItem(
          stream: MediaStream(videoUrl: 'https://example.com/old.m4s'),
          videoId: 'a',
        ),
      ]);
      final id = controller.queueItems.single.id!;

      await controller.replaceQueueItemStream(
        0,
        MediaStream(videoUrl: 'https://example.com/new-480.m4s', height: 480),
        itemId: id,
        expectedStreamUrl: 'https://example.com/old.m4s',
      );
      expect(controller.queueItems.single.stream.videoUrl, contains('new-480'));

      // 换画质与签名恢复可能同时在途；后返回的旧结果（发起时看到的仍是
      // old）不能把已经生效的 480p 覆盖回默认档。
      await controller.replaceQueueItemStream(
        0,
        MediaStream(videoUrl: 'https://example.com/new-default.m4s'),
        itemId: id,
        expectedStreamUrl: 'https://example.com/old.m4s',
      );
      expect(controller.queueItems.single.stream.videoUrl, contains('new-480'));
    });
  });

  group('MediaPlaybackController.setQueueMode', () {
    test('maps the public enum onto the library playlist mode', () async {
      await controller.setQueueMode(PlaybackQueueMode.single);
      await controller.setQueueMode(PlaybackQueueMode.loop);
      await controller.setQueueMode(PlaybackQueueMode.none);

      expect(fake.setPlaylistModeCalls, [
        PlaylistMode.single,
        PlaylistMode.loop,
        PlaylistMode.none,
      ]);
    });

    test('playlist mode updates surface as the public enum', () async {
      await controller.openQueue([
        MediaStream(videoUrl: 'https://cdn.example.com/1.m4s'),
      ]);
      fake.emitPlaylistMode(PlaylistMode.loop);
      await pumpEventQueue();
      expect(recorder.last.queueMode, PlaybackQueueMode.loop);

      fake.emitPlaylistMode(PlaylistMode.single);
      await pumpEventQueue();
      expect(recorder.last.queueMode, PlaybackQueueMode.single);
    });
  });

  group('MediaPlaybackController.setRate', () {
    test('forwards the rate unchanged', () async {
      await controller.setRate(2);
      await controller.setRate(1.5);
      await controller.setRate(0.5);

      expect(fake.rateCalls, [2.0, 1.5, 0.5]);
    });

    test('defaults to normal speed before the player reports a rate', () async {
      await controller.open(
        MediaStream(videoUrl: 'https://cdn.example.com/v.m4s'),
      );
      await pumpEventQueue();

      expect(recorder.last.rate, 1.0);
    });

    test('rate changes surface as the playback state', () async {
      await controller.open(
        MediaStream(videoUrl: 'https://cdn.example.com/v.m4s'),
      );
      await pumpEventQueue();

      fake.emitRate(1.5);
      await pumpEventQueue();
      expect(recorder.last.rate, 1.5);

      fake.emitRate(2);
      await pumpEventQueue();
      expect(recorder.last.rate, 2.0);
    });
  });

  group('PlaybackStateStreamSelection', () {
    PlaybackState state({
      Duration position = Duration.zero,
      double rate = 1.0,
      int queueLength = 0,
      int currentIndex = 0,
      PlaybackQueueMode queueMode = PlaybackQueueMode.none,
    }) => PlaybackState(
      isPlaying: true,
      isBuffering: false,
      position: position,
      duration: const Duration(minutes: 1),
      rate: rate,
      queueLength: queueLength,
      currentIndex: currentIndex,
      queueMode: queueMode,
    );

    test('drops updates where the selected field does not change', () async {
      final source = StreamController<PlaybackState>.broadcast();
      addTearDown(source.close);
      final emitted = <double>[];
      final subscription = source.stream
          .select((state) => state.rate)
          .listen(emitted.add);
      addTearDown(subscription.cancel);

      // Given a rate and then position-only ticks that keep it.
      source.add(state(rate: 1.0));
      source.add(state(rate: 1.0, position: const Duration(seconds: 1)));
      source.add(state(rate: 1.0, position: const Duration(seconds: 2)));
      await pumpEventQueue();

      // Then only the initial rate was delivered.
      expect(emitted, [1.0]);

      // When the selected field actually changes it passes through.
      source.add(state(rate: 1.5, position: const Duration(seconds: 2)));
      await pumpEventQueue();
      expect(emitted, [1.0, 1.5]);
    });

    test('a record selector dedups on the whole slice', () async {
      final source = StreamController<PlaybackState>.broadcast();
      addTearDown(source.close);
      final emitted = <(PlaybackQueueMode, int)>[];
      final subscription = source.stream
          .select((state) => (state.queueMode, state.currentIndex))
          .listen(emitted.add);
      addTearDown(subscription.cancel);

      source.add(state());
      // Position-only change: same slice, so nothing new is delivered.
      source.add(state(position: const Duration(seconds: 3)));
      await pumpEventQueue();
      expect(emitted, [(PlaybackQueueMode.none, 0)]);

      source.add(state(currentIndex: 1));
      await pumpEventQueue();
      expect(emitted, [
        (PlaybackQueueMode.none, 0),
        (PlaybackQueueMode.none, 1),
      ]);
    });
  });
}
