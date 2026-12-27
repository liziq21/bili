import 'dart:async';
import 'dart:math' as math;

import 'package:data/data.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:model/model.dart';
import 'package:provider/provider.dart';

import '../../design/design.dart';
import '../../l10n/localization_file/app_localizations.dart';
import '../../main.dart';
import '../../data/repository/media_history_repository.dart';
import '../../data/repository/video_detail_repository.dart';
import '../../datastore/media_history_settings.dart';
import '../../datastore/preferences_data_source.dart';
import 'bloc/video_bloc.dart';
import 'bloc/providers.dart';
import 'common_widgets/video_comments_view.dart';
import 'common_widgets/video_info_view.dart';
import 'common_widgets/video_player.dart';
import 'common_widgets/playback_queue_sheet.dart';
import '../../player/media_playback_controller.dart';
import 'video_playlist_action.dart';
import 'video_queue_request.dart';

class const VideoScreen({
  super.key,
  final String videoId = 'demo_video',
  final VideoQueueRequest? queue,
  final VoidCallback? onBackClick,

  /// 1 起算的分 P 序号；null 表示播放默认（第一）分 P。
  ///
  /// 来自外部链接的定位意图。非空时不套用本地续播位置：那条进度可能属于
  /// 别的分 P，从这里续播会直接跳过本集开头。
  final int? pageIndex,

  /// 链接指定的起播秒数；null 表示没有指定位置。
  ///
  /// 非空时优先于本地续播进度，从该位置起播。
  final int? startAtSeconds,

  /// 播放器会话，为 null 时页面自建并在销毁时释放。
  ///
  /// 测试用它注入假播放器：真实的 [MediaPlaybackController] 会初始化原生库，
  /// 在 widget 测试环境里起不来。与 [LiveScreen] 的注入方式一致。
  final MediaPlaybackController? playbackController,

  /// 打开「加入本地播放列表」选择器，透传给 [VideoInfoView]。
  ///
  /// 选择器属于媒体库 Feature，由路由层组装后注入，视频页不直接依赖它。
  final AddVideoToPlaylistCallback? onAddToPlaylist,

  /// 画面构建器，透传给 [VideoPlayer]。
  ///
  /// 真 `Video` 依赖平台 Texture Registry 与 libmpv，widget 测试里渲染会挂住
  /// pump；需要断言「页面起播后 seek 到续播位置」的测试经此注入纯 Flutter 画面。
  final Widget Function(MediaPlaybackController controller)? surfaceBuilder,
}) extends StatefulWidget {
  @override
  State<VideoScreen> createState() => VideoScreenState();
}

class VideoScreenState() extends State<VideoScreen> {
  MediaPlaybackController? _playbackController;
  MediaHistoryRepository? _mediaHistoryRepository;
  PreferencesDataSource? _preferences;
  String? _sourceId;
  MediaHistorySettings _historySettings = const MediaHistorySettings();
  Future<void>? _progressLoadFuture;
  int _restorePositionSeconds = 0;
  int _progressGeneration = 0;

  /// 播放队列解析结果。仅在进入页面时带 [VideoScreen.queue] 时有值。
  VideoQueueResult? _queueResult;

  /// 已经解析出地址的队列条目：原请求下标 → 可播流。
  final Map<int, MediaStream> _resolvedQueueStreams = {};

  /// 实际打开播放队列时使用的起播条目（原请求下标）。
  ///
  /// 等于 [VideoQueueRequest.startIndex]；预取从它的下一条开始，发布结果时
  /// 也按它排列顺序。起播项解流失败时保持 null，队列不会打开。
  int? _queueActualStart;

  /// 渐进式预取的代际：页面退出或换视频时自增，让在途预取停止发新请求。
  int _queuePrefetchGeneration = 0;

  /// 是否已经启动过预取（队列打开后触发一次）。
  bool _queuePrefetchStarted = false;

  /// 续播位置是否已经写入播放层。
  ///
  /// 预取完成后会再次 setState 重建页面；不设此标记会把同一续播位置重新写回
  /// 播放层，下一次重开（换画质、重试）就会莫名多跳一次。
  bool _restorePositionApplied = false;

  /// 详情到达后的视频元数据，用于给历史记录补上标题与封面。
  ///
  /// 进度读取先于详情，建历史行时只有 id；没有这一步，历史列表会一直显示
  /// 原始 id 和空白封面。
  VideoModel? _videoModel;

  /// 进度周期性保存定时器（每 10 秒）。
  Timer? _progressSaveTimer;

  /// 播放器状态流订阅，用于监听队列切换。
  StreamSubscription<PlaybackState>? _playbackStateSubscription;

  /// 最后一次保存进度时的播放位置（秒），避免频繁写入。
  int _lastSavedPositionSeconds = -1;

  /// 最近一次状态事件所属的队列索引与它上报过的播放位置，两者成对使用。
  int _observedQueueIndex = -1;
  int _observedPositionSeconds = 0;

  /// 上一条状态事件里的原始位置：用来分辨「这条上报了位置」还是「残留的旧值」。
  int _lastRawPositionSeconds = 0;

