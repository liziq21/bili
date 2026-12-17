import 'dart:async';

import 'package:model/model.dart';
//import 'package:logging/logging.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'preferences_key_set.dart';

class PreferencesDataSource({SharedPreferencesAsync? sharedPreferences}) {
  this : _pref = sharedPreferences ?? .new();

  final SharedPreferencesAsync _pref;
  //final _log = Logger('PreferencesDataSource');
  StreamController<UserData>? _controller;

  final Map<PreferencesKey, StreamController<Object?>> _keyControllers = {};

  final Map<PreferencesKeySet, StreamController<Object?>> _keySetControllers =
      {};

  Stream<UserData> get data {
    _controller ??= .broadcast(onListen: _readAndEmitData);
    return _controller!.stream;
  }

  void dispose() {
    for (final controller in _keyControllers.values) {
      controller.close();
    }
    _keyControllers.clear();
    _controller?.close();
    _controller = null;
  }

  Future<Result<T, Exception>> get<T>(PreferencesKey<T> key) async {
    try {
      return .success(await key._getData(_pref));
    } on Object catch (error, stackTrace) {
      return .error(_asException(error, stackTrace));
    }
  }

  Future<Result<void, Exception>> set<T>(
    PreferencesKey<T> prefKey,
    T? value,
  ) async {
    try {
      await prefKey._setData(_pref, value);
      await _readAndEmitData();
      if (_keyControllers.containsKey(prefKey)) {
        _keyControllers[prefKey]!.add(value ?? prefKey.defaultValue);
      }
      for (final MapEntry(:key, :value) in _keySetControllers.entries) {
        if (key.keys.contains(prefKey)) {
          final updatedSetData = await _getSetData(key);
          value.add(updatedSetData);
        }
      }
      return .success(null);
    } on Object catch (error, stackTrace) {
      return .error(_asException(error, stackTrace));
    }
  }

  Stream<R> _getOrCreateStream<K, R>({
    required Map<K, StreamController<Object?>> cacheMap,
    required K cacheKey,
    required Future<R> Function() fetchInitialData,
  }) {
    if (cacheMap.containsKey(cacheKey)) {
      return cacheMap[cacheKey]!.stream as Stream<R>;
    }

    late final StreamController<R> controller;
    // ignore: close_sinks
    controller = StreamController<R>.broadcast(
      onListen: () async {
        try {
          final initialData = await fetchInitialData();
          // The listener may have been cancelled and a new controller cached
          // under the same key while this read was in flight.
          if (identical(cacheMap[cacheKey], controller) &&
              !controller.isClosed) {
            controller.add(initialData);
          }
        } on Object catch (error, stackTrace) {
          // Surface the failure to subscribers instead of leaving it as an
          // unhandled async error from this callback.
          if (identical(cacheMap[cacheKey], controller) &&
              !controller.isClosed) {
            controller.addError(error, stackTrace);
          }
        }
      },
      onCancel: () {
        if (identical(cacheMap[cacheKey], controller)) {
          cacheMap.remove(cacheKey);
        }
      },
    );

    cacheMap[cacheKey] = controller;
    return controller.stream;
  }

  Stream<T> streamOf<T>(PreferencesKey<T> key) {
    return _getOrCreateStream<PreferencesKey, T>(
      cacheMap: _keyControllers,
      cacheKey: key,
      fetchInitialData: () => key._getData(_pref),
    );
  }

  Stream<T> streamOfSet<T>(PreferencesKeySet<T> keySet) {
    return _getOrCreateStream<PreferencesKeySet, T>(
      cacheMap: _keySetControllers,
      cacheKey: keySet,
      fetchInitialData: () => _getSetData(keySet),
    );
  }

  Future<T> _getSetData<T>(PreferencesKeySet<T> keySet) async {
    final keys = await _pref.getAll(
      allowList: keySet.keys.map((key) => key.name).toSet(),
    );
    return keySet.fromJson(keys);
  }

  Future<void> _readAndEmitData() async {
    UserData? data;
    Object? error;
    try {
      data = UserData.fromJson(await _pref.getAll());
    } on Object catch (e) {
      error = e;
    }
    if (error != null) {
      _controller?.addError(error);
      return;
    }
    _controller?.add(data!);
  }
}

Exception _asException(Object error, StackTrace stackTrace) =>
    error is Exception ? error : Exception('$error\n$stackTrace');

class const PreferencesKey<T>._(final String name, final T defaultValue) {
  /// 无默认服务名：未选择过时为 null，由 app 层按当前服务源清单解析。
  static const sourceId = PreferencesKey<String?>._('SOURCE_ID', null);
  static const themeConfig = PreferencesKey<String>._(
    'THEME_CONFIG',
    'FOLLOW_SYSTEM',
  );

  /// JSON-encoded home-feed configuration. An empty object is deliberately
  /// decoded by [HomeConfig] as the default configuration.
  static const homeConfig = PreferencesKey<String>._('HOME_CONFIG', '{}');

