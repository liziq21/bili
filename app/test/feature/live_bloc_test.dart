import 'dart:async';
import 'dart:convert';

import 'package:app/data/repository/app_live_room_repository.dart';

import 'package:app/datastore/preferences_data_source.dart';
import 'package:app/feature/live/bloc/live_bloc.dart';

import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fake_async/fake_async.dart';
import 'package:model/model.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/preferences_fakes.dart';

/// 直播房间数据源桩：记录调用、返回可配置结果。
class FakeLiveRoomDataSource()
    implements LiveRoomDetailRemoteDataSource, LiveRoomStreamRemoteDataSource {
  @override
  String get sourceId => 'fake';

  /// 最近一次 getLiveRoomStream 收到的 preferQn。
  int? lastPreferQn;

  /// 每次 getLiveRoomStream 收到的 preferQn，按调用顺序。
  final List<int?> requestedQns = [];

  /// getLiveRoomDetail 被调用的次数，用于验证后台刷新是否真的发生。
  int detailCalls = 0;

  /// getLiveRoomDetail 的返回值，测试可改（用于模拟刷新失败或慢请求）。
  Future<Result<LiveRoomDetail, Exception>> Function(int roomId)? detailHandler;

  /// getLiveRoomStream 的返回值，测试可改。
  Result<MediaStream, Exception> streamResult = Result.success(
    MediaStream(
      videoUrl: 'https://example.com/live_150.m3u8',
      streamId: 150,
      qualityLabel: 'HD',
    ),
  );

  @override
  Future<Result<LiveRoomDetail, Exception>> getLiveRoomDetail(
    int roomId,
  ) async {
    detailCalls++;
    final handler = detailHandler;
    if (handler != null) return handler(roomId);
    return Result.success(
      LiveRoomDetail(
        roomId: roomId,
        title: 'Title',
        anchorName: 'Anchor',
        online: 100,
        isLive: true,
      ),
    );
  }

  /// getLiveRoomStream 的可控返回：给了它就不用 [streamResult]，
  /// 用来让两次切档的返回顺序反过来。
  Future<Result<MediaStream, Exception>> Function(int roomId, int? preferQn)?
  streamHandler;

  @override
  Future<Result<MediaStream, Exception>> getLiveRoomStream(
    int roomId, {
    int? preferQn,
  }) async {
    lastPreferQn = preferQn;
    requestedQns.add(preferQn);
    final handler = streamHandler;
    if (handler != null) return handler(roomId, preferQn);
    return streamResult;
  }
}

/// 可逐次阻塞写入的偏好存储：用来让先发起的写入比后发起的更晚完成。
final class _GatedPreferencesDataSource() extends FakePreferencesDataSource {
  final gates = <Completer<void>>[];

  @override
  Future<Result<void, Exception>> set<T>(
    PreferencesKey<T> prefKey,
    T? value,
  ) async {
    final gate = gates.isEmpty ? null : gates.removeAt(0);
    if (gate != null) await gate.future;
    return super.set(prefKey, value);
  }
}

/// 在 testWidgets 的 fake-async zone 里显式推进事件队列，
/// 避免 `pumpEventQueue()` 在某些 Flutter 版本上挂死（见 flutter-bloc-widget-test-zones skill）。
Future<void> _pumpEventQueue(WidgetTester tester) async {
  await tester.pump();
  await tester.pumpAndSettle();
}

LiveRoomDetail _detail(int roomId, int online) => LiveRoomDetail(
  roomId: roomId,
  title: 'Title',
  anchorName: 'Anchor',
  online: online,
  isLive: true,
);