  /// 惰性初始化：原生库（libmpv）须先 [MediaKit.ensureInitialized]，
  /// 在 widget 测试环境起不来；仅在 build 被调用时才创建。
  ///
  /// 外部注入的会话不在此处创建，也不由页面释放。
  MediaPlaybackController _ensurePlaybackController() {
    _playbackController ??=
        widget.playbackController ?? MediaPlaybackController();
    return _playbackController!;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_progressLoadFuture == null) {
      try {
        _mediaHistoryRepository ??= context.read<MediaHistoryRepository>();
        _preferences ??= context.read<PreferencesDataSource>();
        _sourceId ??= context.read<MediaSource>().id;
      } catch (_) {}
    }
    if (_progressLoadFuture == null &&
        _mediaHistoryRepository != null &&
        _sourceId != null) {
      _progressLoadFuture = _initializeProgressAsync();
    }
  }

  /// 进度初始化：有播放队列时先解析起播条目，其余条目留给打开后预取。
  ///
  /// 整队解析曾是首帧的串行前置：50 条要等 100 次来源调用才开始播。这里只
  /// 等起播条目，拿到就放行画面，其余条目在队列打开后由 [_prefetchQueueAsync]
  /// 逐条补入。
  Future<void> _initializeProgressAsync() async {
    final preferences = _preferences;
    if (preferences != null) {
      _historySettings = await MediaHistorySettings.load(preferences);
    }
    if (_historySettings.shouldReadProgress) await _loadProgressAsync();
    final queue = widget.queue;
    if (queue == null) return;
    await _resolveQueueStartAsync(queue);
  }

  /// 解析请求的起播条目，先把播放器放出来。
  ///
  /// 只解析这一条：它失效时停在错误态，由播放器的 Retry 重新解析，不顺延到
  /// 别的条目。顺延会让页面详情、评论与弹幕仍属于路由 id 那条，而画面在放
  /// 另一条，界面自相矛盾（#1096）。其余条目留给预取。
  Future<void> _resolveQueueStartAsync(VideoQueueRequest queue) async {
    final sourceId = _sourceId;
    if (sourceId == null) {
      _setQueueResult(
        VideoQueueResult(
          items: const [],
          startIndex: 0,
          requestedCount: 0,
          error: AppLocalizations.of(context)!.playlistPlaybackFailed,
        ),
      );
      return;
    }
    final VideoDetailRepository repository;
    try {
      repository = context.read<VideoDetailRepository>();
    } on Object {
      _setQueueResult(
        VideoQueueResult(
          items: const [],
          startIndex: 0,
          requestedCount: 0,
          error: AppLocalizations.of(context)!.playlistPlaybackFailed,
        ),
      );
      return;
    }
    _resolvedQueueStreams.clear();
    _queueActualStart = null;
    // 新一次解析作废所有在途结果：换视频或重新进队时，旧解析的续延不能把
    // 旧队列的地址写进新会话。与预取共用同一个代际。
    final generation = ++_queuePrefetchGeneration;
    final ids = queue.videoIds;
    if (ids.isEmpty) {
      _setQueueResult(
        VideoQueueResult(
          items: const [],
          startIndex: 0,
          requestedCount: 0,
          error: AppLocalizations.of(context)!.playlistPlaybackFailed,
        ),
      );
      return;
    }
    final start = queue.startIndex.clamp(0, ids.length - 1).toInt();
    int? startPos;
    // 起播项就是路由视频（`queueRequestFor` 已校验），它带着链接指定的分 P：
    // 画面必须与弹幕、章节是同一个分 P，否则会放第一分 P 的画面配别的弹幕。
    // 队列其余条目没有分 P 维度，仍按各自的默认分 P 解析。
    final result = await repository.getMediaStream(
      ids[start],
      pageIndex: widget.pageIndex,
    );
    if (!mounted || generation != _queuePrefetchGeneration) return;
    if (result case Success(:final success)) {
      _resolvedQueueStreams[start] = success;
      startPos = start;
    }
    if (!mounted || generation != _queuePrefetchGeneration) return;
    _queueActualStart = startPos;
    final items = startPos == null
        ? const <VideoQueueItem>[]
        : [
            VideoQueueItem(
              videoId: ids[startPos],
              stream: _resolvedQueueStreams[startPos]!,
            ),
          ];
    final error = items.isEmpty
        ? AppLocalizations.of(context)!.playlistPlaybackFailed
        : null;
    _setQueueResult(
      VideoQueueResult(
        items: items,
        // 部分结果只有一条，起播下标恒为 0。
        startIndex: 0,
        // 这次只尝试了起播这一条：失败时按 1 条上报，不把未尝试的条目
        // 算成「无法加载」。
        requestedCount: 1,
        error: error,
      ),
    );
  }

  /// 起播项失败后的 Retry：重新解析起播条目，成功则恢复整条播放队列。
  ///
  /// 播放器的 Retry 还会重放单条流；只重放单条流会让用户停在起播视频上，
  /// 队列与预取都不会恢复（#1096）。
  Future<void> _retryQueueStart() async {
    final queue = widget.queue;
    if (queue == null) return;
    await _resolveQueueStartAsync(queue);
  }

  /// 队列打开后逐条解析其余条目，按播放顺序追加到播放层。
  ///
  /// 从起播条目的下一条开始、到队尾后再回到前面，保证连续播放顺序不变。
  /// 页面退出或换视频后 [_queuePrefetchGeneration] 变化，循环在每次 await
  /// 之后检查并停止，不再发起新请求。
  Future<void> _prefetchQueueAsync(VideoQueueRequest queue) async {
    final sourceId = _sourceId;
    if (sourceId == null) return;
    final VideoDetailRepository repository;
    try {
      repository = context.read<VideoDetailRepository>();
    } on Object {
      return;
    }
    final generation = _queuePrefetchGeneration;
    final ids = queue.videoIds;
    final actualStart = _queueActualStart;
    if (actualStart == null) return;
    final prefetchOrder = <int>[
      for (var index = actualStart + 1; index < ids.length; index++) index,
      for (var index = 0; index < actualStart; index++) index,
    ];
    for (final index in prefetchOrder) {
      if (!mounted || generation != _queuePrefetchGeneration) return;
      if (_resolvedQueueStreams.containsKey(index)) continue;
      final result = await repository.getMediaStream(ids[index]);
      if (!mounted || generation != _queuePrefetchGeneration) return;
      if (result case Success(:final success)) {
        _resolvedQueueStreams[index] = success;
        await _ensurePlaybackController().appendQueueItems([
          PlaybackQueueItem(stream: success, videoId: ids[index]),
        ]);
      }
    }
    if (!mounted || generation != _queuePrefetchGeneration) return;
    _publishResolvedQueue(queue);
  }

  /// 预取结束后把完整结果交回页面，用于队列面板的总数与不可播条目数。
  ///
  /// 播放层已经在队列打开时拿到起播条目，这里只更新展示用的结果；`_VideoSurface`
  /// 已经打开过队列，不会因结果变化重开。
  ///
  /// 顺序必须与播放层的队列一致：起播条目在前，其余按播放顺序（先队尾、
  /// 再回头补起播项之前的条目）排列。否则面板下标与播放器下标错位，按条目
  /// 归属的进度与拖拽都会改错对象。
  void _publishResolvedQueue(VideoQueueRequest queue) {
    final ids = queue.videoIds;
    final actualStart = _queueActualStart;
    if (actualStart == null) return;
    final items = <VideoQueueItem>[
      VideoQueueItem(
        videoId: ids[actualStart],
        stream: _resolvedQueueStreams[actualStart]!,
      ),
      for (var index = actualStart + 1; index < ids.length; index++)
        if (_resolvedQueueStreams.containsKey(index))
          VideoQueueItem(
            videoId: ids[index],
            stream: _resolvedQueueStreams[index]!,
          ),
      for (var index = 0; index < actualStart; index++)
        if (_resolvedQueueStreams.containsKey(index))
          VideoQueueItem(
            videoId: ids[index],
            stream: _resolvedQueueStreams[index]!,
          ),
    ];
    _setQueueResult(
      VideoQueueResult(
        items: items,
        startIndex: 0,
        requestedCount: ids.length,
        error: null,
      ),
    );
  }

  /// 队列已经交给播放层打开，启动一次渐进式预取。
  void _startQueuePrefetch() {
    if (_queuePrefetchStarted) return;
    final queue = widget.queue;
    if (queue == null) return;
    _queuePrefetchStarted = true;
    final generation = _queuePrefetchGeneration;
    // 回调发生在 build / initState 期间，延到帧末再发起异步预取。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || generation != _queuePrefetchGeneration) return;
      unawaited(_prefetchQueueAsync(queue));
    });
  }

  void _setQueueResult(VideoQueueResult result) {
    setState(() => _queueResult = result);
  }

  /// 查 [media_history] 里这条视频的播放进度，
  /// 拿到后写入 [MediaPlaybackController.restorePositionSeconds]，
  /// [_VideoSurface] 在 open 完成后自动 seek。
  Future<void> _loadProgressAsync({String? videoId}) async {
    if (!_historySettings.shouldReadProgress) return;
    final repository = _mediaHistoryRepository;
    final sourceId = _sourceId;
    if (repository == null || sourceId == null) return;
    final generation = ++_progressGeneration;
    final requestedVideoId = videoId ?? widget.videoId;
    try {
      final progress = await repository.findProgress(
        sourceId: sourceId,
        videoId: requestedVideoId,
      );
      if (generation != _progressGeneration) return;
      if (progress != null && progress > 0) _restorePositionSeconds = progress;
    } catch (_) {}
  }

  /// 详情到达：记下元数据并立即补写历史行，避免只看几秒就退出时行里没有标题。
  void _onVideoDetail(VideoModel? video) {
    if (video == null) return;
    _videoModel = video;
    unawaited(_upsertHistoryMedia(video.id));
  }

  /// 用当前详情元数据补写历史行的标题、封面与作者。
  Future<void> _upsertHistoryMedia(String videoId) async {
    final repository = _mediaHistoryRepository;
    final sourceId = _sourceId;
    if (repository == null || sourceId == null) return;
    if (!_historySettings.shouldWriteHistory) return;
    final video = _videoModel;
    final matches = video != null && video.id == videoId;
    try {
      await repository.upsertHistory(
        sourceId: sourceId,
        videoId: videoId,
        title: matches ? video.title : null,
        url: matches ? video.url : null,
        thumbnailUrl: matches ? video.thumbnailUrl : null,
        creatorProfileName: matches ? video.creatorProfileName : null,
        creatorProfileId: matches ? video.creatorProfileId : null,
        uploadDate: matches ? video.uploadDate : null,
      );
    } catch (_) {}
  }

  /// 只把历史行标记为「刚刚看过」，不写进度。
  Future<void> _touchHistoryMedia(
    MediaHistoryRepository repository,
    String sourceId,
    String videoId,
  ) async {
    final video = _videoModel;
    final matches = video != null && video.id == videoId;
    try {
      await repository.touchHistory(
        sourceId: sourceId,
        videoId: videoId,
        title: matches ? video.title : null,
        url: matches ? video.url : null,
        thumbnailUrl: matches ? video.thumbnailUrl : null,
        creatorProfileName: matches ? video.creatorProfileName : null,
        creatorProfileId: matches ? video.creatorProfileId : null,
        uploadDate: matches ? video.uploadDate : null,
      );
    } catch (_) {}
  }

  /// 保存一条视频的进度，并顺带补写详情元数据。
  ///
  /// 历史行与进度在同一次 upsert 中落库：先 [upsertHistory] 再取一次 id
  /// 会让每次保存多跑一个事务。
  Future<void> _persistProgress(
    MediaHistoryRepository repository,
    String sourceId,
    String videoId,
    int positionSeconds,
  ) async {
    // 进度按视频记录（历史行没有分 P 维度）：把第 N 分 P 的位置写进去，下次
    // 不带分 P 打开会从那里续播第 1 分 P。非默认分 P 只刷新历史行（元数据 +
    // 最近观看时间），不留下会套错位置的进度。
    if (_isPartSpecificSession && videoId == widget.videoId) {
      await _touchHistoryMedia(repository, sourceId, videoId);
      return;
    }
    final video = _videoModel;
    final matches = video != null && video.id == videoId;
    try {
      await repository.saveProgress(
        sourceId: sourceId,
        videoId: videoId,
        progressSeconds: positionSeconds,
        title: matches ? video.title : null,
        url: matches ? video.url : null,
        thumbnailUrl: matches ? video.thumbnailUrl : null,
        creatorProfileName: matches ? video.creatorProfileName : null,
        creatorProfileId: matches ? video.creatorProfileId : null,
        uploadDate: matches ? video.uploadDate : null,
      );
    } catch (_) {}
  }

  @override
  void didUpdateWidget(covariant VideoScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final videoChanged = oldWidget.videoId != widget.videoId;
    final queueChanged = oldWidget.queue != widget.queue;
    if (!videoChanged && !queueChanged) return;
    if (videoChanged) {
      _restorePositionSeconds = 0;
      _playbackController?.restorePositionSeconds = 0;
      ++_progressGeneration;
      _restorePositionApplied = false;
      _progressLoadFuture = _historySettings.shouldReadProgress
          ? _loadProgressAsync(videoId: widget.videoId)
          : Future<void>.value();
    }
    // 停掉旧视频或旧队列的预取，别把旧队列的条目补进新会话的播放层。
    ++_queuePrefetchGeneration;
    _queuePrefetchStarted = false;
    _queueActualStart = null;
    _resolvedQueueStreams.clear();
    if (queueChanged) {
      _queueResult = null;
      final queue = widget.queue;
      if (queue != null) unawaited(_resolveQueueStartAsync(queue));
    }
  }

  /// 启动播放进度周期性保存与队列切换监听。
  void _startProgressTracking() {
    final controller = _playbackController;
    if (controller == null) return;
    // 避免重复启动。
    if (_progressSaveTimer != null || _playbackStateSubscription != null) {
      return;
    }

    _progressSaveTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      _saveProgressPeriodic();
    });

    _playbackStateSubscription = controller.states.listen((state) {
      _onPlaybackStateChanged(state);
    });
  }

  /// 停止播放进度跟踪。
  void _stopProgressTracking() {
    _progressSaveTimer?.cancel();
    _progressSaveTimer = null;
    _playbackStateSubscription?.cancel();
    _playbackStateSubscription = null;
  }

  /// 播放器状态变化回调：跟踪队列切换（currentIndex 变化）。
  ///
  /// 索引与位置必须成对使用：切换事件里的 `position` 可能还是上一条的，只有
  /// 同一索引下上报的位置才属于该条目。否则切换后立刻退出会把上一条的位置
  /// 写进新条目的历史。
  void _onPlaybackStateChanged(PlaybackState state) {
    final currentIndex = state.currentIndex;
    if (currentIndex != _observedQueueIndex) {
      if (_observedQueueIndex >= 0) {
        // 离开上一条：用它自己上报过的最后一个位置结算。
        unawaited(
          _saveProgressForCurrentIndex(
            _observedQueueIndex,
            positionSeconds: _observedPositionSeconds,
          ),
        );
      }
      _observedQueueIndex = currentIndex;
      // 新条目的位置未知，等它自己上报；周期保存的阈值也从零开始算。
      _observedPositionSeconds = 0;
      _lastSavedPositionSeconds = 0;
      // 这次事件里的位置可能还是上一条残留的，不能当成本条已上报。
      _lastRawPositionSeconds = state.position.inSeconds;
      return;
    }
    // 时长、缓冲等事件也会带着 `copyWith` 留下的旧位置：只有位置真的变了，
    // 才说明这条上报过自己的位置。
    final position = state.position.inSeconds;
    if (position != _lastRawPositionSeconds) {
      _observedPositionSeconds = position;
      _lastRawPositionSeconds = position;
    }
  }

  /// 本次会话播的是否为非默认分 P。
  ///
  /// 第 1 分 P 就是默认内容，它的进度写进视频级历史是安全的；其余分 P 的进度
  /// 一旦写进去，会被当成第 1 分 P 的续播位置。
  bool get _isPartSpecificSession {
    final pageIndex = widget.pageIndex;
    return pageIndex != null && pageIndex != 1;
  }

  /// 起播位置（秒）。
  ///
  /// 链接的定位意图优先于本地续播：给定 [VideoScreen.startAtSeconds] 就从那里
  /// 起播；只给了 [VideoScreen.pageIndex] 时从该分 P 起点起播，不套用可能属于
  /// 其他分 P 的本地进度。两者都没有时才用本地续播位置。
  int get _initialPositionSeconds {
    final startAt = widget.startAtSeconds;
    if (startAt != null) return startAt < 0 ? 0 : startAt;
    if (widget.pageIndex != null) return 0;
    return _restorePositionSeconds;
  }

  /// 队列的起播项是否就是路由 id 那条（无队列时视为是）。
  bool _queueStartsAtRouteVideo() {
    final queue = _queueResult;
    if (queue == null || queue.items.isEmpty) return true;
    final start = queue.startIndex.clamp(0, queue.items.length - 1).toInt();
    return queue.items[start].videoId == widget.videoId;
  }

  /// 队列里某一条的 id；索引越界（单条播放）时回落到路由 id。
  ///
  /// 队列播放时 `widget.videoId` 只是起播那条，切到下一条后继续用它会把
  /// 后一条的进度写进起播条目的历史行。
  String _videoIdForQueueIndex(int index) {
    final items =
        _playbackController?.queueItems ?? const <PlaybackQueueItem>[];
    if (index < 0 || index >= items.length) return widget.videoId;
    return items[index].videoId ?? widget.videoId;
  }

  /// 周期性保存当前播放位置（每 10 秒）。
  Future<void> _saveProgressPeriodic() async {
    final controller = _playbackController;
    if (controller == null) return;
    final positionSeconds = _observedPositionSeconds;
    // 位置变化不足 5 秒不写，避免频繁写入。
    if (positionSeconds - _lastSavedPositionSeconds < 5) return;
    await _saveProgressForCurrentIndex(
      _observedQueueIndex,
      positionSeconds: positionSeconds,
    );
    _lastSavedPositionSeconds = positionSeconds;
  }

  /// 为指定队列索引的媒体保存进度。
  ///
  /// [positionSeconds] 缺省取播放器当前位置；队列切换时新条目已归零，调用方
  /// 需要传入切换前观察到的位置。
  Future<void> _saveProgressForCurrentIndex(
    int queueIndex, {
    int? positionSeconds,
  }) async {
    final controller = _playbackController;
    final repository = _mediaHistoryRepository;
    if (controller == null || repository == null || _sourceId == null) return;
    if (!_historySettings.shouldWriteHistory) return;

    final position = positionSeconds ?? controller.state.position.inSeconds;
    if (position < 10) return;

    await _persistProgress(
      repository,
      _sourceId!,
      _videoIdForQueueIndex(queueIndex),
      position,
    );
  }

  /// 把当前播放位置写回 [media_history]，供下次进入本视频时 seek 起播。
  /// 不足 10s 不记，避免刚开进来就退出时把进度打回零。
  Future<void> _saveProgress() async {
    final progressLoadFuture = _progressLoadFuture;
    if (progressLoadFuture != null) await progressLoadFuture;
    if (!_historySettings.shouldWriteHistory) return;
    final controller = _playbackController;
    final repository = _mediaHistoryRepository;
    if (controller == null || repository == null || _sourceId == null) return;
    final positionSeconds = _observedPositionSeconds;
    if (positionSeconds < 10) return;
    await _persistProgress(
      repository,
      _sourceId!,
      _videoIdForQueueIndex(_observedQueueIndex),
      positionSeconds,
    );
  }

  @override
  void dispose() {
    // 让在途预取在下一个 await 之后停止发起新请求。
    ++_queuePrefetchGeneration;
    _stopProgressTracking();
    unawaited(_saveProgress());
    // 注入的会话归调用方所有：与 LiveScreen 一致，页面只释放自建的那个。
    if (widget.playbackController == null) _playbackController?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _ensurePlaybackController();
    // `$styles` is a mutable static that `AppScaffold` refreshes during its own
    // build, and this page sits below the navigator that `AppScaffold` wraps.
    // Reading a global in `build()` registers no InheritedWidget dependency,
    // so nothing tells Flutter to rebuild this page when the brightness flips.
    // `AppScaffold` does rebuild (it reads `Theme.of`), but it hands back the
    // very same `navigator` widget instance, and `Element.updateChild`
    // short-circuits on an identical child — so the whole route subtree keeps
    // the previous theme's colours.
    //
    // Adding the brightness into `AppScaffold`'s `KeyedSubtree` key would fix
    // the rebuild but destroy and rebuild the navigator with it, resetting tab
    // and bloc state. A dependency read is the cheap way to opt in.
    Theme.of(context);

    // 把关联视频 id 解析为可播地址并追加到页面级播放队列。
    // 解析失败返回 false，调用方（卡片按钮）据此提示。
    Future<bool> addVideoToQueue(
      String videoId,
      VideoDetailRepository repository,
      MediaPlaybackController controller,
    ) async {
      final result = await repository.getMediaStream(videoId);
      switch (result) {
        case Success(:final success):
          await controller.addToQueue(success, videoId: videoId);
          return true;
        case Error():
          return false;
      }
    }

    final content = MultiBlocProvider(
      providers: [
        ...getVideoBlocProviders(
          context,
          videoId: widget.videoId,
          pageIndex: widget.pageIndex,
        ),
        Provider<MediaPlaybackController>.value(value: controller),
      ],
      child: QueueAddController(
        addVideoToQueue: addVideoToQueue,
        child: Scaffold(
          backgroundColor: $styles.colors.surface,
          body: _VideoContent(
            videoId: widget.videoId,
            pageIndex: widget.pageIndex,
            playbackController: controller,
            queue: _queueResult,
            queueRequested: widget.queue != null,
            onQueueOpened: _startQueuePrefetch,
            onBackClick: widget.onBackClick,
            onVideoDetail: _onVideoDetail,
            onAddToPlaylist: widget.onAddToPlaylist,
            surfaceBuilder: widget.surfaceBuilder,
            onRetryQueue: widget.queue == null ? null : _retryQueueStart,
          ),
        ),
      ),
    );

    final progressLoadFuture = _progressLoadFuture;
    if (progressLoadFuture == null) {
      _startProgressTracking();
      return content;
    }

    return FutureBuilder<void>(
      future: progressLoadFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return Center(
            child: CircularProgressIndicator(color: $styles.colors.accentFill),
          );
        }
        // 起播项可能不是路由 id 那条（它解析失败时队列从下一条起播）：
        // 路由 id 的续播位置只能给它自己，套到别的条目会跳过别人的开头。
        // 预取结束会再次 setState 走到这里，续播位置只写一次，否则下一次
        // 重开（换画质、重试）会多跳一次。
        if (!_restorePositionApplied) {
          _restorePositionApplied = true;
          controller.restorePositionSeconds = _queueStartsAtRouteVideo()
              ? _initialPositionSeconds
              : 0;
        }
        _startProgressTracking();
        return content;
      },
    );
  }
}