  /// JSON-encoded channel-page tab visibility. Missing ids stay visible so a
  /// newly added tab is not hidden by a setting written before it existed.
  static const channelTabVisibility = PreferencesKey<String>._(
    'CHANNEL_TAB_VISIBILITY',
    '{}',
  );

  static const useDynamicColor = PreferencesKey<bool>._(
    'USE_DYNAMIC_COLOR',
    true,
  );

  /// 字体缩放系数：叠加在平台字号之上，作用于全应用 Text
  /// （MediaQuery.textScaler）。
  ///
  /// 可选档位 0.85 / 1.0 / 1.15 / 1.3，1.0 表示沿用系统字号。
  static const fontScale = PreferencesKey<double>._('FONT_SCALE', 1.0);

  /// 播放器默认倍速：用户在倍速弹窗里选过就记住，下次进入播放器自动套用。
  static const playbackRate = PreferencesKey<double>._('PLAYBACK_RATE', 1.0);

  /// Whether new video views are added to the local watch history.
  static const watchHistoryEnabled = PreferencesKey<bool>._(
    'WATCH_HISTORY_ENABLED',
    true,
  );

  /// Whether saved video progress is restored when playback starts.
  static const resumePlaybackEnabled = PreferencesKey<bool>._(
    'RESUME_PLAYBACK_ENABLED',
    true,
  );

  /// 默认画质高度：用户在画质弹窗里选过就记住，下次进入播放器就近套用。
  ///
  /// null 表示未选过，由源取默认档。
  static const preferredQualityHeight = PreferencesKey<int?>._(
    'PREFERRED_QUALITY_HEIGHT',
    null,
  );

  static const danmakuEnabled = PreferencesKey<bool>._('DANMAKU_ENABLED', true);
  static const danmakuRegularDuration = PreferencesKey<double>._(
    'DANMAKU_REGULAR_DURATION',
    8,
  );
  static const danmakuOpacity = PreferencesKey<double>._('DANMAKU_OPACITY', .9);
  static const danmakuFontSize = PreferencesKey<double>._(
    'DANMAKU_FONT_SIZE',
    18,
  );
  static const danmakuOutlineRadius = PreferencesKey<double>._(
    'DANMAKU_OUTLINE_RADIUS',
    2,
  );

  /// 默认画质的源侧清晰度 id：精确记住「选的是哪一档」，不靠高度近似。
  ///
  /// 与 [preferredQualityHeight] 同时写入：id 用于精确匹配，高度是源不认得
  /// 该 id 时的回退。均为 null 表示未选过，由源取默认档。
  static const preferredQualityStreamId = PreferencesKey<int?>._(
    'PREFERRED_QUALITY_STREAM_ID',
    null,
  );

  /// 每房间上次直播清晰度（B 站 qn）。JSON 编码的 roomId→qn 映射；
  /// 键机制不支持 Map，故按 homeConfig 同款以字符串承载。
  static const liveQualityByRoom = PreferencesKey<String>._(
    'LIVE_QUALITY_BY_ROOM',
    '{}',
  );

  /// 睡眠定时器默认档位（分钟）。0 表示进入播放器不自动开始计时。
  static const sleepTimerDefaultMinutes = PreferencesKey<int>._(
    'SLEEP_TIMER_DEFAULT_MINUTES',
    0,
  );

  /// 自动开始的睡眠定时器到点行为，存 `SleepTimerAction` 的名字。
  ///
  /// 只影响自动计时；运行时弹窗里的单次选择不会改写这个默认值。
  /// 旧版本只存了下面的布尔键，读取时先看本键，缺失才回退。
  static const sleepTimerDefaultAction = PreferencesKey<String?>._(
    'SLEEP_TIMER_DEFAULT_ACTION',
    null,
  );

  /// 旧版到点行为键：false 立即暂停，true 播完当前条目再停。
  ///
  /// 只为迁移保留，不再写入。新代码写 [sleepTimerDefaultAction]。
  static const sleepTimerDefaultAfterCurrent = PreferencesKey<bool>._(
    'SLEEP_TIMER_DEFAULT_AFTER_CURRENT',
    false,
  );

  /// 播放器手势开关：水平滑动快进。默认开启，新增开关不改变既有操作习惯。
  static const gestureSeekEnabled = PreferencesKey<bool>._(
    'GESTURE_SEEK_ENABLED',
    true,
  );

  /// 播放器手势开关：右侧垂直滑动调音量。
  static const gestureVolumeEnabled = PreferencesKey<bool>._(
    'GESTURE_VOLUME_ENABLED',
    true,
  );

  /// 播放器手势开关：左侧垂直滑动调屏幕亮度。
  static const gestureBrightnessEnabled = PreferencesKey<bool>._(
    'GESTURE_BRIGHTNESS_ENABLED',
    true,
  );

  /// 播放器手势开关：长按临时加速。
  static const gestureBoostEnabled = PreferencesKey<bool>._(
    'GESTURE_BOOST_ENABLED',
    true,
  );

