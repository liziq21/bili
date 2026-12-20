import 'dart:async';

import 'package:bilibili/bilibili.dart';
import 'package:bpi/bpi.dart';
import 'package:data/data.dart';
import 'package:test/test.dart';

// ignore_for_file: use_primary_constructors

final class _TrackingLiveDataSource implements NetworkLiveDataSource {
  @override
  Future<NetworkLiveRoomBaseInfo> getLiveRoomBaseInfo({
    required List<int> roomIds,
  }) => throw UnimplementedError();

  @override
  Future<NetworkLiveStatusByUids> getLiveStatusByUids({
    required List<int> uids,
  }) => throw UnimplementedError();

  @override
  Future<NetworkLiveRecommendedRooms> getRecommendedLiveRooms({
    int pageSize = 30,
  }) => throw UnimplementedError();

  int getDanmuInfoCallCount = 0;

  @override
  Future<NetworkLiveRoomDetail> getLiveRoomDetail({required int roomId}) async {
    throw UnimplementedError();
  }

  @override
  Future<NetworkLiveRoomPlayInfo> getLiveRoomPlayInfo({
    required int roomId,
    int qn = 10000,
    String protocol = '0,1',
    String format = '0,1,2',
    String codec = '0,1',
    String platform = 'web',
    int ptype = 8,
  }) async {
    throw UnimplementedError();
  }

  @override
  Future<NetworkLiveDanmakuInfo> getDanmuInfo({required int roomId}) async {
    getDanmuInfoCallCount++;
    throw UnimplementedError();
  }
}

final class _FakeDanmakuInfoDataSource implements NetworkLiveDataSource {
  @override
  Future<NetworkLiveDanmakuInfo> getDanmuInfo({required int roomId}) async =>
      const NetworkLiveDanmakuInfo(
        token: 'token',
        host: 'broadcastlv.chat.bilibili.com',
        wssPort: 443,
      );

  @override
  Future<NetworkLiveRoomBaseInfo> getLiveRoomBaseInfo({
    required List<int> roomIds,
  }) => throw UnimplementedError();

  @override
  Future<NetworkLiveStatusByUids> getLiveStatusByUids({
    required List<int> uids,
  }) => throw UnimplementedError();

  @override
  Future<NetworkLiveRecommendedRooms> getRecommendedLiveRooms({
    int pageSize = 30,
  }) => throw UnimplementedError();

  @override
  Future<NetworkLiveRoomDetail> getLiveRoomDetail({required int roomId}) =>
      throw UnimplementedError();

  @override
  Future<NetworkLiveRoomPlayInfo> getLiveRoomPlayInfo({
    required int roomId,
    int qn = 10000,
    String protocol = '0,1',
    String format = '0,1,2',
    String codec = '0,1',
    String platform = 'web',
    int ptype = 8,
  }) => throw UnimplementedError();
}

final class _FakeWsClient extends LiveDanmakuWsClient {
  new()
    : super(
        host: 'broadcastlv.chat.bilibili.com',
        wssPort: 443,
        roomId: 1,
        token: 'token',
        buvid: 'buvid',
      );

  final controller = StreamController<DanmakuMessage>.broadcast();
  bool disposed = false;

  @override
  Stream<DanmakuMessage> get messages => controller.stream;

  @override
  Future<void> dispose() async {
    disposed = true;
    await controller.close();
  }
}

void main() {
  group('BiliLiveDanmakuRemoteDataSource security validation', () {
    test(
      'terminates stream without network calls when roomId is non-positive',
      () async {
        final fakeNetwork = _TrackingLiveDataSource();
        final dataSource = BiliLiveDanmakuRemoteDataSource(
          network: fakeNetwork,
        );

        final zeroComments = await dataSource.liveDanmaku(0).toList();
        expect(zeroComments, isEmpty);
        expect(fakeNetwork.getDanmuInfoCallCount, equals(0));

        final negativeComments = await dataSource.liveDanmaku(-100).toList();
        expect(negativeComments, isEmpty);
        expect(fakeNetwork.getDanmuInfoCallCount, equals(0));
      },
    );
  });

  group('BiliLiveDanmakuRemoteDataSource stream lifecycle', () {
    test('maps live messages and sanitizes control characters', () async {
      final client = _FakeWsClient();
      final dataSource = BiliLiveDanmakuRemoteDataSource(
        network: _FakeDanmakuInfoDataSource(),
        wsClientFactory: (roomId, info) => client,
      );

      final received = <DanmakuComment>[];
      final subscription = dataSource.liveDanmaku(1).listen(received.add);
      await Future<void>.delayed(Duration.zero);

      client.controller
        ..add(
          const DanmakuMessage(
            mode: 5,
            fontSize: 25,
            colorArgb: 0x00FF00,
            content: '  he\u0007llo  ',
            rowId: 7,
          ),
        )
        ..add(
          const DanmakuMessage(
            mode: 1,
            fontSize: 25,
            colorArgb: 0xFFFFFF,
            content: '   ',
            rowId: 8,
          ),
        );
      await Future<void>.delayed(Duration.zero);

      expect(received, hasLength(1), reason: 'blank messages are dropped');
      expect(received.single.content, 'hello');
      expect(received.single.mode, DanmakuMode.top);
      expect(received.single.colorArgb, 0xFF00FF00);

      await subscription.cancel();
    });

    test('disposes the client when the consumer cancels', () async {
      // 生成器若用 `await for` 转发，取消时 finally 不会执行，socket 会一直活着。
      final client = _FakeWsClient();
      final dataSource = BiliLiveDanmakuRemoteDataSource(
        network: _FakeDanmakuInfoDataSource(),
        wsClientFactory: (roomId, info) => client,
      );

      final subscription = dataSource.liveDanmaku(1).listen((_) {});
      await Future<void>.delayed(Duration.zero);
      expect(client.disposed, isFalse);

      await subscription.cancel();

      expect(client.disposed, isTrue);
    });
  });

  group('BiliLiveDanmakuRemoteDataSource.modeOf', () {
    test('mode 1 maps to scrolling', () {
      expect(BiliLiveDanmakuRemoteDataSource.modeOf(1), DanmakuMode.scrolling);
    });

    test('mode 0 maps to scrolling', () {
      expect(BiliLiveDanmakuRemoteDataSource.modeOf(0), DanmakuMode.scrolling);
    });

    test('mode 99 maps to scrolling (default)', () {
      expect(BiliLiveDanmakuRemoteDataSource.modeOf(99), DanmakuMode.scrolling);
    });

    test('mode 4 maps to bottom', () {
      expect(BiliLiveDanmakuRemoteDataSource.modeOf(4), DanmakuMode.bottom);
    });

    test('mode 5 maps to top', () {
      expect(BiliLiveDanmakuRemoteDataSource.modeOf(5), DanmakuMode.top);
    });

    test('mode 6 maps to reverse', () {
      expect(BiliLiveDanmakuRemoteDataSource.modeOf(6), DanmakuMode.reverse);
    });

    test('mode 7 maps to special', () {
      expect(BiliLiveDanmakuRemoteDataSource.modeOf(7), DanmakuMode.special);
    });

    test('mode 8 maps to special', () {
      expect(BiliLiveDanmakuRemoteDataSource.modeOf(8), DanmakuMode.special);
    });
  });
}