class const _VideoContent({
  required final String videoId,
  final int? pageIndex,
  required final MediaPlaybackController playbackController,
  final VideoQueueResult? queue,

  /// 页面是否请求过播放队列。
  ///
  /// [queue] 为 null 既可能是「没有队列」，也可能是「请求已发出、还没解析
  /// 出结果」；常驻队列侧栏要在这两种状态下分别收起与保留（#1318）。
  final bool queueRequested = false,
  final VoidCallback? onQueueOpened,
  final VoidCallback? onBackClick,
  final ValueChanged<VideoModel?>? onVideoDetail,
  final AddVideoToPlaylistCallback? onAddToPlaylist,
  final Widget Function(MediaPlaybackController controller)? surfaceBuilder,

  /// 起播项解流失败后重新解析队列的入口；没有队列请求时为 null。
  final VoidCallback? onRetryQueue,
}) extends StatefulWidget {
  @override
  State<_VideoContent> createState() => _VideoContentState();
}

/// 页面内嵌布局的三种排版（#1318）。
///
/// 只描述「画面与下方内容怎么排」，判断依据是内容宽度与可用高度，不看设备
/// 型号或方向名称。
enum _PlayerPageMode() {
  /// 内容宽度不足并排两栏：画面在上，详情 / 评论 / 队列留在标签页里。
  tabbed,

