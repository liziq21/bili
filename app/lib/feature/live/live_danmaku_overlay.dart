import 'dart:async';

import 'package:clock/clock.dart';
import 'package:data/data.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logging/logging.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/repository/danmaku_repository.dart';
import '../../../datastore/preferences_data_source.dart';
import '../../../main.dart';
import '../../player/media_playback_controller.dart';
import '../../player/danmaku/danmaku_live_feed.dart';
import '../../player/danmaku/danmaku_painter.dart';
import '../../player/danmaku/danmaku_settings.dart';

final _log = Logger('LiveDanmakuOverlay');

/// 直播弹幕浮层。
///
/// 订阅 [DanmakuRepository.liveDanmaku] 的实时弹幕流，以到达时刻为
/// 起点驱动共享 [DanmakuPainter] 渲染。弹幕参数通过
/// [PreferencesDataSource] 的广播流即时生效。
class const LiveDanmakuOverlay({
  super.key,
  required final MediaPlaybackController controller,
  required final int roomId,
  // 画面在容器内按 contain 显示时的宽高比。给出后浮层收缩到画面矩形，
  // 全屏 / 黑边场景下弹幕不会画到画面之外。
  final double? aspectRatio,
}) extends StatefulWidget {
  @override
  State<LiveDanmakuOverlay> createState() => LiveDanmakuOverlayState();
}

