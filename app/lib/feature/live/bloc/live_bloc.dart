import 'dart:async';
import 'dart:convert';

import 'package:data/data.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logging/logging.dart';
import 'package:model/model.dart';

import '../../../data/repository/app_live_room_repository.dart';
import '../../../datastore/preferences_data_source.dart';
import 'live_quality_writes.dart';

part 'live_event.dart';
part 'live_state.dart';

class LiveBloc({
  required final AppLiveRoomRepository _repository,
  final PreferencesDataSource? _preferences,

  /// 直播间详情（在线人数、标题）的后台刷新间隔。
  ///
  /// null 关闭刷新；测试可注入短间隔，默认 [defaultRoomDetailRefreshInterval]。
  final Duration? roomDetailRefreshInterval = defaultRoomDetailRefreshInterval,
}) extends Bloc<LiveEvent, LiveState> {
  this : super(const LiveState()) {
    on<LoadLiveRoomDetail>(_onLoadLiveRoomDetail);
    on<RefreshLiveRoomDetail>(_onRefreshLiveRoomDetail);
    on<LoadLiveStream>(_onLoadLiveStream);
    on<SwitchLiveQuality>(_onSwitchLiveQuality);
    on<SetLiveVisibility>(_onSetLiveVisibility);
  }

  /// 在线人数是分钟级的展示信息，30 秒足够跟上变化，又不会把
  /// roomInfo 端点刷成负担。
  static const defaultRoomDetailRefreshInterval = Duration(seconds: 30);

  final _log = Logger('LiveBloc');
  Timer? _roomDetailRefreshTimer;

  /// 页面当前是否可见。默认可见：首次加载通常发生在页面已推入之后。
  bool _visible = true;

  /// 最近一次成功加载的直播间；null 表示还没有可刷新的详情。
  int? _roomId;

  /// 详情请求世代：每次发起加载或刷新都自增，响应落地前比对。晚到的旧响应
  /// 因此无法覆盖更新的请求结果。
  int _detailGeneration = 0;

  /// 是否有一次详情请求尚未返回。后台刷新是幂等轮询，慢请求期间再发一次
  /// 只会堆积连接并让旧响应和新响应互相覆盖，所以在途时直接丢弃刷新事件。
  bool _detailRequestInFlight = false;

  /// 播放流请求世代，[LoadLiveStream] 与 [SwitchLiveQuality] 共享：两个事件
  /// 都换播放流，最后发起的那次决定最终状态，避免初始加载晚返回覆盖用户
  /// 刚选的清晰度。
  int _streamGeneration = 0;

  /// 首次加载之后启动定时刷新；关闭刷新、首次加载失败或页面不可见时不起
  /// 定时器（失败态由用户点重试，不自动重试；不可见时由 [SetLiveVisibility]
  /// 恢复）。
  void _startRoomDetailRefresh(int roomId) {
    _roomId = roomId;
    _roomDetailRefreshTimer?.cancel();
    _roomDetailRefreshTimer = null;
    if (!_visible) return;
    final interval = roomDetailRefreshInterval;
    if (interval == null) return;
    _roomDetailRefreshTimer = Timer.periodic(
      interval,
      (_) => add(RefreshLiveRoomDetail(roomId)),
    );
  }

  void _onSetLiveVisibility(SetLiveVisibility event, Emitter<LiveState> emit) {
    if (_visible == event.visible) return;
    _visible = event.visible;
    final roomId = _roomId;
    if (roomId == null) return;
    if (event.visible) {
      _startRoomDetailRefresh(roomId);
    } else {
      _roomDetailRefreshTimer?.cancel();
      _roomDetailRefreshTimer = null;
    }
  }

  Future<void> _onLoadLiveRoomDetail(
    LoadLiveRoomDetail event,
    Emitter<LiveState> emit,
  ) async {
    // 用户主动加载（首进、重试）优先于后台刷新：递增世代让在途刷新作废。
    final token = ++_detailGeneration;
    _detailRequestInFlight = true;
    emit(state.copyWith(isLoading: true, roomError: null));
    _log.info('Loading live room detail for room: ${event.roomId}');

    final result = await _repository.getLiveRoomDetail(event.roomId);
    if (token != _detailGeneration) {
      _log.info(
        'Dropping stale live room detail load for room: ${event.roomId}',
      );
      return;
    }
    _detailRequestInFlight = false;
    switch (result) {
      case Success(:final success):
        emit(state.copyWith(isLoading: false, roomDetail: success));
        _startRoomDetailRefresh(event.roomId);
      case Error(:final error):
        _log.warning('Failed to load live room detail', error);
        _roomId = null;
        _roomDetailRefreshTimer?.cancel();
        _roomDetailRefreshTimer = null;
        emit(state.copyWith(isLoading: false, roomError: error.toString()));
    }
  }

  /// 后台刷新：成功才替换详情；失败保留旧值，不进入错误态、不改加载态。
  ///
  /// 慢请求期间丢弃后续刷新事件，避免 Timer 每个间隔都叠一个连接；响应落地
  /// 前再比对世代，防止已被主动加载取代的旧响应回写。
  Future<void> _onRefreshLiveRoomDetail(
    RefreshLiveRoomDetail event,
    Emitter<LiveState> emit,
  ) async {
    if (_detailRequestInFlight) {
      _log.fine(
        'Skipping live room detail refresh for room: ${event.roomId}; '
        'a request is still in flight',
      );
      return;
    }
    final token = ++_detailGeneration;
    _detailRequestInFlight = true;
    final result = await _repository.getLiveRoomDetail(event.roomId);
    if (token != _detailGeneration) {
      _log.info(
        'Dropping stale live room detail refresh for room: ${event.roomId}',
      );
      return;
    }
    _detailRequestInFlight = false;
    switch (result) {
      case Success(:final success):
        emit(state.copyWith(roomDetail: success));
      case Error(:final error):
        _log.fine('Failed to refresh live room detail', error);
    }
  }

  @override
  Future<void> close() {
    _roomDetailRefreshTimer?.cancel();
    _roomDetailRefreshTimer = null;
    // 关闭后在途响应不再落地：emit 会抛错，且页面已不需要它们。
    _detailGeneration++;
    _streamGeneration++;
    return super.close();
  }

  Future<void> _onLoadLiveStream(
    LoadLiveStream event,
    Emitter<LiveState> emit,
  ) async {
    // 与切档共享世代：加载期间用户选了清晰度，这次加载就是过期请求。
    final token = ++_streamGeneration;
    // 整次重新加载会结束上一次切档的进行态，否则被它取代的切档不会再收尾。
    emit(state.copyWith(streamError: null, isSwitchingQuality: false));
    _log.info('Loading live stream for room: ${event.roomId}');

    // 记住的清晰度优先：重新进入房间直接请求上次那档，避免先开默认档
    // 再切一次的多余重开。
    final rememberedQn = await _readRememberedQn(event.roomId);
    if (token != _streamGeneration) {
      _log.info('Dropping stale live stream load for room: ${event.roomId}');
      return;
    }
    final result = await _repository.getLiveRoomStream(
      event.roomId,
      preferQn: rememberedQn,
    );
    if (token != _streamGeneration) {
      _log.info('Dropping stale live stream load for room: ${event.roomId}');
      return;
    }
    switch (result) {
      case Success(:final success):
        emit(state.copyWith(mediaStream: success));
      case Error(:final error):
        _log.warning('Failed to load live stream', error);
        emit(state.copyWith(streamError: error.toString()));
    }
  }

  Future<void> _onSwitchLiveQuality(
    SwitchLiveQuality event,
    Emitter<LiveState> emit,
  ) async {
    emit(state.copyWith(isSwitchingQuality: true));
    _log.info(
      'Switching live quality for room: ${event.roomId} to qn ${event.qn}',
    );

    // 每次切档带一个世代：旧请求的探测可能比新请求晚回来（候选要串行
    // 探测），晚到的结果不能再覆盖用户最后选的那一档。世代与
    // [LoadLiveStream] 共用，整次加载同样能取代在途切档。
    final token = ++_streamGeneration;
    final result = await _repository.getLiveRoomStream(
      event.roomId,
      preferQn: event.qn,
    );
    if (token != _streamGeneration) {
      _log.info('Dropping stale live quality switch for room: ${event.roomId}');
      return;
    }
    switch (result) {
      case Success(:final success):
        if (token != _streamGeneration) return;
        // 换流重开由渲染层监听 mediaStream 变化触发；失败不换错误态，
        // 旧流地址仍在播放，继续用它。
        emit(state.copyWith(mediaStream: success, isSwitchingQuality: false));
        // 记住的是实际拿到的档：源侧没有请求的那一档时会回退到别的档，
        // 记下请求值会让下次打开直播间又去要一个拿不到的档。
        // 写入排在状态之后：事件处理器并发执行，旧写入可能比新写入更晚
        // 完成，[_rememberQn] 按调用顺序串行写入，落库的才是最后播放的档。
        await _rememberQn(event.roomId, success.streamId ?? event.qn);
      case Error(:final error):
        _log.warning('Failed to switch live quality', error);
        emit(state.copyWith(isSwitchingQuality: false));
    }
  }

  /// 读每房间记住的直播清晰度。读失败或无记忆时返回 null（源取默认档）。
  Future<int?> _readRememberedQn(int roomId) async {
    final preferences = _preferences;
    if (preferences == null) return null;
    // 排队中的写入先落地，否则刚切完档就重新加载会读到旧档。
    await LiveQualityWrites.settled(preferences);
    try {
      final result = await preferences.get<String>(
        PreferencesKey.liveQualityByRoom,
      );
      switch (result) {
        case Success(:final success):
          final rooms = jsonDecode(success) as Map<String, dynamic>;
          final qn = rooms[roomId.toString()];
          return qn is int ? qn : null;
        case Error():
          return null;
      }
    } catch (_) {
      return null;
    }
  }

  /// 记忆清晰度；同一份偏好上的写入由 [LiveQualityWrites] 串行化，旧值不会
  /// 在新值之后落地。
  Future<void> _rememberQn(int roomId, int qn) {
    final preferences = _preferences;
    if (preferences == null) return Future<void>.value();
    return LiveQualityWrites.run(
      preferences,
      () => _persistRememberedQn(roomId, qn),
    );
  }

  /// 把选中的清晰度记为该房间的上次选择。
  Future<void> _persistRememberedQn(int roomId, int qn) async {
    if (_preferences == null) return;
    try {
      final current = await _preferences.get<String>(
        PreferencesKey.liveQualityByRoom,
      );
      final rooms = switch (current) {
        Success(:final success) => jsonDecode(success) as Map<String, dynamic>,
        Error() => <String, dynamic>{},
      };
      rooms[roomId.toString()] = qn;
      await _preferences.set(
        PreferencesKey.liveQualityByRoom,
        jsonEncode(rooms),
      );
    } catch (_) {}
  }
}