  /// 是否把播放进度写入本地观看历史。关掉只停止新增/更新，不删除已落库的行。
  static const historyRecordingEnabled = PreferencesKey<bool>._(
    'HISTORY_RECORDING_ENABLED',
    true,
  );

  /// 搜索历史保留天数：7 / 30 / 90 / -1（永久）。默认 30 天。
  ///
  /// 设置后通过定期任务清理过期查询记录。
  static const searchHistoryRetentionDays = PreferencesKey<int>._(
    'SEARCH_HISTORY_RETENTION_DAYS',
    30,
  );

  /// 进入搜索页时是否自动聚焦输入框并唤起键盘。
  ///
  /// 默认关闭：从其它目的地切到搜索页只展示页面，不弹键盘。底栏重复点按
  /// 搜索目的地不属于「进入」，仍会主动聚焦。只影响进入时的首次聚焦策略。
  static const autoExpandSearchKeyboard = PreferencesKey<bool>._(
    'AUTO_EXPAND_SEARCH_KEYBOARD',
    false,
  );

  /// 按服务源记忆的搜索结果筛选与排序（JSON）。
  ///
  /// 每个服务源独立保存，避免 B 站的中文筛选项套到 YouTube 的 InnerTube
  /// 参数上。
  static const searchFilters = PreferencesKey<String>._('SEARCH_FILTERS', '{}');

  /// Feed 更新通知阈值：当检测到的新条目数 ≥ 该值时触发通知。
  ///
  /// 设为 0 表示完全关闭该通知。默认 3。
  static const feedUpdateNotificationThreshold = PreferencesKey<int>._(
    'FEED_UPDATE_NOTIFICATION_THRESHOLD',
    3,
  );

  /// 上次成功推送通知时的 Feed 条目总数（用于去重抑制）。
  ///
  /// 内部计数器，不直接面向用户。
  static const feedUpdateNotificationLastCount = PreferencesKey<int>._(
    'FEED_UPDATE_NOTIFICATION_LAST_COUNT',
    0,
  );

  /// 上一次有来源成功刷新的时刻（epoch 毫秒），0 表示从未成功刷新。
  ///
  /// 只在来源真的发出过请求并成功时写入：没有订阅或来源不支持都不算一次
  /// 成功的更新，否则「上次更新」会停在用户其实没拉到任何东西的时刻。
  static const feedLastRefreshAt = PreferencesKey<int>._(
    'FEED_LAST_REFRESH_AT',
    0,
  );

  // Dart 3.13 type patterns (`switch (T)`) only match non-nullable types:
  // Dart 3.13 type patterns (`switch (T)`) only match non-nullable types:
  // `const (String?)` is a compile error, and `T.toString()` for nullable
  // types relies on `Type.toString()` being stable in release builds, which
  // the spec does not guarantee. `_typeOf<T>()` instead captures the actual
  // `Type` value for each supported argument once; the dispatch below compares
  // those values directly, so no printed type name is involved.
  static Type _typeOf<T>() => T;

  Future<void> _setData(SharedPreferencesAsync pref, Object? value) async {
    if (value == null) {
      await pref.remove(name);
      return;
    }

    final runtimeType = _typeOf<T>();
    if ((runtimeType == _typeOf<String>() ||
            runtimeType == _typeOf<String?>()) &&
        value is String) {
      await pref.setString(name, value);
      return;
    }
    if (runtimeType == _typeOf<bool>() && value is bool) {
      await pref.setBool(name, value);
      return;
    }
    if ((runtimeType == _typeOf<int>() || runtimeType == _typeOf<int?>()) &&
        value is int) {
      await pref.setInt(name, value);
      return;
    }
    if (runtimeType == _typeOf<double>() && value is double) {
      await pref.setDouble(name, value);
      return;
    }
    if (runtimeType == _typeOf<List<String>>() && value is List<String>) {
      await pref.setStringList(name, value);
      return;
    }

    throw UnsupportedError(
      'Value for $name must match PreferencesKey<$T>, '
      'got ${value.runtimeType}',
    );
  }

  Future<T> _getData(SharedPreferencesAsync pref) async {
    final runtimeType = _typeOf<T>();
    final Future<Object?> data = switch (runtimeType) {
      _ when runtimeType == _typeOf<String>() => pref.getString(name),
      _ when runtimeType == _typeOf<String?>() => pref.getString(name),
      _ when runtimeType == _typeOf<bool>() => pref.getBool(name),
      _ when runtimeType == _typeOf<int>() => pref.getInt(name),
      _ when runtimeType == _typeOf<int?>() => pref.getInt(name),
      _ when runtimeType == _typeOf<double>() => pref.getDouble(name),
      _ when runtimeType == _typeOf<List<String>>() => pref.getStringList(name),
      _ => throw UnsupportedError('Unsupported type: $T'),
    };

    return (await data as T?) ?? defaultValue;
  }
}
