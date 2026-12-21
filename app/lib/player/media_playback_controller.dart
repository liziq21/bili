import 'dart:async';

import 'package:data/data.dart';
import 'package:equatable/equatable.dart';
import 'package:logging/logging.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:meta/meta.dart';

import 'media_edl.dart';
import 'playback_error.dart';
import 'playback_error_handler.dart';
import 'playback_queue.dart';
import 'playback_transport.dart';
import 'video_aspect_ratio.dart';

export 'playback_queue.dart' show PlaybackQueueItem;

/// 播放层的对外状态。
///
/// 播放层不暴露 media_kit 的类型：具体播放器库的 API 变化不应该波及
/// 业务代码，UI 只消费本状态。
@immutable
class const PlaybackState({
  /// 是否正在播放。缓冲中为 false——此时进度并未推进，进度条不该继续走。
  required final bool isPlaying,

  /// 是否处于缓冲。
  required final bool isBuffering,

  /// 当前播放位置。
  required final Duration position,

  /// 媒体总时长，源未提供时为零。
  required final Duration duration,

  /// 当前媒体是否已播放到结尾。
  ///
  /// 播放器停在最后一帧且不再推进时为 true；换媒体或 seek 后由播放器
  /// 重新回报为 false。UI 用它把播放按钮切成「重播」。
  final bool isCompleted = false,

  /// 播放错误，无错误时为 null。
  ///
  /// 播放器库以流的形式异步抛出错误，加载完成后才能拿到，因此打开成功
  /// 不代表一定能播下去。错误一经产生就保持到下次 [MediaPlaybackController.open]，
  /// 不被后续位置、时长等状态更新冲掉。
  final MediaPlaybackException? error,

  /// 是否正在等待或执行一次自动重试。
  final bool isRetrying = false,

  /// 当前自动重试序号，从 1 开始；未重试时为 0。
  final int retryAttempt = 0,

  /// 当前播放速率，1.0 为正常速度。
  final double rate = 1.0,

  /// 当前音量，0 到 1。
  final double volume = 1.0,

  /// 队列长度。未打开队列时为 0。
  final int queueLength = 0,

  /// 队列里正在播放的序号，没有队列时为 0。
  final int currentIndex = 0,

  /// 队列身份。换队列或打开单条媒体时自增；队列内增删条目不变。
  final int queueGeneration = 0,

  /// 当前条目的身份。队列内增删、重排不变，换条才变；空串表示无媒体。
  final String currentItemId = '',

  /// 队列播放模式，无队列时为 [PlaybackQueueMode.none]。
  final PlaybackQueueMode queueMode = PlaybackQueueMode.none,
}) extends Equatable {
  @override
  List<Object?> get props => [
    isPlaying,
    isBuffering,
    position,
    duration,
    isCompleted,
    error,
    isRetrying,
    retryAttempt,
    rate,
    volume,
    queueLength,
    currentIndex,
    queueGeneration,
    currentItemId,
    queueMode,
  ];
}

/// [PlaybackState] 流的字段级订阅。
///
/// [PlaybackState] 携带高频的 `position`：任一字段变化都会 `_emit` 一次完整
/// 状态，播放中主要是位置 tick。直接监听整条流并在回调里 `setState` 的
/// 订阅方，即使只消费 `rate`、`error` 等低频字段，也会被每个位置 tick 拖进
/// 重建。用 [select] 把订阅收窄到实际消费的切片，位置 tick 就不再触发重建。
extension PlaybackStateStreamSelection on Stream<PlaybackState> {
  /// 只按 [selector] 选出的切片通知，切片不变时不下发。
  ///
  /// 选择器可返回 record：record 的结构相等让多字段切片也能去重。
  Stream<T> select<T extends Object?>(
    T Function(PlaybackState state) selector,
  ) => map(selector).distinct();
}

/// 队列播放模式，语义对齐播放器库的 [PlaylistMode]。
enum PlaybackQueueMode() {
  /// 播完队列即停。
  none,

  /// 单条循环。
  single,

  /// 整队列循环。
  loop,
}

