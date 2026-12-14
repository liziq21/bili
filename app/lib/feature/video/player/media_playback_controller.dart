import 'dart:async';

import 'package:data/data.dart';
import 'package:equatable/equatable.dart';
import 'package:logging/logging.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:meta/meta.dart';

import 'media_edl.dart';
import 'playback_error.dart';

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

/// Metadata shown for one item in the playback queue.
///
/// [MediaStream] deliberately contains only playback data. Keeping the
/// presentation metadata here lets the player remain source-neutral while the
/// queue can still show useful titles and thumbnails.
@immutable
class const PlaybackQueueItem({
  required final MediaStream stream,
  final String? videoId,
  final String? title,
  final String? creatorName,
  final String? thumbnailUrl,

  /// 队列内稳定身份，跨地址/元数据更新与重排保持不变。
  ///
  /// 同一视频可能在队列里出现多次，[videoId] 无法区分它们；控制器为每个条目
  /// 分配一个 id，异步解析结果按 id 找回目标，元数据更新（`copyWith`）也不会
  /// 丢失身份。
  final String? id,
}) extends Equatable {
  @override
  List<Object?> get props => [
    id,
    stream.videoUrl,
    stream.audioUrl,
    videoId,
    title,
    creatorName,
    thumbnailUrl,
  ];

  PlaybackQueueItem copyWith({
    MediaStream? stream,
    String? videoId,
    String? title,
    String? creatorName,
    String? thumbnailUrl,
    String? id,
  }) {
    return PlaybackQueueItem(
      stream: stream ?? this.stream,
      videoId: videoId ?? this.videoId,
      title: title ?? this.title,
      creatorName: creatorName ?? this.creatorName,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      id: id ?? this.id,
    );
  }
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
/// 本类持有原生播放器资源，调用方必须在生命周期结束时 [dispose]。
class MediaPlaybackController([
  // 声明式参数不能引用私有字段（`initializing_formal_for_non_existent_field`），
  // 故此处用位置参数 + 字段声明，并压掉随之而来的建议。
  // ignore: use_declaring_parameters
  PlatformPlayer? platformPlayer,
  PlaybackRetryPolicy retryPolicy = const PlaybackRetryPolicy(),
]) {
  /// 测试注入的播放器实现，为 null 时用真实的原生播放器。
  final PlatformPlayer? _platformPlayer = platformPlayer;

  /// 自动重试配置。网络错误才会使用该策略，其他错误保留给用户手动处理。
  final PlaybackRetryPolicy _retryPolicy = retryPolicy;

  /// 重试配置的只读入口：界面据此判断「重开同一地址」还是「重新解析地址」。
  PlaybackRetryPolicy get playbackRetryPolicy => _retryPolicy;

  /// 原始播放器异常只写日志：它可能带签名 CDN 地址与时效参数，不能上屏。
  final _log = Logger('MediaPlaybackController');

  /// 惰性建 Player：原生库须先初始化，故由 [_createPlayer] 承担。
  late final Player _player = _createPlayer(_platformPlayer);

  /// [_player] 是否已被访问过（late final 首次取值即初始化）。
  /// dispose 只在原生播放器确实创建过才释放，避免无头测试里
  /// 在首次使用 [_player] 时标记，供 [dispose] 判断是否需要释放。
  bool _playerTouched = false;

  late final VideoController _videoController = VideoController(_player);

  final StreamController<PlaybackState> _stateController =
      StreamController<PlaybackState>.broadcast();

  /// 当前视频的显示宽高比，来源是播放器解出的视频尺寸（含旋转），
  /// 未知时为 null。竖屏/方形投稿的容器比例必须由它决定，写死 16:9 会让
  /// 画面缩成容器里的一小块。
  final StreamController<double?> _aspectRatioController =
      StreamController<double?>.broadcast();
  double? _videoAspectRatio;
  final StreamController<List<PlaybackQueueItem>> _queueItemController =
      StreamController<List<PlaybackQueueItem>>.broadcast();
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  StreamSubscription<String>? _errorSubscription;
  bool _acceptPlayerErrors = false;

  Timer? _retryTimer;
  final List<MediaStream> _queueStreams = [];
  List<PlaybackQueueItem> _queueItems = const [];
  MediaStream? _currentStream;
  bool _queueModeActive = false;
  int _retryAttempt = 0;
  int _openGeneration = 0;
  int _queueGeneration = 0;
  int _nextItemId = 0;

  /// 队列变更串行执行：预取追加、换地址重开、拖拽/删除可能交错，必须按提交
  /// 顺序修改 Dart 列表与底层播放列表，否则重开会用缺少新条目的快照覆盖。
  Future<void>? _queueMutation;

  /// 地址已替换、但底层播放列表仍是旧地址的条目 id。
  ///
  /// 非当前条目换地址时不能为它重开整队（会打断正在播放的条目），先记下来，
  /// 等用户切到该条目时再用新地址重开。按稳定 id 记录，重排/删除后不会漂移。
  final Set<String> _staleQueueItemIds = {};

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
  Media _mediaOf(MediaStream stream, {String? itemId}) => Media(
    MediaEdl.uriOf(stream),
    httpHeaders: stream.headers,
    extras: {
      'itemId': itemId == null || itemId.isEmpty ? '${_nextItemId++}' : itemId,
    },
  );

  /// 播放器的播放与缓冲开关各自的状态。
  ///
  /// 两者分开存而非只存派生结果：缓冲结束时播放器的播放开关并未变化，
  /// 其播放状态流不会再发一次事件，只存派生结果会永久卡在「未播放」。
  bool _isPlaying = false;
  bool _isBuffering = false;

  /// 是否接受播放器上报的视频尺寸；换源期间关闭，见 `_updateVideoAspectRatio`。
  bool _acceptVideoParams = true;

  /// 播放器选项只设置一次；重复 open 不必再发一遍。
  Future<void>? _audioFallbackFuture;

  static const _audioFallbackOption = 'audio-fallback-to-null';

  static Player _createPlayer(PlatformPlayer? platformPlayer) {
    if (platformPlayer != null) return Player(platformPlayer: platformPlayer);
    MediaKit.ensureInitialized();
    return Player();
  }

  /// 记录视频显示比例，仅在比例真的变化时通知订阅者。
  ///
  /// `dw`/`dh` 是已按像素宽高比校正的显示尺寸，但**不含**旋转：竖拍视频
  /// 以 1920×1080 编码 + `rotate: 90` 到达时，画面实际是竖的，容器比例得
  /// 跟着换向，否则播放器会把竖画面塞进横容器。
  void _updateVideoAspectRatio(VideoParams params) {
    // 换源期间播放器仍可能把上一条媒体解出的尺寸发过来；那些事件不带媒体
    // 身份，只能在装载窗口内一律丢掉，否则上一条的形状会盖住这一条。
    if (!_acceptVideoParams) return;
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
    if (ratio == null || ratio == _videoAspectRatio) return;
    _videoAspectRatio = ratio;
    if (!_aspectRatioController.isClosed) _aspectRatioController.add(ratio);
  }

  /// 换源时把显示比例清空：上一条视频的形状不能留给下一条，播放器解出新
  /// 尺寸之前订阅者回落到 16:9。
  void _resetVideoAspectRatio() {
    if (_videoAspectRatio == null) return;
    _videoAspectRatio = null;
    if (!_aspectRatioController.isClosed) _aspectRatioController.add(null);
  }

  /// 让 mpv 在打不开音频设备时退回空音频输出。
  ///
  /// 默认行为是整次播放判为失败：没有声卡、PipeWire 未运行、独占设备被占用
  /// 都会命中，而视频轨本来可以正常解码。不设这一项时用户看到的是
  /// 「视频加载失败」，画面其实可播。
  Future<void> _applyAudioFallback() =>
      _audioFallbackFuture ??= _setAudioFallback();

  Future<void> _setAudioFallback() async {
    final platform = _player.platform;
    if (platform is! NativePlayer) return;
    await platform.setProperty(_audioFallbackOption, 'yes');
  }

  /// 视频渲染控制器，交给 `Video` 组件使用。
  VideoController get videoController => _videoController;

  /// 状态流。加载与播放过程中的变化都从这里流出。
  ///
  /// 订阅本身不触发原生库初始化：未 [open] 过时不产出任何状态。
  Stream<PlaybackState> get states => _stateController.stream;

  /// 当前状态快照。
  PlaybackState get state => _state;

  /// 当前视频的显示宽高比；播放器还没解出视频尺寸时为 null。
  double? get videoAspectRatio => _videoAspectRatio;

  /// 显示宽高比的变化流，跟随媒体切换与旋转元数据更新。
  Stream<double?> get videoAspectRatios => _aspectRatioController.stream;

  /// 当前正在播放的媒体；队列切换时跟随播放器的当前序号更新。
  MediaStream? get currentStream => _currentStream;

  /// 队列条目的元数据快照。
  List<PlaybackQueueItem> get queueItems => _queueItems;

  /// 队列条目的变化流。订阅者应使用 [queueItems] 读取初始快照。
  Stream<List<PlaybackQueueItem>> get queueItemStates =>
      _queueItemController.stream;

  /// 暂停。
  Future<void> pause() => _player.pause();

  /// 继续播放。
  Future<void> play() => _player.play();

  /// 播放与暂停互切。
  Future<void> playOrPause() => _player.playOrPause();

  /// 跳转到指定位置。
  Future<void> seek(Duration position) => _player.seek(position);

  /// 重新打开指定 stream（用于播放错误后重试）。
  ///
  /// 用户手动重试会取消等待中的自动重试，并重新开始自动重试预算。
  Future<void> retry(MediaStream stream) async {
    _cancelAutomaticRetry();
    _retryAttempt = 0;
    _currentStream = stream;
    final generation = ++_openGeneration;
    await _openStream(stream, generation: generation, preserveQueue: true);
  }

  /// 设置音量，取值 0 到 1。
  ///
  /// 播放器库的量程是 0 到 100，此处对外用 0 到 1 并在转发前换算。
  Future<void> setVolume(double volume) => _player.setVolume(volume * 100);

  /// 设置播放速率，1.0 为正常速度。
  Future<void> setRate(double rate) => _player.setRate(rate);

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
    final resolvedItems = [
      for (final item in items)
        item.id == null ? item.copyWith(id: '${_nextItemId++}') : item,
    ];
    final streams = resolvedItems.map((item) => item.stream).toList();
    unawaited(_detachErrorSubscription());
    _cancelAutomaticRetry();
    _queueStreams
      ..clear()
      ..addAll(streams);
    _staleQueueItemIds.clear();
    _setQueueItems(resolvedItems);
    _queueModeActive = true;
    _currentStream = streams.isEmpty ? null : streams[index];
    _retryAttempt = 0;
    final generation = ++_openGeneration;
    _playerTouched = true;
    _subscribe();
    _isPlaying = false;
    _isBuffering = false;
    _resetVideoAspectRatio();
    _acceptVideoParams = false;
    final medias = [
      for (final item in resolvedItems) _mediaOf(item.stream, itemId: item.id),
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
    await _applyAudioFallback();
    await _player.open(Playlist(medias, index: index));
    if (generation != _openGeneration) return;
    _subscribeToPlayerErrors(generation);
    // 队列同样要续播：进入页面时读到的历史进度在 open 前写入，不能因为
    // 「播放全部」走队列就从头开始。
    if (restorePositionSeconds > 0) {
      await _player.seek(Duration(seconds: restorePositionSeconds));
      restorePositionSeconds = 0;
    }
  }

  /// 追加一条媒体到队列末尾。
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
        id: '${_nextItemId++}',
      );
      await _player.add(_mediaOf(stream, itemId: item.id));
      _queueStreams.add(stream);
      _setQueueItems([..._queueItems, item]);
    });
  }

  /// 移除队列中指定序号的条目。
  Future<void> removeFromQueue(int index) {
    return _runQueueMutation(() async {
      await _player.remove(index);
      if (index >= 0 && index < _queueStreams.length) {
        _queueStreams.removeAt(index);
        final nextItems = [..._queueItems];
        final removed = nextItems.removeAt(index);
        if (removed.id != null) _staleQueueItemIds.remove(removed.id);
        _setQueueItems(nextItems);
      }
    });
  }

  /// 移动队列条目：把 [from] 挪到移除后的最终下标 [to]。
  ///
  /// [to] 的语义与 `ReorderableListView.onReorderItem` 一致：先移除再插入的
  /// 最终位置。播放器的 `playlist-move` 取的是移除前的下标，向下移动要加一；
  /// 本地列表保留最终下标，两边才不会从这次移动起各自错位。
  Future<void> moveQueueItem(int from, int to) {
    return _runQueueMutation(() async {
      await _player.move(from, to > from ? to + 1 : to);
      if (from >= 0 &&
          from < _queueStreams.length &&
          to >= 0 &&
          to < _queueStreams.length &&
          from < _queueItems.length &&
          to < _queueItems.length) {
        final stream = _queueStreams.removeAt(from);
        _queueStreams.insert(to, stream);
        final nextItems = [..._queueItems];
        final item = nextItems.removeAt(from);
        nextItems.insert(to, item);
        _setQueueItems(nextItems);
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
      final target = itemId == null
          ? index
          : _queueItems.indexWhere((item) => item.id == itemId);
      if (target < 0 || target >= _queueStreams.length) return;
      if (expectedStreamUrl != null &&
          target < _queueItems.length &&
          _queueItems[target].stream.videoUrl != expectedStreamUrl) {
        return;
      }
      final targetId = target < _queueItems.length
          ? _queueItems[target].id
          : null;
      _queueStreams[target] = stream;
      if (target < _queueItems.length) {
        final nextItems = [..._queueItems];
        nextItems[target] = nextItems[target].copyWith(stream: stream);
        _setQueueItems(nextItems);
      }
      if (!_queueModeActive) return;
      if (target != _state.currentIndex) {
        // 底层播放列表里还是旧地址，切到该条目时再刷新。
        if (targetId != null) _staleQueueItemIds.add(targetId);
        return;
      }
      if (targetId != null) _staleQueueItemIds.remove(targetId);
      _currentStream = stream;
      _cancelAutomaticRetry();
      _retryAttempt = 0;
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
      if (!_queueModeActive) return;
      final resolvedItems = [
        for (final item in items)
          item.id == null ? item.copyWith(id: '${_nextItemId++}') : item,
      ];
      for (final item in resolvedItems) {
        await _player.add(_mediaOf(item.stream, itemId: item.id));
        _queueStreams.add(item.stream);
      }
      _setQueueItems([..._queueItems, ...resolvedItems]);
      // 播放器的 playlist 事件会再报一次，但假播放器/事件延迟时状态不该落后。
      _emit(_state.copyWith(queueLength: _queueStreams.length));
    });
  }

  /// 切到一条地址已替换的条目时，用新地址重开播放列表。
  ///
  /// 非当前条目换地址时没有立即重开（会打断正在播的条目），底层播放列表
  /// 仍是旧地址；这里在用户切过去后用 `_queueStreams` 里的新地址重建。
  Future<void> _refreshStaleQueueItem(int index, String itemId) {
    return _runQueueMutation(() async {
      if (!_queueModeActive || index < 0 || index >= _queueStreams.length) {
        return;
      }
      if (index != _state.currentIndex) {
        // 排队期间用户又切走了：留到下次切回该条目时再刷新。
        _staleQueueItemIds.add(itemId);
        return;
      }
      _currentStream = _queueStreams[index];
      _cancelAutomaticRetry();
      _retryAttempt = 0;
      final generation = ++_openGeneration;
      restorePositionSeconds = 0;
      await _openStream(
        _queueStreams[index],
        generation: generation,
        preserveQueue: true,
      );
    });
  }

  /// Fills in metadata after a queue item has been resolved from a video id.
  void updateQueueItemMetadata({
    required String videoId,
    String? title,
    String? creatorName,
    String? thumbnailUrl,
  }) {
    final index = _queueItems.lastIndexWhere((item) => item.videoId == videoId);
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
    if (_queueItems.isEmpty) return;
    final index = _state.currentIndex.clamp(0, _queueItems.length - 1).toInt();
    _updateQueueItem(
      index,
      videoId: videoId,
      title: title,
      creatorName: creatorName,
      thumbnailUrl: thumbnailUrl,
    );
  }

  /// 跳到队列的下一首。
  Future<void> next() => _player.next();

  /// 跳到队列的上一首。
  Future<void> previous() => _player.previous();

  /// 跳到队列中指定序号的条目。
  Future<void> jumpTo(int index) => _player.jump(index);

  /// 设置队列播放模式。
  Future<void> setQueueMode(PlaybackQueueMode mode) =>
      _player.setPlaylistMode(_playlistModeOf(mode));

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
    _cancelAutomaticRetry();
    _currentStream = null;
    _queueModeActive = false;
    _openGeneration++;
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    _subscriptions.clear();
    await _stateController.close();
    await _queueItemController.close();
    await _aspectRatioController.close();
    if (_playerTouched) await _player.dispose();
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
    _cancelAutomaticRetry();
    _retryAttempt = 0;
    _queueStreams
      ..clear()
      ..add(stream);
    _setQueueItems([
      PlaybackQueueItem(
        stream: stream,
        videoId: videoId,
        title: title,
        creatorName: creatorName,
        thumbnailUrl: thumbnailUrl,
        id: '${_nextItemId++}',
      ),
    ]);
    _queueModeActive = false;
    _currentStream = stream;
    _queueGeneration++;
    final generation = ++_openGeneration;
    await _openStream(stream, generation: generation);
  }

  Future<void> _openStream(
    MediaStream stream, {
    required int generation,
    bool automaticRetry = false,
    bool preserveQueue = false,
  }) async {
    // Stop accepting errors from the old media immediately, but do not make a
    // retry wait for the media-kit's subscription cancellation future before
    // clearing the visible error state.
    unawaited(_detachErrorSubscription());
    if (generation != _openGeneration) return;
    _playerTouched = true;
    _subscribe();
    _isPlaying = false;
    _isBuffering = false;
    _resetVideoAspectRatio();
    _acceptVideoParams = false;
    // 重试沿用当前条目的身份：换了地址也不算换条。
    final media = _mediaOf(
      stream,
      itemId: preserveQueue ? _state.currentItemId : null,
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
            retryAttempt: _retryAttempt,
          )
        : _initialPlaybackState(_queueGeneration, '${media.extras!['itemId']}');
    _emit(initialState);
    try {
      final playable = preserveQueue && _queueModeActive
          ? Playlist([
              for (var i = 0; i < _queueStreams.length; i++)
                _mediaOf(
                  _queueStreams[i],
                  itemId: i < _queueItems.length ? _queueItems[i].id : null,
                ),
            ], index: _state.currentIndex)
          : media;
      await _applyAudioFallback();
      await _player.open(playable);
      if (generation != _openGeneration) return;
      _acceptVideoParams = true;
      _subscribeToPlayerErrors(generation);
      if (restorePositionSeconds > 0) {
        await _player.seek(Duration(seconds: restorePositionSeconds));
        restorePositionSeconds = 0;
      }
    } on Object catch (error) {
      if (generation != _openGeneration) return;
      _acceptVideoParams = true;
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
      _player.stream.playing.listen((playing) {
        _isPlaying = playing;
        if (playing && _state.isRetrying) {
          _cancelAutomaticRetry();
          _retryAttempt = 0;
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
      _player.stream.buffering.listen((buffering) {
        _isBuffering = buffering;
        _emit(
          _state.copyWith(isBuffering: buffering, isPlaying: _reportedPlaying),
        );
      }),
      _player.stream.position.listen((position) {
        _emit(_state.copyWith(position: position));
      }),
      _player.stream.completed.listen((completed) {
        _emit(_state.copyWith(isCompleted: completed));
      }),
      _player.stream.rate.listen((rate) {
        _emit(_state.copyWith(rate: rate));
      }),
      // 播放器库音量量程 0 到 100，对外换算成 0 到 1。
      _player.stream.volume.listen((volume) {
        _emit(_state.copyWith(volume: (volume / 100).clamp(0.0, 1.0)));
      }),
      _player.stream.duration.listen((duration) {
        _emit(_state.copyWith(duration: duration));
      }),
      _player.stream.playlist.listen((playlist) {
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
            _queueModeActive &&
            currentId.isNotEmpty &&
            currentId != _state.currentItemId;
        final staleId = _queueModeActive && _staleQueueItemIds.remove(currentId)
            ? currentId
            : null;
        if (itemChanged) {
          _cancelAutomaticRetry();
          _retryAttempt = 0;
          final generation = ++_openGeneration;
          // 换条后旧错误订阅里捕获的 generation 已过期，新条目的错误会被
          // 它一律丢弃；必须用新 generation 重新订阅，否则切条后播放错误
          // 既不上屏也没有恢复入口。
          _subscribeToPlayerErrors(generation);
          // 按播放器上报的条目 id 取本地流：删除/拖拽期间播放器下标可能先于
          // 本地列表变化，按旧下标取会把上一条的流写进新条目。
          final itemIndex = currentId.isEmpty
              ? -1
              : _queueItems.indexWhere((item) => item.id == currentId);
          _currentStream = itemIndex >= 0 && itemIndex < _queueStreams.length
              ? _queueStreams[itemIndex]
              : (playlist.index >= 0 && playlist.index < _queueStreams.length
                    ? _queueStreams[playlist.index]
                    : null);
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
      _player.stream.playlistMode.listen((mode) {
        _emit(_state.copyWith(queueMode: _queueModeOf(mode)));
      }),
      _player.stream.videoParams.listen(_updateVideoAspectRatio),
    ]);
  }

  void _subscribeToPlayerErrors(int generation) {
    _errorSubscription?.cancel();
    _acceptPlayerErrors = true;
    _errorSubscription = _player.stream.error.listen(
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

    final playbackError = error is MediaPlaybackException
        ? error
        : MediaPlaybackException.fromMessage(error.toString());
    _log.warning(
      'Player reported a ${playbackError.category.name} error',
      playbackError,
    );
    final stream = _currentStream;
    final canRetry =
        stream != null &&
        _retryPolicy.shouldAutomaticallyRetry(playbackError) &&
        _retryAttempt < _retryPolicy.maxRetries;

    if (!canRetry) {
      _emit(_state.copyWith(error: playbackError, isRetrying: false));
      return;
    }

    _retryTimer?.cancel();
    final retryAttempt = ++_retryAttempt;
    final scheduledGeneration = _openGeneration;
    final delay = _retryPolicy.delayForRetry(retryAttempt);
    _emit(
      _state.copyWith(
        error: playbackError,
        isRetrying: true,
        retryAttempt: retryAttempt,
      ),
    );
    _retryTimer = Timer(delay, () {
      _retryTimer = null;
      if (scheduledGeneration != _openGeneration || stream != _currentStream) {
        return;
      }
      final retryGeneration = ++_openGeneration;
      unawaited(
        _openStream(
          stream,
          generation: retryGeneration,
          automaticRetry: true,
          preserveQueue: true,
        ),
      );
    });
  }

  void _cancelAutomaticRetry() {
    _retryTimer?.cancel();
    _retryTimer = null;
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
    if (index < 0 || index >= _queueItems.length) return;
    final nextItems = [..._queueItems];
    nextItems[index] = nextItems[index].copyWith(
      videoId: videoId,
      title: title,
      creatorName: creatorName,
      thumbnailUrl: thumbnailUrl,
    );
    _setQueueItems(nextItems);
  }

  void _setQueueItems(List<PlaybackQueueItem> items) {
    _queueItems = List.unmodifiable(items);
    if (!_queueItemController.isClosed) _queueItemController.add(_queueItems);
  }
}