/// 公开仅为了让测试断言 20 Hz 定时器的生命周期。
class LiveDanmakuOverlayState()
    extends State<LiveDanmakuOverlay>
    with WidgetsBindingObserver {
  /// 至少保留一个完整滚动窗口，防止配置的滚动时长超过 10 秒时，
  /// 仍在屏幕上的弹幕被提前裁掉。
  static const _minWindow = Duration(seconds: 10);

  static const _tickInterval = Duration(milliseconds: 50);

  Duration get _window {
    final seconds = _settings.regularDuration + 1;
    final configured = Duration(milliseconds: (seconds * 1000).ceil());
    return configured > _minWindow ? configured : _minWindow;
  }

  /// 早于该时刻的弹幕已经滚出保留窗口。
  Duration get _cutoff => _elapsed - _window;

  /// 从第一条弹幕开始算起的到达时长。
  Duration get _elapsed => clock.now().difference(_streamStart);

  /// 一条弹幕从开始到完全滚出画面所需的时长，与 `DanmakuTimeline` 一致。
  Duration get _scrollDuration =>
      Duration(microseconds: (_settings.regularDuration * 1e6).round());

  /// 画面上是否还有弹幕。
  ///
  /// `DanmakuTimeline.slotsAt` 只返回开始时刻落在
  /// `(position - regularDuration, position]` 的弹幕；缓冲按追加顺序存储，
  /// 且 [_nextStartTime] 保证开始时刻非降序，因此最后一条即开始时刻最晚、
  /// 最晚离场的一条，它一旦过期，整屏就空了。
  bool get _hasVisibleComment {
    final last = _feed.last;
    return last != null && last.startTime + _scrollDuration > _elapsed;
  }

  /// 直播弹幕的有界缓冲；每到达一条就追加，按保留窗口裁剪。
  final DanmakuLiveFeed _feed = DanmakuLiveFeed();

  /// 交给绘制层的不可变快照，只在缓冲变化时重建。
  DanmakuLiveFeedSnapshot _snapshot = DanmakuLiveFeedSnapshot.empty;
  final DanmakuRenderCache _renderCache = DanmakuRenderCache();
  DanmakuSettings _settings = const DanmakuSettings();
  StreamSubscription<DanmakuComment>? _danmakuSubscription;
  List<StreamSubscription>? _settingSubscriptions;
  Timer? _ticker;
  int _settingsLoadId = 0;
  DateTime _streamStart = clock.now();

  /// 页面是否被其他路由盖住（[TickerMode] 由覆盖它的 `Overlay` 关闭）。
  bool _visible = true;

  /// 应用是否在前台。`Timer.periodic` 不受 [TickerMode] 约束，切到后台时
  /// 必须靠 [WidgetsBindingObserver] 手动停表。
  bool _appActive = true;

  /// 只有 `resumed` 与 `inactive` 仍可能产生用户可见的帧。
  ///
  /// 桌面端窗口失焦会进入 `inactive`，此时画面仍可见，不能因此停表；
  /// 真正不可见的是 `hidden` / `paused` / `detached`。
  static bool _isForeground(AppLifecycleState state) => switch (state) {
    AppLifecycleState.resumed || AppLifecycleState.inactive => true,
    AppLifecycleState.hidden ||
    AppLifecycleState.paused ||
    AppLifecycleState.detached => false,
  };

  @override
  void initState() {
    super.initState();
    // 页面可能在应用已进入非 resumed 状态后才挂载（例如从任务切换器回来
    // 前推入路由）；不读当前状态会让定时器在后台启动。
    _appActive = _isForeground(
      WidgetsBinding.instance.lifecycleState ?? AppLifecycleState.resumed,
    );
    WidgetsBinding.instance.addObserver(this);
    _streamStart = clock.now();
    unawaited(_load());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = TickerMode.valuesOf(context).enabled;
    if (visible == _visible) return;
    _visible = visible;
    // 紧接的 build 会重建，无需 setState；顺手丢掉不可见期间过期的弹幕。
    if (visible) _pruneExpired();
    _syncTicker();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final active = _isForeground(state);
    if (active == _appActive) return;
    _appActive = active;
    // 回到前台不会自动触发重建；不重建的话，后台期间过期的弹幕会冻结在
    // 最后一帧，直到下一条弹幕到达才消失。页面仍被盖住时由下一次可见的
    // build 裁剪，不必为隐藏路由排帧。
    if (active && _visible && !_feed.isEmpty) setState(_pruneExpired);
    _syncTicker();
  }

  Future<void> _load() async {
    final preferences = context.read<PreferencesDataSource?>();
    if (preferences == null) return;
    final settings = await DanmakuSettings.load(preferences);
    if (!mounted) return;
    setState(() => _settings = settings);
    _subscribeSettings(preferences);
    _subscribeDanmaku();
  }

  void _subscribeSettings(PreferencesDataSource preferences) {
    _settingSubscriptions?.forEach((s) => s.cancel());
    _settingSubscriptions = [
      preferences
          .streamOf(PreferencesKey.danmakuEnabled)
          .listen((_) => _reloadSettings()),
      preferences
          .streamOf(PreferencesKey.danmakuRegularDuration)
          .listen((_) => _reloadSettings()),
      preferences
          .streamOf(PreferencesKey.danmakuOpacity)
          .listen((_) => _reloadSettings()),
      preferences
          .streamOf(PreferencesKey.danmakuFontSize)
          .listen((_) => _reloadSettings()),
      preferences
          .streamOf(PreferencesKey.danmakuOutlineRadius)
          .listen((_) => _reloadSettings()),
      preferences
          .streamOf(PreferencesKey.danmakuDensity)
          .listen((_) => _reloadSettings()),
    ];
  }

  Future<void> _reloadSettings() async {
    final preferences = context.read<PreferencesDataSource?>();
    if (preferences == null) return;
    // 多个偏好键各自触发重载，完成顺序不保证与发起顺序一致；只应用最后一次
    // 发起的结果，否则旧结果会把新设置覆盖回去。
    final loadId = ++_settingsLoadId;
    final settings = await DanmakuSettings.load(preferences);
    if (!mounted || loadId != _settingsLoadId) return;
    setState(() {
      _settings = settings;
      _pruneExpired();
    });
    _syncTicker();
  }

  void _subscribeDanmaku() {
    _danmakuSubscription?.cancel();
    final repository = context.read<DanmakuRepository?>();
    if (repository == null) return;
    _danmakuSubscription = repository
        .liveDanmaku(widget.roomId)
        .listen(
          (comment) {
            if (!mounted) return;
            final stamped = DanmakuComment(
              startTime: _nextStartTime(),
              mode: comment.mode,
              fontSize: comment.fontSize,
              colorArgb: comment.colorArgb,
              content: comment.content,
              rowId: comment.rowId,
            );
            void applyComment() {
              _feed.append(stamped);
              _pruneExpired();
            }

            // 页面被盖住或应用在后台时没有一帧是可见的，累积弹幕但不排帧；
            // 下一次可见的 build 会带上这些弹幕。
            if (_visible && _appActive) {
              setState(applyComment);
            } else {
              applyComment();
            }
            _syncTicker();
          },
          onError: (Object error, StackTrace stackTrace) {
            _log.warning('Live danmaku stream failed', error, stackTrace);
          },
        );
  }

  /// 新弹幕的开始时刻。
  ///
  /// 系统时钟回拨会让到达时刻早于上一条，缓冲就不再按开始时刻升序，
  /// 增量时间线与 [_hasVisibleComment] 都依赖这个顺序；夹到上一条之后。
  Duration _nextStartTime() {
    final arrival = _elapsed;
    final last = _feed.last;
    if (last == null || arrival > last.startTime) return arrival;
    return last.startTime;
  }

  /// 丢弃已经滚出保留窗口的弹幕。
  ///
  /// 只在收到新弹幕与设置变化时调用。定时器**不**做逐条裁剪。裁剪只推进
  /// 缓冲的已裁剪起点，并刷新交给绘制层的快照；增量时间线据此移除已离屏
  /// 条目，但保留轨道占用状态，仍在滚动中的弹幕不会重新排轨跳行。
  void _pruneExpired() {
    _feed.pruneBefore(_cutoff);
    _snapshot = _feed.snapshot();
  }

  /// 定时器只在「弹幕开启、页面可见、应用在前台且画面上还有弹幕」时存在。
  ///
  /// 关闭弹幕时 [build] 直接返回空 widget；页面被盖住或应用切到后台时
  /// 没有一帧是用户能看到的，继续 20 Hz 重建只是白白耗电。
  void _syncTicker() {
    if (!mounted ||
        !_settings.enabled ||
        !_visible ||
        !_appActive ||
        !_hasVisibleComment) {
      _stopTicker();
      return;
    }
    _ticker ??= Timer.periodic(_tickInterval, (_) => _tick());
  }

  /// 有弹幕可见时只重绘，不动缓冲；一条都不剩时整体清空并停表。
  ///
  /// 清空发生在所有弹幕都已离屏之后，因此不会让任何可见弹幕重新排轨。
  void _tick() {
    if (!mounted) return;
    if (!_hasVisibleComment) {
      setState(_clearComments);
      _stopTicker();
      return;
    }
    setState(() {});
  }

  /// 清空缓冲并开启新的快照代数，增量时间线随之全量重置。
  void _clearComments() {
    _feed.clear();
    _snapshot = _feed.snapshot();
  }

  /// 20 Hz 重绘定时器是否在跑。
  @visibleForTesting
  bool get isTickerRunning => _ticker != null;

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  @override
  void didUpdateWidget(covariant LiveDanmakuOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.roomId == widget.roomId) return;
    // 换房间：旧订阅指向旧房间，必须断开；已到达的弹幕属于旧房间，
    // 不能混进新房间的浮层。build 紧跟 didUpdateWidget，直接赋值即可。
    _danmakuSubscription?.cancel();
    _danmakuSubscription = null;
    _stopTicker();
    _streamStart = clock.now();
    _clearComments();
    _subscribeDanmaku();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _danmakuSubscription?.cancel();
    _settingSubscriptions?.forEach((s) => s.cancel());
    _stopTicker();
    _renderCache.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_settings.enabled || !_hasVisibleComment) {
      return const SizedBox.shrink();
    }

    final position = _elapsed;
    final colors = (
      onScrim: $styles.colors.onScrim,
      outline: $styles.colors.outline,
    );
    final layer = IgnorePointer(
      // 画面按 contain 居中后可能带黑边；不裁剪时滚动到画面外的文字会
      // 画在黑边上。安全边距同时让首行不被画面顶边裁切。
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: $styles.insets.xs,
          vertical: $styles.insets.xxs,
        ),
        child: ClipRect(
          child: CustomPaint(
            painter: DanmakuPainter(
              comments: _snapshot,
              position: position,
              settings: _settings,
              colors: colors,
              cache: _renderCache,
            ),
          ),
        ),
      ),
    );
    final aspectRatio = widget.aspectRatio;
    return Positioned.fill(
      // 已知画面比例时把浮层收缩到 contain 后的画面矩形，与点播弹幕层
      // 一致；否则铺满播放器容器。
      child: aspectRatio == null
          ? layer
          : Center(
              child: AspectRatio(aspectRatio: aspectRatio, child: layer),
            ),
    );
  }
}