extension on PlaybackState {
  /// 复制本状态，未显式给出的字段沿用原值。
  PlaybackState copyWith({
    bool? isPlaying,
    bool? isBuffering,
    Duration? position,
    Duration? duration,
    bool? isCompleted,
    MediaPlaybackException? error,
    bool clearError = false,
    bool? isRetrying,
    int? retryAttempt,
    double? rate,
    double? volume,
    int? queueLength,
    int? currentIndex,
    int? queueGeneration,
    String? currentItemId,
    PlaybackQueueMode? queueMode,
  }) {
    return PlaybackState(
      isPlaying: isPlaying ?? this.isPlaying,
      isBuffering: isBuffering ?? this.isBuffering,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      isCompleted: isCompleted ?? this.isCompleted,
      error: clearError ? null : (error ?? this.error),
      isRetrying: isRetrying ?? this.isRetrying,
      retryAttempt: retryAttempt ?? this.retryAttempt,
      rate: rate ?? this.rate,
      volume: volume ?? this.volume,
      queueLength: queueLength ?? this.queueLength,
      currentIndex: currentIndex ?? this.currentIndex,
      queueGeneration: queueGeneration ?? this.queueGeneration,
      currentItemId: currentItemId ?? this.currentItemId,
      queueMode: queueMode ?? this.queueMode,
    );
  }
}

/// 会话初始状态：未播放、未缓冲、位置与时长归零、无错误。
///
/// 换媒体时用：上一条媒体的错误、位置、时长都不该带进新会话。
PlaybackState _initialPlaybackState(
  int queueGeneration,
  String currentItemId,
) => PlaybackState(
  isPlaying: false,
  isBuffering: false,
  position: Duration.zero,
  duration: Duration.zero,
  queueGeneration: queueGeneration,
  currentItemId: currentItemId,
);