void main() {
  testWidgets('SwitchLiveQuality requests the target qn and swaps the stream', (
    tester,
  ) async {
    final dataSource = FakeLiveRoomDataSource();
    final newStream = MediaStream(
      videoUrl: 'https://example.com/live_250.m3u8',
      streamId: 250,
      qualityLabel: 'FHD',
    );
    dataSource.streamResult = Result.success(newStream);
    final bloc = LiveBloc(
      repository: AppLiveRoomRepository(dataSource, dataSource),
    );
    addTearDown(bloc.close);

    bloc.add(SwitchLiveQuality(21144080, 250));
    await _pumpEventQueue(tester);

    expect(dataSource.lastPreferQn, 250);
    expect(bloc.state.mediaStream, newStream);
    expect(bloc.state.isSwitchingQuality, isFalse);
  });

  testWidgets('Initial load requests the remembered quality for the room', (
    tester,
  ) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final pref = SharedPreferencesAsync();
    final preferences = PreferencesDataSource(sharedPreferences: pref);
    await preferences.set(
      PreferencesKey.liveQualityByRoom,
      jsonEncode({'21144080': 250}),
    );
    final dataSource = FakeLiveRoomDataSource();
    final bloc = LiveBloc(
      repository: AppLiveRoomRepository(dataSource, dataSource),
      preferences: preferences,
    );
    addTearDown(bloc.close);

    bloc.add(LoadLiveStream(21144080));
    await _pumpEventQueue(tester);

    expect(dataSource.lastPreferQn, 250);
  });

  testWidgets('A successful switch remembers the quality for the room', (
    tester,
  ) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final pref = SharedPreferencesAsync();
    final preferences = PreferencesDataSource(sharedPreferences: pref);
    final dataSource = FakeLiveRoomDataSource()
      ..streamResult = Result.success(
        MediaStream(
          videoUrl: 'https://example.com/live_400.m3u8',
          streamId: 400,
          qualityLabel: 'BD',
        ),
      );
    final bloc = LiveBloc(
      repository: AppLiveRoomRepository(dataSource, dataSource),
      preferences: preferences,
    );
    addTearDown(bloc.close);

    bloc.add(SwitchLiveQuality(21144080, 400));
    await _pumpEventQueue(tester);

    final result = await preferences.get<String>(
      PreferencesKey.liveQualityByRoom,
    );
    expect(result.isSuccess(), isTrue);
    final stored = switch (result) {
      Success(:final success) => success,
      _ => throw StateError('unreachable'),
    };
    expect(jsonDecode(stored), {'21144080': 400});
  });

  testWidgets('A switch that finishes late cannot override a newer one', (
    tester,
  ) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final preferences = PreferencesDataSource(
      sharedPreferences: SharedPreferencesAsync(),
    );
    final pending = <int, Completer<Result<MediaStream, Exception>>>{};
    final dataSource = FakeLiveRoomDataSource()
      ..streamHandler = (roomId, preferQn) =>
          (pending[preferQn!] = Completer()).future;
    final bloc = LiveBloc(
      repository: AppLiveRoomRepository(dataSource, dataSource),
      preferences: preferences,
    );
    addTearDown(bloc.close);

    final stream250 = MediaStream(
      videoUrl: 'https://example.com/live_250.m3u8',
      streamId: 250,
      qualityLabel: 'FHD',
    );
    final stream400 = MediaStream(
      videoUrl: 'https://example.com/live_400.m3u8',
      streamId: 400,
      qualityLabel: 'BD',
    );

    bloc.add(SwitchLiveQuality(21144080, 250));
    await _pumpEventQueue(tester);
    bloc.add(SwitchLiveQuality(21144080, 400));
    await _pumpEventQueue(tester);

    // 新请求先回来，旧请求随后才回来。
    pending[400]!.complete(Result.success(stream400));
    await _pumpEventQueue(tester);
    pending[250]!.complete(Result.success(stream250));
    await _pumpEventQueue(tester);

    expect(bloc.state.mediaStream, stream400);
    expect(bloc.state.isSwitchingQuality, isFalse);
    final stored = await preferences.get<String>(
      PreferencesKey.liveQualityByRoom,
    );
    expect(
      switch (stored) {
        Success(:final success) => jsonDecode(success),
        _ => null,
      },
      {'21144080': 400},
    );
  });

  testWidgets('The remembered quality is the one that actually plays', (
    tester,
  ) async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    final preferences = PreferencesDataSource(
      sharedPreferences: SharedPreferencesAsync(),
    );
    final dataSource = FakeLiveRoomDataSource()
      // 源侧没有请求的 400 档，回退到 150：记忆要跟着实际流走。
      ..streamResult = Result.success(
        MediaStream(
          videoUrl: 'https://example.com/live_150.m3u8',
          streamId: 150,
          qualityLabel: 'HD',
        ),
      );
    final bloc = LiveBloc(
      repository: AppLiveRoomRepository(dataSource, dataSource),
      preferences: preferences,
    );
    addTearDown(bloc.close);

    bloc.add(SwitchLiveQuality(21144080, 400));
    await _pumpEventQueue(tester);

    final stored = await preferences.get<String>(
      PreferencesKey.liveQualityByRoom,
    );
    expect(
      switch (stored) {
        Success(:final success) => jsonDecode(success),
        _ => null,
      },
      {'21144080': 150},
    );
  });

  testWidgets('A failed switch keeps the old stream without an error state', (
    tester,
  ) async {
    final oldStream = MediaStream(
      videoUrl: 'https://example.com/old.m3u8',
      streamId: 150,
      qualityLabel: 'HD',
    );
    final dataSource = FakeLiveRoomDataSource();
    dataSource.streamResult = Result.success(oldStream);
    final bloc = LiveBloc(
      repository: AppLiveRoomRepository(dataSource, dataSource),
    );
    addTearDown(bloc.close);

    bloc.add(LoadLiveStream(21144080));
    await _pumpEventQueue(tester);
    expect(bloc.state.mediaStream, oldStream);

    dataSource.streamResult = Result.error(Exception('boom'));
    bloc.add(SwitchLiveQuality(21144080, 250));
    await _pumpEventQueue(tester);

    expect(bloc.state.mediaStream, oldStream);
    expect(bloc.state.streamError, isNull);
    expect(bloc.state.isSwitchingQuality, isFalse);
  });

  group('detail and stream failures stay independent', () {
    LiveBloc createBloc(FakeLiveRoomDataSource dataSource) {
      final bloc = LiveBloc(
        repository: AppLiveRoomRepository(dataSource, dataSource),
        roomDetailRefreshInterval: null,
      );
      addTearDown(bloc.close);
      return bloc;
    }

    testWidgets('a stream failure keeps the loaded detail and room state', (
      tester,
    ) async {
      final dataSource = FakeLiveRoomDataSource();
      final bloc = createBloc(dataSource);

      bloc.add(LoadLiveRoomDetail(21144080));
      await _pumpEventQueue(tester);
      expect(bloc.state.roomDetail?.online, 100);

      dataSource.streamResult = Result.error(Exception('stream boom'));
      bloc.add(LoadLiveStream(21144080));
      await _pumpEventQueue(tester);

      expect(bloc.state.streamError, isNotNull);
      expect(bloc.state.mediaStream, isNull);
      expect(bloc.state.roomDetail?.online, 100);
      expect(bloc.state.roomError, isNull);
      expect(bloc.state.isLoading, isFalse);
    });

    testWidgets('a detail failure leaves a working stream untouched', (
      tester,
    ) async {
      final dataSource = FakeLiveRoomDataSource()
        ..detailHandler = (roomId) async =>
            Result.error(Exception('detail boom'));
      final bloc = createBloc(dataSource);

      bloc.add(LoadLiveRoomDetail(21144080));
      await _pumpEventQueue(tester);
      expect(bloc.state.roomError, isNotNull);

      bloc.add(LoadLiveStream(21144080));
      await _pumpEventQueue(tester);

      expect(bloc.state.mediaStream, isNotNull);
      expect(bloc.state.streamError, isNull);
      expect(bloc.state.roomError, isNotNull);
    });
  });

  testWidgets('A late initial stream load cannot override a quality switch', (
    tester,
  ) async {
    final pendingLoad = Completer<Result<MediaStream, Exception>>();
    final switched = MediaStream(
      videoUrl: 'https://example.com/live_400.m3u8',
      streamId: 400,
      qualityLabel: 'BD',
    );
    final stale = MediaStream(
      videoUrl: 'https://example.com/live_150.m3u8',
      streamId: 150,
      qualityLabel: 'HD',
    );
    final dataSource = FakeLiveRoomDataSource()
      ..streamHandler = (roomId, preferQn) => preferQn == null
          ? pendingLoad.future
          : Future.value(Result.success(switched));
    final bloc = LiveBloc(
      repository: AppLiveRoomRepository(dataSource, dataSource),
    );
    addTearDown(bloc.close);

    bloc.add(LoadLiveStream(21144080));
    await _pumpEventQueue(tester);
    expect(bloc.state.mediaStream, isNull);

    bloc.add(SwitchLiveQuality(21144080, 400));
    await _pumpEventQueue(tester);
    expect(bloc.state.mediaStream, switched);
    expect(bloc.state.isSwitchingQuality, isFalse);

    // 初始加载比用户切档晚返回，不能把画面换回默认档。
    pendingLoad.complete(Result.success(stale));
    await _pumpEventQueue(tester);

    expect(bloc.state.mediaStream, switched);
    expect(bloc.state.isSwitchingQuality, isFalse);
  });

  testWidgets('A load that supersedes a switch settles the switching flag', (
    tester,
  ) async {
    final pendingSwitch = Completer<Result<MediaStream, Exception>>();
    final loaded = MediaStream(
      videoUrl: 'https://example.com/live_150.m3u8',
      streamId: 150,
      qualityLabel: 'HD',
    );
    final stale = MediaStream(
      videoUrl: 'https://example.com/live_400.m3u8',
      streamId: 400,
      qualityLabel: 'BD',
    );
    final dataSource = FakeLiveRoomDataSource()
      ..streamHandler = (roomId, preferQn) => preferQn == null
          ? Future.value(Result.success(loaded))
          : pendingSwitch.future;
    final bloc = LiveBloc(
      repository: AppLiveRoomRepository(dataSource, dataSource),
    );
    addTearDown(bloc.close);

    bloc.add(SwitchLiveQuality(21144080, 400));
    await _pumpEventQueue(tester);
    expect(bloc.state.isSwitchingQuality, isTrue);

    bloc.add(LoadLiveStream(21144080));
    await _pumpEventQueue(tester);
    expect(bloc.state.mediaStream, loaded);
    expect(
      bloc.state.isSwitchingQuality,
      isFalse,
      reason: 'a full reload ends the switch progress state',
    );

    // 被取代的切档晚返回，既不能换流也不能把进行态重新打开。
    pendingSwitch.complete(Result.success(stale));
    await _pumpEventQueue(tester);

    expect(bloc.state.mediaStream, loaded);
    expect(bloc.state.isSwitchingQuality, isFalse);
  });

  group('LiveBloc room detail refresh', () {
    // 刷新用 Timer 驱动，而 testWidgets 的 fake-async zone 在测试结束时
    // 会校验「没有待处理的 Timer」——周期 Timer 只要没被 close 取消就无法
    // 通过。这里用纯 fake_async zone，可以随意推进时钟，且不要求取消。
    LiveBloc createBloc(
      FakeLiveRoomDataSource dataSource, {
      Duration? interval = const Duration(seconds: 5),
    }) {
      final bloc = LiveBloc(
        repository: AppLiveRoomRepository(dataSource, dataSource),
        roomDetailRefreshInterval: interval,
      );
      addTearDown(bloc.close);
      return bloc;
    }

    void addAndFlush(FakeAsync async, LiveBloc bloc, LiveEvent event) {
      bloc.add(event);
      async.flushMicrotasks();
    }

    test('refreshes the room detail periodically after the first load', () {
      fakeAsync((async) {
        final dataSource = FakeLiveRoomDataSource();
        dataSource.detailHandler = (roomId) async => Result.success(
          LiveRoomDetail(
            roomId: roomId,
            title: 'Title',
            anchorName: 'Anchor',
            online: dataSource.detailCalls * 100,
            isLive: true,
          ),
        );
        final bloc = createBloc(dataSource);

        addAndFlush(async, bloc, const LoadLiveRoomDetail(21144080));
        expect(bloc.state.roomDetail?.online, 100);

        async.elapse(const Duration(seconds: 5));

        expect(dataSource.detailCalls, 2);
        expect(bloc.state.roomDetail?.online, 200);
        expect(bloc.state.roomError, isNull);

        async.elapse(const Duration(seconds: 5));
        expect(dataSource.detailCalls, 3);
        expect(bloc.state.roomDetail?.online, 300);
      });
    });

    test(
      'a slow refresh is not stacked and polling resumes after it lands',
      () {
        fakeAsync((async) {
          final dataSource = FakeLiveRoomDataSource();
          final pending = <Completer<Result<LiveRoomDetail, Exception>>>[];
          dataSource.detailHandler = (roomId) {
            if (dataSource.detailCalls == 1) {
              return Future.value(Result.success(_detail(roomId, 100)));
            }
            final completer = Completer<Result<LiveRoomDetail, Exception>>();
            pending.add(completer);
            return completer.future;
          };
          final bloc = createBloc(dataSource);

          addAndFlush(async, bloc, const LoadLiveRoomDetail(21144080));
          expect(bloc.state.roomDetail?.online, 100);

          async.elapse(const Duration(seconds: 5));
          expect(dataSource.detailCalls, 2, reason: 'the first refresh starts');

          // 慢请求还没回来，后续每个间隔都不能再叠一次请求。
          async.elapse(const Duration(seconds: 30));
          expect(dataSource.detailCalls, 2);
          expect(pending, hasLength(1));

          pending.single.complete(Result.success(_detail(21144080, 200)));
          async.flushMicrotasks();
          expect(bloc.state.roomDetail?.online, 200);

          async.elapse(const Duration(seconds: 5));
          expect(
            dataSource.detailCalls,
            3,
            reason: 'polling resumes once the slow refresh lands',
          );
          // 收尾在途请求，否则 close() 会等待未完成的事件处理器。
          pending.last.complete(Result.success(_detail(21144080, 300)));
          async.flushMicrotasks();
        });
      },
    );

    test('a late refresh cannot overwrite a newer load', () {
      fakeAsync((async) {
        final dataSource = FakeLiveRoomDataSource();
        final pending = <Completer<Result<LiveRoomDetail, Exception>>>[];
        dataSource.detailHandler = (roomId) {
          switch (dataSource.detailCalls) {
            case 1:
              return Future.value(Result.success(_detail(roomId, 100)));
            case 2:
              final completer = Completer<Result<LiveRoomDetail, Exception>>();
              pending.add(completer);
              return completer.future;
            default:
              return Future.value(Result.success(_detail(roomId, 300)));
          }
        };
        final bloc = createBloc(dataSource);

        addAndFlush(async, bloc, const LoadLiveRoomDetail(21144080));
        async.elapse(const Duration(seconds: 5));
        expect(dataSource.detailCalls, 2, reason: 'a refresh is in flight');

        // 用户在刷新未返回时重新加载：这是更新的意图。
        addAndFlush(async, bloc, const LoadLiveRoomDetail(21144080));
        expect(dataSource.detailCalls, 3);
        expect(bloc.state.roomDetail?.online, 300);
        expect(bloc.state.isLoading, isFalse);

        pending.single.complete(Result.success(_detail(21144080, 200)));
        async.flushMicrotasks();

        expect(
          bloc.state.roomDetail?.online,
          300,
          reason: 'the stale refresh must not overwrite the newer load',
        );
        expect(bloc.state.isLoading, isFalse);
      });
    });

    test(
      'hiding and showing while a refresh is in flight does not stack one',
      () {
        fakeAsync((async) {
          final dataSource = FakeLiveRoomDataSource();
          final pending = <Completer<Result<LiveRoomDetail, Exception>>>[];
          dataSource.detailHandler = (roomId) {
            if (dataSource.detailCalls == 1) {
              return Future.value(Result.success(_detail(roomId, 100)));
            }
            final completer = Completer<Result<LiveRoomDetail, Exception>>();
            pending.add(completer);
            return completer.future;
          };
          final bloc = createBloc(dataSource);

          addAndFlush(async, bloc, const LoadLiveRoomDetail(21144080));
          async.elapse(const Duration(seconds: 5));
          expect(dataSource.detailCalls, 2);

          // 刷新在途时隐藏再显示：定时器恢复，但旧请求未落地前不能再发。
          addAndFlush(async, bloc, const SetLiveVisibility(false));
          addAndFlush(async, bloc, const SetLiveVisibility(true));
          async.elapse(const Duration(seconds: 10));
          expect(dataSource.detailCalls, 2);
          expect(pending, hasLength(1));

          pending.single.complete(Result.success(_detail(21144080, 200)));
          async.flushMicrotasks();
          expect(bloc.state.roomDetail?.online, 200);

          async.elapse(const Duration(seconds: 5));
          expect(
            dataSource.detailCalls,
            3,
            reason: 'a visible page resumes polling after the request lands',
          );
          // 收尾在途请求，否则 close() 会等待未完成的事件处理器。
          pending.last.complete(Result.success(_detail(21144080, 300)));
          async.flushMicrotasks();
        });
      },
    );

    test('a failed refresh keeps the last detail and no error state', () {
      fakeAsync((async) {
        final dataSource = FakeLiveRoomDataSource();
        final bloc = createBloc(dataSource);

        addAndFlush(async, bloc, const LoadLiveRoomDetail(21144080));
        final loaded = bloc.state.roomDetail;
        expect(loaded?.online, 100);

        dataSource.detailHandler = (_) async =>
            Result.error(Exception('rate limited'));
        async.elapse(const Duration(seconds: 5));

        expect(dataSource.detailCalls, 2, reason: 'the refresh must have run');
        expect(bloc.state.roomDetail, same(loaded));
        expect(bloc.state.roomError, isNull);
        expect(bloc.state.isLoading, isFalse);
      });
    });

    test('a failed first load does not start the refresh timer', () {
      fakeAsync((async) {
        final dataSource = FakeLiveRoomDataSource();
        dataSource.detailHandler = (_) async =>
            Result.error(Exception('offline'));
        final bloc = createBloc(dataSource);

        addAndFlush(async, bloc, const LoadLiveRoomDetail(21144080));
        expect(bloc.state.roomError, isNotNull);

        async.elapse(const Duration(minutes: 5));

        expect(dataSource.detailCalls, 1);
      });
    });

    test('interval null disables the refresh', () {
      fakeAsync((async) {
        final dataSource = FakeLiveRoomDataSource();
        final bloc = createBloc(dataSource, interval: null);

        addAndFlush(async, bloc, const LoadLiveRoomDetail(21144080));
        async.elapse(const Duration(minutes: 5));

        expect(dataSource.detailCalls, 1);
      });
    });

    test('hiding the page stops the refresh and showing it resumes', () {
      fakeAsync((async) {
        final dataSource = FakeLiveRoomDataSource();
        final bloc = createBloc(dataSource);

        addAndFlush(async, bloc, const LoadLiveRoomDetail(21144080));
        async.elapse(const Duration(seconds: 5));
        expect(dataSource.detailCalls, 2);

        addAndFlush(async, bloc, const SetLiveVisibility(false));
        async.elapse(const Duration(minutes: 2));
        expect(
          dataSource.detailCalls,
          2,
          reason: 'a hidden page must not poll the room detail',
        );

        addAndFlush(async, bloc, const SetLiveVisibility(true));
        async.elapse(const Duration(seconds: 5));
        expect(
          dataSource.detailCalls,
          3,
          reason: 'a visible page must resume polling',
        );
      });
    });

    test('a load that finishes while hidden does not start the refresh', () {
      fakeAsync((async) {
        final dataSource = FakeLiveRoomDataSource();
        final bloc = createBloc(dataSource);

        addAndFlush(async, bloc, const SetLiveVisibility(false));
        addAndFlush(async, bloc, const LoadLiveRoomDetail(21144080));
        async.elapse(const Duration(minutes: 2));
        expect(dataSource.detailCalls, 1);

        addAndFlush(async, bloc, const SetLiveVisibility(true));
        async.elapse(const Duration(seconds: 5));
        expect(dataSource.detailCalls, 2);
      });
    });

    test('visibility changes before a detail load do not start a timer', () {
      fakeAsync((async) {
        final dataSource = FakeLiveRoomDataSource();
        final bloc = createBloc(dataSource);

        addAndFlush(async, bloc, const SetLiveVisibility(false));
        addAndFlush(async, bloc, const SetLiveVisibility(true));
        async.elapse(const Duration(minutes: 2));

        expect(dataSource.detailCalls, 0);
      });
    });
  });

  testWidgets('A slow write cannot land after a newer switch', (tester) async {
    final dataSource = FakeLiveRoomDataSource();
    dataSource.streamHandler = (roomId, preferQn) async => Result.success(
      MediaStream(
        videoUrl: 'https://example.com/live_$preferQn.m3u8',
        streamId: preferQn,
        qualityLabel: 'q$preferQn',
      ),
    );
    final preferences = _GatedPreferencesDataSource();
    final slowWrite = Completer<void>();
    preferences.gates.add(slowWrite);
    final bloc = LiveBloc(
      repository: AppLiveRoomRepository(dataSource, dataSource),
      preferences: preferences,
    );
    addTearDown(bloc.close);

    // 第一次切档的写入卡住，第二次切档在它完成前就落地。
    bloc.add(SwitchLiveQuality(21144080, 250));
    await _pumpEventQueue(tester);
    bloc.add(SwitchLiveQuality(21144080, 400));
    await _pumpEventQueue(tester);

    slowWrite.complete();
    await _pumpEventQueue(tester);

    // 记忆的档必须与正在播放的档一致，而不是先发起的旧值。
    expect(bloc.state.mediaStream?.streamId, 400);
    expect(
      preferences.storedValue('LIVE_QUALITY_BY_ROOM'),
      jsonEncode({'21144080': 400}),
    );
  });

  testWidgets('A superseded switch does not remember its quality', (
    tester,
  ) async {
    final dataSource = FakeLiveRoomDataSource();
    final slowResult = Completer<Result<MediaStream, Exception>>();
    dataSource.streamHandler = (roomId, preferQn) => preferQn == 250
        ? slowResult.future
        : Future.value(
            Result.success(
              MediaStream(
                videoUrl: 'https://example.com/live_$preferQn.m3u8',
                streamId: preferQn,
                qualityLabel: 'q$preferQn',
              ),
            ),
          );
    final preferences = _GatedPreferencesDataSource();
    final bloc = LiveBloc(
      repository: AppLiveRoomRepository(dataSource, dataSource),
      preferences: preferences,
    );
    addTearDown(bloc.close);

    bloc.add(SwitchLiveQuality(21144080, 250));
    await _pumpEventQueue(tester);
    bloc.add(SwitchLiveQuality(21144080, 400));
    await _pumpEventQueue(tester);

    // 被取代的切档晚返回：不换流，也不把旧档写进偏好（fetch 后、写入前
    // 已经比对过世代）。
    slowResult.complete(
      Result.success(
        MediaStream(
          videoUrl: 'https://example.com/live_250.m3u8',
          streamId: 250,
          qualityLabel: 'q250',
        ),
      ),
    );
    await _pumpEventQueue(tester);

    expect(bloc.state.mediaStream?.streamId, 400);
    expect(preferences.writes.map((write) => write.$2), [
      jsonEncode({'21144080': 400}),
    ]);
  });

  testWidgets('A reload waits for the pending quality write', (tester) async {
    final dataSource = FakeLiveRoomDataSource();
    dataSource.streamHandler = (roomId, preferQn) async => Result.success(
      MediaStream(
        videoUrl: 'https://example.com/live_${preferQn ?? 150}.m3u8',
        streamId: preferQn ?? 150,
        qualityLabel: 'q${preferQn ?? 150}',
      ),
    );
    final preferences = _GatedPreferencesDataSource();
    final slowWrite = Completer<void>();
    preferences.gates.add(slowWrite);
    final bloc = LiveBloc(
      repository: AppLiveRoomRepository(dataSource, dataSource),
      preferences: preferences,
    );
    addTearDown(bloc.close);

    bloc.add(SwitchLiveQuality(21144080, 250));
    await _pumpEventQueue(tester);

    // 切档的写入还没落地就重新加载：加载要等写入落地后再读记忆的档。
    bloc.add(LoadLiveStream(21144080));
    await _pumpEventQueue(tester);
    final requestsWhileWritePending = dataSource.requestedQns.length;

    slowWrite.complete();
    await _pumpEventQueue(tester);

    expect(
      requestsWhileWritePending,
      1,
      reason: 'the reload must not issue a request before the write lands',
    );
    // 切档与重新加载各请求一次，两次都必须带上记忆的档。
    expect(dataSource.requestedQns, [250, 250]);
  });

  testWidgets('Two blocs keep both remembered qualities', (tester) async {
    final dataSource = FakeLiveRoomDataSource();
    dataSource.streamHandler = (roomId, preferQn) async => Result.success(
      MediaStream(
        videoUrl: 'https://example.com/live_$preferQn.m3u8',
        streamId: preferQn,
        qualityLabel: 'q$preferQn',
      ),
    );
    final preferences = _GatedPreferencesDataSource();
    final slowWrite = Completer<void>();
    preferences.gates.add(slowWrite);
    final repository = AppLiveRoomRepository(dataSource, dataSource);
    final first = LiveBloc(repository: repository, preferences: preferences);
    final second = LiveBloc(repository: repository, preferences: preferences);
    addTearDown(first.close);
    addTearDown(second.close);

    // 两个直播间页面同时在栈里：各自的读改写不能覆盖对方写入的房间。
    first.add(SwitchLiveQuality(1, 250));
    await _pumpEventQueue(tester);
    second.add(SwitchLiveQuality(2, 400));
    await _pumpEventQueue(tester);

    slowWrite.complete();
    await _pumpEventQueue(tester);

    expect(
      preferences.storedValue('LIVE_QUALITY_BY_ROOM'),
      jsonEncode({'1': 250, '2': 400}),
    );
  });
}