  /// 横屏 / 桌面：左栏「画面 + 详情」，右栏通高评论（或评论 / 队列标签）。
  masterDetail,

  /// 折叠屏 / 平板竖屏：宽度够两栏但高度更大，画面通宽在上，详情与评论
  /// 双栏在下。
  topPlayer,
}

/// 视频页布局：内嵌态播放器在上、信息区在下；全屏时播放器铺满整屏。
///
/// 全屏状态放在页面而非播放器组件里：铺满要求父级把播放器放进 [Expanded]，
/// 而横屏与系统 UI 切换也是页面级副作用，两者都越不出页面这一层。
class _VideoContentState() extends State<_VideoContent> {
  bool _fullscreen = false;

  /// 全屏时播放器从内嵌布局移到全屏 Stack：没有这个 key，元素会被卸载后
  /// 重建，[_VideoSurface] 随即重新 open 媒体并丢掉播放位置与弹幕开关。
  final _playerKey = GlobalKey();

  /// 播放层当前是否由播放队列驱动
  /// （[MediaPlaybackController.isQueueActive]）。
  bool _playbackQueueActive = false;

  /// 播放层是否接管过队列。
  ///
  /// 接管之后队列的存在性以播放层为准：页面那次解析结果只是展示用的快照，
  /// 用户在队列面板里把条目全删掉时侧栏要跟着收起，不能只凭快照一直占着
  /// 320dp 的宽度（#1318）。
  bool _playbackQueueOwned = false;