/// 一条可播放媒体的会话。
///
/// 负责把 [MediaStream] 变成播放器能打开的地址并驱动播放。各服务的
/// 音视频分离与分段形态由 [MediaEdl] 收敛为单个虚拟媒体地址，本类不再
/// 关心源侧差异。
///
/// 具体职责分给四个协作对象：播放器资源与传输命令在 [PlaybackTransport]，
/// 队列顺序与条目身份在 [PlaybackQueue]，错误分类与自动重试预算在
/// [PlaybackErrorHandler]，显示比例在 [VideoAspectRatioTracker]。本类只做
/// 编排：决定什么时候打开哪条媒体、把播放器事件映射成 [PlaybackState]。
///
/// 本类持有原生播放器资源，调用方必须在生命周期结束时 [dispose]。
class MediaPlaybackController([
  // 声明式参数不能引用私有字段（`initializing_formal_for_non_existent_field`），
  // 故此处用位置参数 + 字段声明，并压掉随之而来的建议。
  // ignore: use_declaring_parameters
  PlatformPlayer? platformPlayer,
  PlaybackRetryPolicy retryPolicy = const PlaybackRetryPolicy(),
]) {
  /// 播放器资源与传输命令的所有者。
  final PlaybackTransport _transport = PlaybackTransport(platformPlayer);

  /// 自动重试的调度与预算。网络错误才会使用该策略，其他错误保留给用户手动处理。
  final PlaybackErrorHandler _errorHandler = PlaybackErrorHandler(
    policy: retryPolicy,
  );

  /// 重试配置的只读入口：界面据此判断「重开同一地址」还是「重新解析地址」。
  PlaybackRetryPolicy get playbackRetryPolicy => _errorHandler.policy;

  /// 原始播放器异常只写日志：它可能带签名 CDN 地址与时效参数，不能上屏。
  final _log = Logger('MediaPlaybackController');

  final StreamController<PlaybackState> _stateController =
      StreamController<PlaybackState>.broadcast();

  /// 当前视频的显示宽高比，来源是播放器解出的视频尺寸（含旋转）。
  final VideoAspectRatioTracker _aspectRatio = VideoAspectRatioTracker();
  final StreamController<List<PlaybackQueueItem>> _queueItemController =
      StreamController<List<PlaybackQueueItem>>.broadcast();
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  StreamSubscription<String>? _errorSubscription;
  bool _acceptPlayerErrors = false;

  final PlaybackQueue _queue = PlaybackQueue();
  MediaStream? _currentStream;
  int _openGeneration = 0;
  int _queueGeneration = 0;

  /// 队列变更串行执行：预取追加、换地址重开、拖拽/删除可能交错，必须按提交
  /// 顺序修改 Dart 列表与底层播放列表，否则重开会用缺少新条目的快照覆盖。
  Future<void>? _queueMutation;

  Future<void> _runQueueMutation(Future<void> Function() action) {
    final previous = _queueMutation;
    // 空闲时直接执行，让 action 的异步续延留在调用方 zone（测试的 fake-async
    // zone 不会去 pump 构造期 zone 里的微任务）。
    final next = previous == null ? action() : previous.then((_) => action());
    late final Future<void> tail;
    tail = next.catchError((Object _) {}).whenComplete(() {
      if (identical(_queueMutation, tail)) _queueMutation = null;
    });
    _queueMutation = tail;
    return next;
  }

  PlaybackState _state = _initialPlaybackState(0, '');

  /// 给队列条目分配身份，供睡眠定时区分「换条」与队列内增删、重排。
  ///
  /// 身份放在 [Media.extras] 里随条目移动，播放器发出的 playlist 事件因此自带
  /// 当前条目的身份；同一地址的两条也能区分。
  Media _mediaOf(MediaStream stream, {String? itemId}) => _transport.mediaOf(
    stream,
    itemId == null || itemId.isEmpty ? _queue.allocateId() : itemId,
  );

  /// 播放器的播放与缓冲开关各自的状态。
  ///
  /// 两者分开存而非只存派生结果：缓冲结束时播放器的播放开关并未变化，
  /// 其播放状态流不会再发一次事件，只存派生结果会永久卡在「未播放」。
  bool _isPlaying = false;
  bool _isBuffering = false;

  /// 视频渲染控制器，交给 `Video` 组件使用。
  VideoController get videoController => _transport.videoController;

  /// 状态流。加载与播放过程中的变化都从这里流出。
  ///
  /// 订阅本身不触发原生库初始化：未 [open] 过时不产出任何状态。
  Stream<PlaybackState> get states => _stateController.stream;

  /// 当前状态快照。
  PlaybackState get state => _state;

  /// 当前视频的显示宽高比；播放器还没解出视频尺寸时为 null。
  double? get videoAspectRatio => _aspectRatio.ratio;

  /// 显示宽高比的变化流，跟随媒体切换与旋转元数据更新。
  Stream<double?> get videoAspectRatios => _aspectRatio.changes;

  /// 当前正在播放的媒体；队列切换时跟随播放器的当前序号更新。
  MediaStream? get currentStream => _currentStream;

  /// 队列条目的元数据快照。
  ///
  /// 单条 [open] 时这里也含当前这一条（[PlaybackQueue] 用它保存当前媒体），
  /// 所以「有没有播放队列」不能用它是否为空判断，见 [isQueueActive]。
  List<PlaybackQueueItem> get queueItems => _queue.items;

  /// 传输控制是否由播放队列驱动。
  ///
  /// 单条 [open] 会关闭队列，此时播放器里只有当前这一条，上一个 / 下一个 /
  /// 循环模式都没有可作用的对象；[openQueueItems] / [openQueue] 打开队列后
  /// 才为真。单条播放后再 [addToQueue] 会把队列重新激活（播放器播放列表
  /// 已经多于一条），追加出来的队列因此与「播放全部」走同一套恢复路径。
  /// 队列被删空时同样视为没有队列。
  bool get isQueueActive => !_queue.isEmpty && _queue.isActive;

  /// 队列条目的变化流。订阅者应使用 [queueItems] 读取初始快照。
  Stream<List<PlaybackQueueItem>> get queueItemStates =>
      _queueItemController.stream;

  /// 暂停。
  Future<void> pause() => _transport.pause();

  /// 继续播放。
  Future<void> play() => _transport.play();

  /// 播放与暂停互切。
  Future<void> playOrPause() => _transport.playOrPause();

  /// 跳转到指定位置。
  Future<void> seek(Duration position) => _transport.seek(position);

  /// 重新打开指定 stream（用于播放错误后重试）。
  ///
  /// 用户手动重试会取消等待中的自动重试，并重新开始自动重试预算。
  ///
  /// 重开会按当前队列重建播放列表，所以必须与队列变更串行：并发的
  /// [addToQueue] 若在重建用的快照之后才落到播放器，播放器与本地队列的
  /// 条目数就会不一致。
  Future<void> retry(MediaStream stream) {
    _errorHandler.reset();
    _currentStream = stream;
    final generation = ++_openGeneration;
    return _runQueueMutation(
      () => _openStream(stream, generation: generation, preserveQueue: true),
    );
  }

  /// 设置音量，取值 0 到 1。
  Future<void> setVolume(double volume) => _transport.setVolume(volume);

  /// 设置播放速率，1.0 为正常速度。
  Future<void> setRate(double rate) => _transport.setRate(rate);

  /// 打开一个播放队列并从头（或指定序号）开始播放。
  ///
  /// 每条 [MediaStream] 各自拼成 EDL 虚拟媒体，互不干扰。队列为空时
  /// 交给播放器库的空 [Playlist] 不会播放任何内容。
  Future<void> openQueue(List<MediaStream> streams, {int index = 0}) async {
    await openQueueItems(
      streams.map((stream) => PlaybackQueueItem(stream: stream)).toList(),
      index: index,
    );
  }

  /// 打开带展示元数据的播放队列。
  Future<void> openQueueItems(
    List<PlaybackQueueItem> items, {
    int index = 0,
  }) async {
    unawaited(_detachErrorSubscription());
    _errorHandler.reset();
    _queue.replaceAll(items);
    _queue.activate();
    _publishQueueItems();
    final streams = _queue.streams;
    _currentStream = streams.isEmpty ? null : streams[index];
    final generation = ++_openGeneration;
    _subscribe();
    _isPlaying = false;
    _isBuffering = false;
    _aspectRatio.reset();
    _aspectRatio.ignore();
    final medias = [
      for (final item in _queue.items) _mediaOf(item.stream, itemId: item.id),
    ];
    _emit(
      PlaybackState(
        isPlaying: false,
        isBuffering: false,
        position: Duration.zero,
        duration: Duration.zero,
        queueLength: streams.length,
        currentIndex: index,
        queueGeneration: ++_queueGeneration,
        currentItemId: index >= 0 && index < medias.length
            ? '${medias[index].extras!['itemId']}'
            : '',
      ),
    );
    await _transport.open(Playlist(medias, index: index));
    if (generation != _openGeneration) return;
    _subscribeToPlayerErrors(generation);
    // 队列同样要续播：进入页面时读到的历史进度在 open 前写入，不能因为
    // 「播放全部」走队列就从头开始。
    if (restorePositionSeconds > 0) {
      await _transport.seek(Duration(seconds: restorePositionSeconds));
      restorePositionSeconds = 0;
    }
  }

  /// 追加一条媒体到队列末尾。
  ///
  /// 单条 [open] 之后再追加，播放器的播放列表就多于一条，队列编辑与重试都
  /// 必须按活动队列处理：追加成第二条时激活队列，否则重试的播放列表重建、
  /// 地址刷新与预取追加都会因「队列未激活」而跳过，一次重试就把播放器缩回
  /// 单条，本地条目却还在。
  Future<void> addToQueue(
    MediaStream stream, {
    String? videoId,
    String? title,
    String? creatorName,
    String? thumbnailUrl,
  }) {
    return _runQueueMutation(() async {
      final item = PlaybackQueueItem(
        stream: stream,
        videoId: videoId,
        title: title,
        creatorName: creatorName,
        thumbnailUrl: thumbnailUrl,
        id: _queue.allocateId(),
      );
      await _transport.add(_mediaOf(stream, itemId: item.id));
      _queue.add(item);
      if (!_queue.isActive && _queue.length > 1) _queue.activate();
      _publishQueueItems();
      // 播放器的 playlist 事件会再报一次，但事件延迟时状态不该落后。
      if (_queue.isActive) {
        _emit(_state.copyWith(queueLength: _queue.length));
      }
    });
  }

  /// 移除队列中指定序号的条目。
  Future<void> removeFromQueue(int index) {
    return _runQueueMutation(() async {
      await _transport.remove(index);
      if (_queue.removeAt(index) != null) _publishQueueItems();
    });
  }

  /// 移动队列条目：把 [from] 挪到移除后的最终下标 [to]。
  ///
  /// [to] 的语义与 `ReorderableListView.onReorderItem` 一致：先移除再插入的
  /// 最终位置。播放器的 `playlist-move` 取的是移除前的下标，向下移动要加一；
  /// 本地列表保留最终下标，两边才不会从这次移动起各自错位。
  Future<void> moveQueueItem(int from, int to) {
    return _runQueueMutation(() async {
      await _transport.move(from, to > from ? to + 1 : to);
      if (_isQueueIndex(from) && _isQueueIndex(to)) {
        _queue.move(from, to);
        _publishQueueItems();
      }
    });
  }

  /// 原地替换队列第 [index] 条的播放地址。
  ///
  /// 条目身份、队列顺序、当前下标与播放位置都保持不变：只有地址变了（换画质、
  /// 重新签发签名）。替换的是正在播的那条时，按新地址重开整个播放列表并 seek
  /// 回原位置；其余条目等用户切过去时再重开，避免打断当前播放。
  ///
  /// [expectedStreamUrl] 是发起解析时该条目的地址。同一条目可能同时有换画质
  /// 与签名恢复两次解析，先返回的结果一旦生效，后返回的旧结果就不能再覆盖它；
  /// 地址已变时丢弃本次结果。
  Future<void> replaceQueueItemStream(
    int index,
    MediaStream stream, {
    String? itemId,
    String? expectedStreamUrl,
  }) {
    return _runQueueMutation(() async {
      // 排队期间队列可能已被拖拽/删除，调用时的下标会指向别的条目。有稳定 id
      // 时在真正执行时重新定位；条目已被删除则丢弃这次结果。
      final target = itemId == null ? index : _queue.indexOfId(itemId);
      if (!_isQueueIndex(target)) return;
      if (expectedStreamUrl != null &&
          _queue.streamAt(target)?.videoUrl != expectedStreamUrl) {
        return;
      }
      final targetId = _queue.idAt(target);
      _queue.replaceStream(target, stream);
      _publishQueueItems();
      if (!_queue.isActive) return;
      if (target != _state.currentIndex) {
        // 底层播放列表里还是旧地址，切到该条目时再刷新。
        if (targetId != null) _queue.markStale(targetId);
        return;
      }
      if (targetId != null) _queue.unmarkStale(targetId);
      _currentStream = stream;
      _errorHandler.reset();
      final generation = ++_openGeneration;
      restorePositionSeconds = _state.position.inSeconds;
      await _openStream(stream, generation: generation, preserveQueue: true);
    });
  }

  /// 把已经解析好的条目追加到活动队列末尾。
  ///
  /// 供页面渐进式预取使用：起播条目先播，其余条目解析出地址后逐条补入。当前
  /// 条目与播放位置不受影响；队列未打开时忽略。
  Future<void> appendQueueItems(List<PlaybackQueueItem> items) {
    if (items.isEmpty) return Future.value();
    return _runQueueMutation(() async {
      if (!_queue.isActive) return;
      for (final item in items) {
        final resolved = _queue.withIdentity(item);
        await _transport.add(_mediaOf(resolved.stream, itemId: resolved.id));
        _queue.add(resolved);
      }
      _publishQueueItems();
      // 播放器的 playlist 事件会再报一次，但假播放器/事件延迟时状态不该落后。
      _emit(_state.copyWith(queueLength: _queue.length));
    });
  }

  /// 切到一条地址已替换的条目时，用新地址重开播放列表。
  ///
  /// 非当前条目换地址时没有立即重开（会打断正在播的条目），底层播放列表
  /// 仍是旧地址；这里在用户切过去后用队列里的新地址重建。
  Future<void> _refreshStaleQueueItem(int index, String itemId) {
    return _runQueueMutation(() async {
      final stream = _queue.streamAt(index);
      if (!_queue.isActive || stream == null) return;
      if (index != _state.currentIndex) {
        // 排队期间用户又切走了：留到下次切回该条目时再刷新。
        _queue.markStale(itemId);
        return;
      }
      _currentStream = stream;
      _errorHandler.reset();
      final generation = ++_openGeneration;
      restorePositionSeconds = 0;
      await _openStream(stream, generation: generation, preserveQueue: true);
    });
  }

  /// Fills in metadata after a queue item has been resolved from a video id.
  void updateQueueItemMetadata({
    required String videoId,
    String? title,
    String? creatorName,
    String? thumbnailUrl,
  }) {
    final index = _queue.lastIndexWhereVideoId(videoId);
    if (index < 0) return;
    _updateQueueItem(
      index,
      title: title,
      creatorName: creatorName,
      thumbnailUrl: thumbnailUrl,
    );
  }

  /// Updates the item currently shown by the player.
  void updateCurrentQueueItemMetadata({
    String? videoId,
    String? title,
    String? creatorName,
    String? thumbnailUrl,
  }) {
    if (_queue.isEmpty) return;
    final index = _state.currentIndex.clamp(0, _queue.length - 1).toInt();
    _updateQueueItem(
      index,
      videoId: videoId,
      title: title,
      creatorName: creatorName,
      thumbnailUrl: thumbnailUrl,
    );
  }

  /// 跳到队列的下一首。
  Future<void> next() => _transport.next();

  /// 跳到队列的上一首。
  Future<void> previous() => _transport.previous();

  /// 跳到队列中指定序号的条目。
  Future<void> jumpTo(int index) => _transport.jump(index);

  /// 设置队列播放模式。
  Future<void> setQueueMode(PlaybackQueueMode mode) =>
      _transport.setPlaylistMode(_playlistModeOf(mode));

  /// 队列播放模式 → 播放器库枚举。
  PlaylistMode _playlistModeOf(PlaybackQueueMode mode) {
    switch (mode) {
      case PlaybackQueueMode.none:
        return PlaylistMode.none;
      case PlaybackQueueMode.single:
        return PlaylistMode.single;
      case PlaybackQueueMode.loop:
        return PlaylistMode.loop;
    }
  }

  /// 播放器库枚举 → 队列播放模式。
  PlaybackQueueMode _queueModeOf(PlaylistMode mode) {
    switch (mode) {
      case PlaylistMode.none:
        return PlaybackQueueMode.none;
      case PlaylistMode.single:
        return PlaybackQueueMode.single;
      case PlaylistMode.loop:
        return PlaybackQueueMode.loop;
    }
  }

  /// 恢复起播位置（秒），在 [open] 完成后自动 seek。
  ///
  /// 由调用方在 [open] 之前赋值，播放层在 `open` 成功后 seek 到此位置，
  /// 用于进度续播场景。
  int restorePositionSeconds = 0;

  /// 释放原生播放器资源。
  Future<void> dispose() async {
    unawaited(_detachErrorSubscription());
    _errorHandler.reset();
    _currentStream = null;
    _queue.deactivate();
    _openGeneration++;
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    _subscriptions.clear();
    await _stateController.close();
    await _queueItemController.close();
    await _aspectRatio.dispose();
    await _transport.dispose();
  }

  /// 打开一条媒体并开始播放。
  ///
  /// [stream] 携带的地址可能已失效（各服务的地址签名都有时效），此时
  /// 错误经 [states] 的 [PlaybackState.error] 报出。重复打开会先把状态
  /// 归零，避免上一条媒体的位置与时长被当成本条媒体的。
  Future<void> open(
    MediaStream stream, {
    String? videoId,
    String? title,
    String? creatorName,
    String? thumbnailUrl,
  }) async {
    _errorHandler.reset();
    final itemId = _queue.allocateId();
    _queue.replaceAll([
      PlaybackQueueItem(
        stream: stream,
        videoId: videoId,
        title: title,
        creatorName: creatorName,
        thumbnailUrl: thumbnailUrl,
        id: itemId,
      ),
    ]);
    _queue.deactivate();
    _publishQueueItems();
    _currentStream = stream;
    _queueGeneration++;
    final generation = ++_openGeneration;
    await _openStream(stream, generation: generation, itemId: itemId);
  }

  Future<void> _openStream(
    MediaStream stream, {
    required int generation,
    bool automaticRetry = false,
    bool preserveQueue = false,
    String? itemId,
  }) async {
    // Stop accepting errors from the old media immediately, but do not make a
    // retry wait for the media-kit's subscription cancellation future before
    // clearing the visible error state.
    unawaited(_detachErrorSubscription());
    if (generation != _openGeneration) return;
    _subscribe();
    _isPlaying = false;
    _isBuffering = false;
    _aspectRatio.reset();
    _aspectRatio.ignore();
    // 重试沿用当前条目的身份：换了地址也不算换条。
    final media = _mediaOf(
      stream,
      itemId: preserveQueue ? _state.currentItemId : itemId,
    );
    final initialState = preserveQueue
        ? _state.copyWith(
            isPlaying: false,
            isBuffering: false,
            position: Duration.zero,
            duration: Duration.zero,
            isCompleted: false,
            clearError: !automaticRetry,
            isRetrying: automaticRetry,
            retryAttempt: _errorHandler.attempt,
          )
        : _initialPlaybackState(_queueGeneration, '${media.extras!['itemId']}');
    _emit(initialState);
    try {
      final playable = preserveQueue && _queue.isActive
          ? Playlist([
              for (final item in _queue.items)
                _mediaOf(item.stream, itemId: item.id),
            ], index: _state.currentIndex)
          : media;
      await _transport.open(playable);
      if (generation != _openGeneration) return;
      _aspectRatio.accept();
      _subscribeToPlayerErrors(generation);
      if (restorePositionSeconds > 0) {
        await _transport.seek(Duration(seconds: restorePositionSeconds));
        restorePositionSeconds = 0;
      }
    } on Object catch (error) {
      if (generation != _openGeneration) return;
      _aspectRatio.accept();
      _subscribeToPlayerErrors(generation);
      _handlePlayerError(error, generation: generation);
    }
  }

  /// 订阅播放器状态。重复调用只生效一次。
  ///
  /// 订阅延迟到首次 [open]：未装载媒体时收位置与时长没有意义。
  void _subscribe() {
    if (_subscriptions.isNotEmpty) return;
    _subscriptions.addAll([
      _transport.stream.playing.listen((playing) {
        _isPlaying = playing;
        if (playing && _errorHandler.isRetrying) {
          _errorHandler.reset();
          _emit(
            _state.copyWith(
              clearError: true,
              isRetrying: false,
              retryAttempt: 0,
              isPlaying: _reportedPlaying,
            ),
          );
        } else {
          _emit(_state.copyWith(isPlaying: _reportedPlaying));
        }
      }),
      _transport.stream.buffering.listen((buffering) {
        _isBuffering = buffering;
        _emit(
          _state.copyWith(isBuffering: buffering, isPlaying: _reportedPlaying),
        );
      }),
      _transport.stream.position.listen((position) {
        _emit(_state.copyWith(position: position));
      }),
      _transport.stream.completed.listen((completed) {
        _emit(_state.copyWith(isCompleted: completed));
      }),
      _transport.stream.rate.listen((rate) {
        _emit(_state.copyWith(rate: rate));
      }),
      // 播放器库音量量程 0 到 100，对外换算成 0 到 1。
      _transport.stream.volume.listen((volume) {
        _emit(_state.copyWith(volume: (volume / 100).clamp(0.0, 1.0)));
      }),
      _transport.stream.duration.listen((duration) {
        _emit(_state.copyWith(duration: duration));
      }),
      _transport.stream.playlist.listen((playlist) {
        final current =
            playlist.index >= 0 && playlist.index < playlist.medias.length
            ? playlist.medias[playlist.index]
            : null;
        final currentId = current == null
            ? ''
            : '${current.extras?['itemId'] ?? current.uri}';
        // 以播放器上报的条目身份判断是否真的换了媒体：删除或拖拽前面的条目
        // 也会改变下标，但当前条目没变，错误与重试态必须保留。
        final itemChanged =
            _queue.isActive &&
            currentId.isNotEmpty &&
            currentId != _state.currentItemId;
        final staleId = _queue.isActive && _queue.takeStale(currentId)
            ? currentId
            : null;
        if (itemChanged) {
          _errorHandler.reset();
          final generation = ++_openGeneration;
          // 换条后旧错误订阅里捕获的 generation 已过期，新条目的错误会被
          // 它一律丢弃；必须用新 generation 重新订阅，否则切条后播放错误
          // 既不上屏也没有恢复入口。
          _subscribeToPlayerErrors(generation);
          // 按播放器上报的条目 id 取本地流：删除/拖拽期间播放器下标可能先于
          // 本地列表变化，按旧下标取会把上一条的流写进新条目。
          final itemIndex = currentId.isEmpty
              ? -1
              : _queue.indexOfId(currentId);
          _currentStream =
              _queue.streamAt(itemIndex) ?? _queue.streamAt(playlist.index);
        }
        // 错误属于上一条：切条后保留它会让自动恢复把新条目当成报错条目，
        // 无谓地重新解流并重开队列，也会把上一条的残留位置 seek 到新条目。
        _emit(
          _state.copyWith(
            queueLength: playlist.medias.length,
            currentIndex: playlist.index,
            currentItemId: currentId,
            clearError: itemChanged,
            isRetrying: itemChanged ? false : _state.isRetrying,
            retryAttempt: itemChanged ? 0 : _state.retryAttempt,
          ),
        );
        if (staleId != null) {
          unawaited(_refreshStaleQueueItem(playlist.index, staleId));
        }
      }),
      _transport.stream.playlistMode.listen((mode) {
        _emit(_state.copyWith(queueMode: _queueModeOf(mode)));
      }),
      _transport.stream.videoParams.listen(_aspectRatio.update),
    ]);
  }

  void _subscribeToPlayerErrors(int generation) {
    _errorSubscription?.cancel();
    _acceptPlayerErrors = true;
    _errorSubscription = _transport.stream.error.listen(
      (error) => _handlePlayerError(error, generation: generation),
    );
  }

  Future<void> _detachErrorSubscription() async {
    _acceptPlayerErrors = false;
    final subscription = _errorSubscription;
    _errorSubscription = null;
    await subscription?.cancel();
  }

  void _handlePlayerError(Object error, {int? generation}) {
    if (!_acceptPlayerErrors) return;
    if (generation != null && generation != _openGeneration) return;

    final stream = _currentStream;
    final scheduledGeneration = _openGeneration;
    final outcome = _errorHandler.report(
      error,
      canRetryStream: stream != null,
      isStillCurrent: () =>
          scheduledGeneration == _openGeneration && stream == _currentStream,
      retry: () {
        final retryGeneration = ++_openGeneration;
        unawaited(
          _runQueueMutation(
            () => _openStream(
              stream!,
              generation: retryGeneration,
              automaticRetry: true,
              preserveQueue: true,
            ),
          ),
        );
      },
    );
    _log.warning(
      'Player reported a ${outcome.error.category.name} error',
      outcome.error,
    );
    _emit(
      _state.copyWith(
        error: outcome.error,
        isRetrying: outcome.isRetrying,
        retryAttempt: outcome.attempt,
      ),
    );
  }

  /// 对外报的播放状态：播放开关打开且不在缓冲才算在播。
  bool get _reportedPlaying => _isPlaying && !_isBuffering;

  void _emit(PlaybackState next) {
    _state = next;
    if (!_stateController.isClosed) _stateController.add(next);
  }

  void _updateQueueItem(
    int index, {
    String? videoId,
    String? title,
    String? creatorName,
    String? thumbnailUrl,
  }) {
    if (!_isQueueIndex(index)) return;
    _queue.updateMetadata(
      index,
      videoId: videoId,
      title: title,
      creatorName: creatorName,
      thumbnailUrl: thumbnailUrl,
    );
    _publishQueueItems();
  }

  /// [index] 是否是现有队列条目的下标。
  bool _isQueueIndex(int index) => index >= 0 && index < _queue.length;

  void _publishQueueItems() {
    if (!_queueItemController.isClosed) _queueItemController.add(_queue.items);
  }
}