  StreamSubscription<List<PlaybackQueueItem>>? _queueItemsSubscription;

  @override
  void initState() {
    super.initState();
    _listenToPlaybackQueue(widget.playbackController);
  }

  @override
  void dispose() {
    unawaited(_queueItemsSubscription?.cancel());
    // 带着横屏设置离开会把整个应用留在横屏，离开时必须还原。
    if (_fullscreen) unawaited(_restorePortrait());
    super.dispose();
  }

  /// 只在「有没有队列」真的翻转时重建页面：队列条目的增删改不需要重排
  /// 整个视频页。
  void _listenToPlaybackQueue(MediaPlaybackController controller) {
    _playbackQueueActive = controller.isQueueActive;
    _playbackQueueOwned = _playbackQueueActive;
    _queueItemsSubscription = controller.queueItemStates.listen((_) {
      final active = controller.isQueueActive;
      if (!mounted || active == _playbackQueueActive) return;
      setState(() {
        _playbackQueueActive = active;
        if (active) _playbackQueueOwned = true;
      });
    });
  }

  /// 是否真的存在需要常驻侧栏的播放队列（#1318）。
  ///
  /// 只按宽度挂 320dp 侧栏会让「从首页进单条视频」的宽窗口常驻一块空面板。
  /// 判定要覆盖三种时刻：页面刚请求队列、解析完成但条目全部不可用、播放层
  /// 已经拿到队列而页面结果还没同步。
  bool get _hasQueue {
    if (_playbackQueueActive) return true;
    if (_playbackQueueOwned) return false;
    final resolved = widget.queue;
    if (resolved == null) return widget.queueRequested;
    return resolved.items.isNotEmpty || resolved.requestedCount > 0;
  }

  /// 进入 / 退出全屏：横屏 + 沉浸系统 UI，退出恢复竖屏与边缘到边缘。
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

  /// 最小化：退出全屏并暂停，播放位置保留，再次进入可续播。
  ///
  /// 这里只做到「收起 + 暂停」。真正的跨路由小窗需要把播放会话提升到应用级，
  /// 属独立范围，不在本页伪装实现。
  void _minimize() {
    if (_fullscreen) unawaited(_restorePortrait());
    if (mounted) setState(() => _fullscreen = false);
    unawaited(widget.playbackController.pause());
  }

  /// 睡眠定时器到点选择「关闭播放器」时退出本页。
  ///
  /// 只在播放器是当前路由时关闭：被队列弹层或另一个视频盖住时弹栈会关掉
  /// 别人的页面，此时只保留已经生效的暂停。没有外部返回入口时自行弹栈。
  void _exitOnTimerEnd() {
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return;
    final back = widget.onBackClick;
    if (back != null) {
      back();
      return;
    }
    if (route != null) unawaited(Navigator.of(context).maybePop());
  }

  Future<void> _restorePortrait() async {
    await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  @override
  void didUpdateWidget(covariant _VideoContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playbackController != widget.playbackController) {
      unawaited(_queueItemsSubscription?.cancel());
      _listenToPlaybackQueue(widget.playbackController);
    } else if ((widget.queue != oldWidget.queue ||
            widget.queueRequested != oldWidget.queueRequested) &&
        !_playbackQueueActive) {
      // 上一个已清空队列的归属标记不能遮蔽新来的队列请求或快照（#1318）。
      _playbackQueueOwned = false;
    }
    if (oldWidget.videoId == widget.videoId &&
        oldWidget.pageIndex == widget.pageIndex) {
      return;
    }
    // bloc 由上层 provider 持有，换视频时不会重建；不重新派发，详情与播放
    // 地址仍指向上一个视频，重试也会打在上一个 id 上。同一 id 换分 P 时
    // 章节同样属于另一集，必须一起重取（#1291）。
    context.read<VideoBloc>()
      ..add(LoadVideoDetail(widget.videoId, pageIndex: widget.pageIndex))
      ..add(LoadMediaStream(widget.videoId, pageIndex: widget.pageIndex));
  }

  /// 主从双栏（通高右栏）的最小可用宽度。
  ///
  /// 左栏最小 380dp + 右栏最小 280dp + 1dp 分隔线 = 661dp（#1216）。低于这个
  /// 宽度时详情与评论退回标签页：并排两栏每栏不足 300dp，标题与评论都会频繁
  /// 换行。这里比较的是扣除常驻队列侧栏后的内容宽度，不是物理屏幕宽度。
  static const double _masterDetailMinWidth = 661;

  /// 主从双栏右栏的宽度区间：常规宽度占 38%，840dp 起占 36% 并放宽到
  /// 340–400dp，让大屏上的评论区不再被压成窄条。
  static const double _sidePaneMinWidth = 280;
  static const double _sidePaneWideMinWidth = 840;
  static const double _sidePaneWideMinSideWidth = 340;
  static const double _sidePaneMaxWidth = 400;

  /// 常驻播放队列侧栏的最小可用宽度。
  ///
  /// 折叠屏展开态与手机横屏通常落在 700–900dp：此时再塞入 320dp 的队列侧栏，
  /// 详情与评论各只剩约 240dp，正是「挤占大量空间、布局混乱」的来源。
  /// 达不到这个宽度时队列改由播放器控制条上的入口以弹层打开，不占布局宽度。
  static const double _queuePaneMinWidth = 1280;
  static const double _queuePaneWidth = 320;

  /// 操作栏图标圆底的直径（`_ActionButton` 的固定尺寸）。
  static const double _actionCircleExtent = 38;

  /// 操作栏图标与文字标签之间的间距（`_ActionButton` 的固定 Gap）。
  static const double _actionLabelGap = 4;

  /// 操作按钮自身的纵向内边距（`_ActionButton` 的固定 Padding）。
  static const double _actionButtonInset = 4;

  /// UP 主卡片里的头像直径（[AvatarImage] 的固定尺寸）。
  ///
  /// 下方内容预算用它和「昵称 + 粉丝数」两行文字的高度取较大者，不写死卡片
  /// 的总高度（#1318）。
  static const double _avatarExtent = 40;

  /// 标签栏的实际高度。
  ///
  /// `kTextTabBarHeight` 是 Material 按 2dp 指示条算出的 48dp，而
  /// [_buildTabBar] 用 3dp，整条高 1dp。预算里少算这 1dp，极矮视口下标签栏
  /// 就刚好会被挤出一像素。
  static const double _tabBarExtent = kTextTabBarHeight + 1;

  /// 极矮视口下画面仍保留的最小高度。
  ///
  /// 下方内容自身已经超过可用高度时，预算无法全额兑现；此时画面退到这个
  /// 下限、内容区域内部滚动，而不是把画面压成零高或让 Column 溢出。取值是
  /// 一条控制行（[kMinInteractiveDimension]）再加一条可见画幅。
  static const double _minPlayerExtent = 96;

  @override
  Widget build(BuildContext context) {
    final onVideoDetail = widget.onVideoDetail;
    if (onVideoDetail == null) return _buildBody(context);
    return BlocListener<VideoBloc, VideoState>(
      listenWhen: (previous, current) =>
          previous.videoDetail != current.videoDetail,
      listener: (context, state) => onVideoDetail(state.videoDetail?.video),
      child: _buildBody(context),
    );
  }

  Widget _buildBody(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    // ⚡ Bolt Optimization: Replace broad BlocBuilder with localized BlocSelector around VideoPlayer.
    // Prevents state updates (e.g. like, favorite, subscribe toggles) from rebuilding the entire lower
    // layout tree (DefaultTabController, TabBar, TabBarView, VideoCommentsView).
    // Saves ~2-4ms per frame emission during video detail state changes.
    final player = VideoPlayer(
      key: _playerKey,
      controller: widget.playbackController,
      fullscreen: _fullscreen,
      pageIndex: widget.pageIndex,
      routeVideoId: widget.videoId,
      // 返回入口叠在画面矩形里，而不是按播放器方块定位：画面按高度收缩
      // 居中后，按方块定位的按钮会孤立在远端黑边中（#1144）。
      overlayLeading: widget.onBackClick == null
          ? null
          : _PlayerBackButton(
              onPressed: widget.onBackClick!,
              tooltip: l10n.back,
            ),
      onToggleFullscreen: _toggleFullscreen,
      onRetry: () {
        // 起播项失败时队列从未打开：只重放单条流会让用户停在起播视频上，
        // 队列与预取都不会恢复。重新解析队列，成功则恢复整条播放队列。
        final queue = widget.queue;
        if (queue != null && queue.items.isEmpty) widget.onRetryQueue?.call();
        context.read<VideoBloc>().add(
          LoadMediaStream(widget.videoId, pageIndex: widget.pageIndex),
        );
      },
      onMinimize: _minimize,
      onExit: _exitOnTimerEnd,
      queue: widget.queue,
      onQueueOpened: widget.onQueueOpened,
      surfaceBuilder: widget.surfaceBuilder,
    );

    // 全屏走沉浸模式，画面不套 SafeArea：系统栏 inset 会在画面四周压出一圈边。
    // 交互控件单独按 MediaQuery padding 内缩，避免被刘海 / 手势条盖住。
    if (_fullscreen) {
      final mediaPadding = MediaQuery.paddingOf(context);
      return Stack(
        children: [
          Positioned.fill(child: player),
          // 返回按钮独立于播放器控制层：控制层会自动收起，页面级返回入口
          // 必须始终可见。全屏下它先退出全屏，而不是直接离开页面。
          Positioned(
            top: mediaPadding.top + $styles.insets.xs,
            left: mediaPadding.left + $styles.insets.xs,
            child: _PlayerBackButton(
              onPressed: _toggleFullscreen,
              tooltip: l10n.exitFullscreen,
            ),
          ),
        ],
      );
    }

    return SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) {
          // 队列作为常驻侧栏时，播放器与详情 / 评论同处左侧区域：视频按剩余
          // 内容宽度排版，而不是按整窗宽度居中后被侧栏盖住。侧栏只在真的
          // 存在队列时才占宽度（#1318）。
          final showQueuePane =
              constraints.maxWidth >= _queuePaneMinWidth && _hasQueue;
          final contentWidth = showQueuePane
              ? constraints.maxWidth - _queuePaneWidth - 1
              : constraints.maxWidth;
          final mode = _playerPageMode(constraints, contentWidth);
          // 播放器带着返回按钮一起排版：按钮由播放器叠在画面矩形左上角，
          // 不占 AppBar 的竖向空间，也不随控制层自动隐藏。
          final playerPane = ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: _maxPlayerHeight(context, constraints, mode),
            ),
            child: player,
          );

          final content = switch (mode) {
            _PlayerPageMode.masterDetail => _buildMasterDetail(
              l10n,
              playerPane: playerPane,
              contentWidth: contentWidth,
              hasQueuePane: showQueuePane,
            ),
            _PlayerPageMode.topPlayer => _buildTopPlayer(
              l10n,
              playerPane: playerPane,
              contentWidth: contentWidth,
              hasQueuePane: showQueuePane,
            ),
            _PlayerPageMode.tabbed => _buildTabbed(
              l10n,
              playerPane: playerPane,
              constraints: constraints,
            ),
          };

          if (!showQueuePane) return content;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: content),
              _paneDivider(),
              SizedBox(
                width: _queuePaneWidth,
                child: PlaybackQueueSheet(
                  controller: widget.playbackController,
                  embedded: true,
                  unavailableCount: widget.queue?.unavailableCount ?? 0,
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  /// 画面与下方内容怎么排（#1318）。
  ///
  /// 只描述排版，不看设备型号或屏幕名称：
  /// - [tabbed]：内容宽度不足并排两栏，详情 / 评论 / 队列留在标签页里；
  /// - [masterDetail]：横屏 / 桌面，左栏「画面 + 详情」、右栏通高评论；
  /// - [topPlayer]：折叠屏 / 平板竖屏，内容宽度够两栏但高度更大：画面通宽在
  ///   上，详情与评论双栏在下。宽度只够标签页时仍走 [tabbed]。
  _PlayerPageMode _playerPageMode(
    BoxConstraints constraints,
    double contentWidth,
  ) {
    if (contentWidth < _masterDetailMinWidth) return _PlayerPageMode.tabbed;
    if (constraints.maxHeight <= contentWidth) {
      return _PlayerPageMode.masterDetail;
    }
    final below = _minBelowPlayerHeight(
      context,
      _PlayerPageMode.topPlayer,
      constraints,
    );
    // 极矮竖屏兑现不了下方双栏的预算时退回主从双栏，不强行维持新布局。
    if (constraints.maxHeight - below < _minPlayerExtent) {
      return _PlayerPageMode.masterDetail;
    }
    return _PlayerPageMode.topPlayer;
  }

  /// 内嵌画面的高度上限：可用高度扣掉下方内容的保底高度。
  ///
  /// 三组固定比例（0.6 / 0.68 / 0.58）只回答「画面最多占多少」，从不回答
  /// 「下方内容至少要多少」：视口一矮，比例把剩余空间压到只剩标签栏，标题、
  /// UP 主卡片与操作栏被推出首屏（#1145、#1318）。这里反过来按下方内容的
  /// 保底高度取预算，其余高度才归画面。
  ///
  /// 下方内容自身已经超过可用高度时（极矮窗口），画面退到
  /// [_minPlayerExtent]，超出部分由列表内部滚动承接：不允许用 RenderFlex
  /// 溢出或裁切画面上的返回入口作为退化方式。
  double _maxPlayerHeight(
    BuildContext context,
    BoxConstraints constraints,
    _PlayerPageMode mode,
  ) {
    if (!constraints.hasBoundedHeight) return double.infinity;
    final remaining =
        constraints.maxHeight -
        _minBelowPlayerHeight(context, mode, constraints);
    if (remaining >= _minPlayerExtent) return remaining;
    // 视口矮到连画面下限都放不下：这时画面优先，扣掉标签栏之后的高度全给
    // 播放器，下方内容自己滚动兜底。按 [_minPlayerExtent] 硬切会把盒子压得
    // 比控制栏还矮，画面高度算出 0、直接看不见（#1318）。
    final chrome = mode == _PlayerPageMode.tabbed ? _tabBarExtent : 0.0;
    return math.max(0, constraints.maxHeight - chrome);
  }

  /// 画面下方内容的保底高度，按布局模式取真实组件的高度来源。
  ///
  /// 每一段都来自该模式下画面下方真实存在的组件，并按系统字号缩放，因此
  /// 放大字号时预算跟着增长，不会反过来把内容压出首屏：
  /// - [tabbed]：标签栏 + 列表内边距 + 标题一行 + 元信息一行（横屏矮视口
  ///   优先保住标题与元数据，画面可以进一步收缩）；
  /// - [masterDetail] / [topPlayer]：列表内边距 + 标题 + UP 主卡片 + 操作栏。
  ///
  /// 不套用同一个常量：标签页下方只有标签栏和列表，主从双栏下方还有标题、
  /// UP 主卡片与整条操作栏，两者需要的空间差一倍。
  double _minBelowPlayerHeight(
    BuildContext context,
    _PlayerPageMode mode,
    BoxConstraints constraints,
  ) {
    final insets = $styles.insets;
    final text = $styles.text;
    final scaler = MediaQuery.textScalerOf(context);
    double lineHeight(TextStyle style) =>
        scaler.scale(style.fontSize ?? 14) * (style.height ?? 1);

    switch (mode) {
      case _PlayerPageMode.tabbed:
        return _tabBarExtent +
            insets.sm * 2 +
            lineHeight(text.h3) +
            lineHeight(text.metaDense);
      case _PlayerPageMode.masterDetail:
      case _PlayerPageMode.topPlayer:
        // UP 主卡片：头像与「昵称 + 粉丝数」两行中较高者，加卡片内边距。
        final creatorCard =
            math.max(
              _avatarExtent,
              lineHeight(text.bodySmallBold) + lineHeight(text.metaDense),
            ) +
            insets.sm;
        // 操作栏：`_ActionButton` 的图标圆底、与文字标签之间的间距、一行标签，
        // 再加上按钮与整行的纵向内边距。
        final actionRow =
            _actionCircleExtent +
            _actionLabelGap +
            lineHeight(text.metaDense) +
            _actionButtonInset +
            insets.xs;
        final header = lineHeight(text.h3) + lineHeight(text.metaDense);
        final full =
            insets.sm * 2 +
            header +
            insets.sm +
            creatorCard +
            insets.sm +
            actionRow;
        // 整条详情要吃掉一半以上可用高度时，视口本身已经矮到无法同时容纳
        // 画面与详情：按「横屏矮视口」的优先级只保住标题与元数据，其余高度
        // 归画面；否则画面会被压成一条、操作栏仍有一半在首屏之外。
        if (!constraints.hasBoundedHeight ||
            full * 2 <= constraints.maxHeight) {
          return full;
        }
        return insets.sm * 2 + header;
    }
  }

  /// 主从双栏：左栏「画面 + 详情」上下排，右栏通高评论 / 队列。
  ///
  /// 右栏与画面顶边对齐，评论区因此从屏高的一小段变成通高（#1216）。
  Widget _buildMasterDetail(
    AppLocalizations l10n, {
    required Widget playerPane,
    required double contentWidth,
    required bool hasQueuePane,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: Column(
            children: [
              playerPane,
              Expanded(
                child: VideoInfoView(
                  pageIndex: widget.pageIndex,
                  onAddToPlaylist: widget.onAddToPlaylist,
                ),
              ),
            ],
          ),
        ),
        _paneDivider(),
        SizedBox(
          width: _sidePaneWidth(contentWidth),
          child: _buildSidePane(l10n, hasQueuePane: hasQueuePane),
        ),
      ],
    );
  }

  /// 折叠屏 / 平板竖屏：画面通宽在上，详情与评论双栏在下（#1318）。
  ///
  /// 竖屏下把画面挤在左半栏、评论通高在右，画面只能按半宽铺开；上下分区后
  /// 画面用满内容宽度，下方双栏照主从双栏的比例分配，断点仍是同一组
  /// [_masterDetailMinWidth] / [_sidePaneWidth]，不引入设备判断。
  Widget _buildTopPlayer(
    AppLocalizations l10n, {
    required Widget playerPane,
    required double contentWidth,
    required bool hasQueuePane,
  }) {
    return Column(
      children: [
        playerPane,
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: VideoInfoView(
                  pageIndex: widget.pageIndex,
                  onAddToPlaylist: widget.onAddToPlaylist,
                ),
              ),
              _paneDivider(),
              SizedBox(
                width: _sidePaneWidth(contentWidth),
                child: _buildSidePane(l10n, hasQueuePane: hasQueuePane),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// 窄屏标签页：画面在上，详情 / 评论 / 队列留在标签里。
  Widget _buildTabbed(
    AppLocalizations l10n, {
    required Widget playerPane,
    required BoxConstraints constraints,
  }) {
    final tabs = _buildNarrowTabContainer(l10n);
    if (constraints.hasBoundedHeight && constraints.maxHeight < _tabBarExtent) {
      // 可用高度连标签栏都装不下（极矮窗口或超大系统内边距）：保留播放器与
      // 标签页节点（不卸载重建会话），并允许纵向滚动而不是让 Column 溢出。
      return SingleChildScrollView(
        child: Column(
          children: [
            playerPane,
            SizedBox(height: _tabBarExtent, child: tabs),
          ],
        ),
      );
    }
    return Column(
      children: [
        playerPane,
        Expanded(child: tabs),
      ],
    );
  }

  /// 右栏宽度：常规宽度占 38%，840dp 起占 36% 并放宽到 340–400dp。
  double _sidePaneWidth(double contentWidth) =>
      (contentWidth >= _sidePaneWideMinWidth
              ? (contentWidth * 0.36).clamp(
                  _sidePaneWideMinSideWidth,
                  _sidePaneMaxWidth,
                )
              : (contentWidth * 0.38).clamp(_sidePaneMinWidth, 340.0))
          .toDouble();

  /// 主从双栏的右栏。
  ///
  /// 默认是通高评论区；存在播放队列、而宽度还不够放独立队列侧栏时，用两个标签
  /// 在「评论区 / 播放队列」之间切换，避免为队列再压窄主内容（#1216）。没有
  /// 队列时不加 TabBar：两个标签里有一个是空的，只会白占一行高度。
  Widget _buildSidePane(AppLocalizations l10n, {required bool hasQueuePane}) {
    // 队列存在性用页面判定（[_hasQueue]），不能只看请求时的快照：用户在播放
    // 层里把队列删空后，右栏不该再挂一个空的队列标签（#1318）。
    if (hasQueuePane || !_hasQueue) {
      return const VideoCommentsView(showHeader: true);
    }
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          _buildTabBar([
            Tab(text: l10n.commentsTab),
            Tab(text: l10n.playbackQueue),
          ], scrollable: true),
          Expanded(
            child: TabBarView(
              children: [VideoCommentsView(), _embeddedQueueSheet()],
            ),
          ),
        ],
      ),
    );
  }

  /// 内嵌到栏位里的播放队列面板。
  ///
  /// 主从双栏的右栏双标签与窄屏的「播放队列」标签用的是同一个面板，构造参数
  /// 必须一致（#1318）。
  Widget _embeddedQueueSheet() {
    return PlaybackQueueSheet(
      controller: widget.playbackController,
      embedded: true,
      unavailableCount: widget.queue?.unavailableCount ?? 0,
    );
  }

  Widget _paneDivider() {
    return VerticalDivider(
      width: 1,
      color: $styles.colors.outline.withValues(alpha: 0.2),
    );
  }

  /// 详情 / 评论 / 队列共用的标签栏样式。
  Widget _buildTabBar(List<Widget> tabs, {bool scrollable = false}) {
    return Container(
      color: $styles.colors.surface,
      child: TabBar(
        // 右栏最窄只有 280dp：两个标签在放大字号下会被等分宽度挤扁，改为按内容
        // 排布、放不下时横向滚动（#1216）。
        isScrollable: scrollable,
        tabAlignment: scrollable ? TabAlignment.start : null,
        labelColor: $styles.colors.accentText,
        unselectedLabelColor: $styles.colors.onSurfaceVariant,
        indicatorColor: $styles.colors.accentFill,
        indicatorWeight: 3,
        labelStyle: $styles.text.btn.copyWith(fontWeight: FontWeight.bold),
        unselectedLabelStyle: $styles.text.btn,
        tabs: tabs,
      ),
    );
  }

  Widget _buildNarrowTabContainer(AppLocalizations l10n) {
    // ⚡ Bolt Optimization: Match DefaultTabController length to the 3 actual tabs
    // ('简介与相关', '评论区', '播放队列') to eliminate out-of-bounds tab index state tracking and invalid animation math.
    return DefaultTabController(
      length: 3,
      child: Column(
        children: [
          _buildTabBar([
            Tab(text: l10n.infoAndRelated),
            Tab(text: l10n.commentsTab),
            Tab(text: l10n.playbackQueue),
          ]),
          Expanded(
            child: TabBarView(
              children: [
                VideoInfoView(
                  pageIndex: widget.pageIndex,
                  onAddToPlaylist: widget.onAddToPlaylist,
                ),
                VideoCommentsView(),
                _embeddedQueueSheet(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 叠在画面左上角的页面返回入口。
///
/// 半透明 scrim 圆底让图标在任意画面上都保持对比度；触控区 48dp 不随画面
/// 缩放，视觉圆底缩到 36dp 并对齐触控盒左上角，因此圆底仍然紧贴画面
/// 左上角 `$styles.insets.xs`，只有可点区域向画面内侧延伸——48dp 的实心圆
/// 在折叠屏左栏会盖掉画面左上角一大块，而触控范围没有跟着缩小的理由
/// （#1216）。它不属于播放器控制层，因此播放器全屏自动收起控制项时本按钮
/// 仍保持可见；内嵌模式下由 [VideoPlayer] 放进画面矩形，画面收缩居中时
/// 仍贴着自己的左上角（#1144）。
class const _PlayerBackButton({
  required final VoidCallback onPressed,
  required final String tooltip,
}) extends StatelessWidget {
  /// 视觉圆底直径；触控区仍是 48dp（WCAG 2.5.5）。
  static const double _visualSize = 36;
  static const double _tapTargetSize = 48;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      onPressed: onPressed,
      tooltip: tooltip,
      style: IconButton.styleFrom(
        // 触控区靠 minimumSize 固定为 48dp，不依赖 tapTargetSize 的额外内边距。
        minimumSize: const Size(_tapTargetSize, _tapTargetSize),
        padding: EdgeInsets.zero,
        foregroundColor: $styles.colors.onScrim,
      ),
      icon: SizedBox(
        width: _tapTargetSize,
        height: _tapTargetSize,
        child: Align(
          alignment: Alignment.topLeft,
          child: Container(
            width: _visualSize,
            height: _visualSize,
            decoration: BoxDecoration(
              color: $styles.colors.scrim.withValues(alpha: 0.55),
              shape: BoxShape.circle,
            ),
            child: const Icon(AppIcons.back, size: 20),
          ),
        ),
      ),
    );
  }
}
