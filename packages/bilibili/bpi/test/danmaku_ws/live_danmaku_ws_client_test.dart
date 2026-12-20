import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:bpi/src/danmaku_ws/danmaku_message.dart';
import 'package:bpi/src/danmaku_ws/live_danmaku_ws_client.dart';
import 'package:bpi/src/danmaku_ws/packet.dart';
import 'package:fake_async/fake_async.dart';
import 'package:test/test.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

/// 手写 fake：记录建连、发送与关闭，并允许测试从服务端侧推数据或断线。
final class _FakeChannel implements WebSocketChannel {
  _FakeChannel(this.uri, {this.readyError, this.sinkClosed = false});

  final Uri uri;
  final Object? readyError;
  final incoming = StreamController<Object?>();
  final sent = <List<int>>[];
  bool sinkClosed;

  @override
  Stream<Object?> get stream => incoming.stream;

  @override
  WebSocketSink get sink => _FakeSink(this);

  @override
  Future<void> get ready => readyError == null
      ? Future<void>.value()
      : Future<void>.error(readyError!);

  @override
  String? get protocol => null;

  @override
  int? get closeCode => null;

  @override
  String? get closeReason => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _FakeSink implements WebSocketSink {
  _FakeSink(this._channel);

  final _FakeChannel _channel;
  final _done = Completer<void>();

  @override
  void add(Object? data) {
    if (_channel.sinkClosed) throw StateError('StreamSink is closed');
    _channel.sent.add(data! as List<int>);
  }

  @override
  void addError(Object error, [StackTrace? stackTrace]) {}

  @override
  Future<void> addStream(Stream<Object?> stream) async {}

  @override
  Future<void> close([int? closeCode, String? closeReason]) async {
    _channel.sinkClosed = true;
    if (!_done.isCompleted) _done.complete();
  }

  @override
  Future<void> get done => _done.future;
}

Uint8List _notifyFrame(String content) {
  final body = utf8.encode(
    jsonEncode({
      'cmd': 'DANMU_MSG',
      'info': [
        [1, 25, 16777215, 0, 0, 0, 0, 42],
        content,
      ],
    }),
  );
  return Uint8List.fromList(
    WsPacket(
      packetLen: 16 + body.length,
      headerLen: 16,
      protocolVersion: 0,
      operation: WsOperation.message.code,
      sequence: 1,
      body: body,
    ).encode(),
  );
}

void main() {
  late List<_FakeChannel> channels;

  setUp(() => channels = []);

  LiveDanmakuWsClient createClient() => LiveDanmakuWsClient(
    host: 'broadcastlv.chat.bilibili.com',
    wssPort: 443,
    roomId: 1234,
    token: 'token',
    buvid: 'buvid',
    channelFactory: (uri) {
      final channel = _FakeChannel(uri);
      channels.add(channel);
      return channel;
    },
  );

  test('forwards decoded danmaku from the active connection', () {
    fakeAsync((async) {
      final client = createClient();
      final received = <DanmakuMessage>[];
      client.messages.listen(received.add);
      async.flushMicrotasks();

      expect(channels, hasLength(1));
      expect(channels.single.sent, hasLength(1), reason: 'auth packet');

      channels.single.incoming.add(_notifyFrame('hello'));
      async.flushMicrotasks();

      expect(received.map((message) => message.content), ['hello']);
      client.dispose();
      async.flushMicrotasks();
    });
  });

  test('schedules one reconnect when a socket reports an error then done', () {
    fakeAsync((async) {
      final client = createClient();
      client.messages.listen((_) {});
      async.flushMicrotasks();
      expect(channels, hasLength(1));

      channels.single.incoming.addError(StateError('boom'));
      channels.single.incoming.close();
      async.flushMicrotasks();
      async.elapse(const Duration(seconds: 10));

      expect(channels, hasLength(2), reason: 'exactly one reconnect attempt');
      client.dispose();
      async.flushMicrotasks();
    });
  });

  test('keeps the longest backoff instead of wrapping around', () {
    fakeAsync((async) {
      // 只有建连持续失败时退避才会递增（连上就会归零），所以这里让握手一直失败。
      final attempts = <Duration>[];
      final client = LiveDanmakuWsClient(
        host: 'broadcastlv.chat.bilibili.com',
        wssPort: 443,
        roomId: 1234,
        token: 'token',
        buvid: 'buvid',
        channelFactory: (uri) {
          attempts.add(async.elapsed);
          final channel = _FakeChannel(uri, readyError: StateError('down'));
          channels.add(channel);
          return channel;
        },
      );
      client.messages.listen((_) {});
      async.flushMicrotasks();
      async.elapse(const Duration(minutes: 5));

      final delays = [
        for (var index = 1; index < attempts.length; index++)
          attempts[index] - attempts[index - 1],
      ];
      expect(delays.take(5), const [
        Duration(seconds: 3),
        Duration(seconds: 6),
        Duration(seconds: 12),
        Duration(seconds: 30),
        Duration(seconds: 30),
      ]);
      client.dispose();
      async.flushMicrotasks();
    });
  });

  test('cancelling the last subscription drops the pending reconnect', () {
    fakeAsync((async) {
      final client = createClient();
      final subscription = client.messages.listen((_) {});
      async.flushMicrotasks();

      channels.single.incoming.addError(StateError('boom'));
      async.flushMicrotasks();
      expect(async.pendingTimers, hasLength(1), reason: 'reconnect timer');

      subscription.cancel();
      async.flushMicrotasks();

      expect(async.pendingTimers, isEmpty);
      async.elapse(const Duration(minutes: 1));
      expect(channels, hasLength(1));
    });
  });

  test('reconnects when the stream is subscribed again after cancelling', () {
    fakeAsync((async) {
      final client = createClient();
      final first = client.messages.listen((_) {});
      async.flushMicrotasks();
      expect(channels, hasLength(1));

      first.cancel();
      async.flushMicrotasks();
      expect(channels.single.sinkClosed, isTrue);

      client.messages.listen((_) {});
      async.flushMicrotasks();

      expect(channels, hasLength(2), reason: 'resubscribe reconnects');
      client.dispose();
      async.flushMicrotasks();
    });
  });

  test('ignores callbacks from a connection that was already replaced', () {
    fakeAsync((async) {
      final client = createClient();
      client.messages.listen((_) {});
      async.flushMicrotasks();
      final stale = channels.single;

      stale.incoming.addError(StateError('boom'));
      async.flushMicrotasks();
      async.elapse(const Duration(seconds: 3));
      expect(channels, hasLength(2));
      final current = channels.last;

      // 旧连接迟到的 done 不能拆掉新连接，也不能再挂一个重连。
      stale.incoming.close();
      async.flushMicrotasks();
      async.elapse(const Duration(seconds: 30));

      expect(channels, hasLength(2));
      expect(current.sinkClosed, isFalse);
      client.dispose();
      async.flushMicrotasks();
    });
  });

  test('a dead sink triggers a reconnect instead of staying silent', () {
    fakeAsync((async) {
      final client = createClient();
      client.messages.listen((_) {});
      async.flushMicrotasks();
      final channel = channels.single;
      final sentBefore = channel.sent.length;

      channel.sinkClosed = true;
      // 30s 心跳写失败，随后按 3s 退避重连。
      async.elapse(const Duration(seconds: 40));

      expect(channel.sent, hasLength(sentBefore));
      expect(channels, hasLength(2), reason: 'heartbeat write failed');
      client.dispose();
      async.flushMicrotasks();
    });
  });

  test('a failed auth write reconnects', () {
    fakeAsync((async) {
      final client = LiveDanmakuWsClient(
        host: 'broadcastlv.chat.bilibili.com',
        wssPort: 443,
        roomId: 1234,
        token: 'token',
        buvid: 'buvid',
        channelFactory: (uri) {
          final channel = _FakeChannel(uri, sinkClosed: channels.isEmpty);
          channels.add(channel);
          return channel;
        },
      );
      client.messages.listen((_) {});
      async.flushMicrotasks();
      expect(channels, hasLength(1));
      expect(channels.single.sent, isEmpty, reason: 'write failed');

      async.elapse(const Duration(seconds: 3));

      expect(channels, hasLength(2));
      expect(channels.last.sent, hasLength(1), reason: 'auth after reconnect');
      client.dispose();
      async.flushMicrotasks();
    });
  });

  test('dispose closes the socket and stops further connections', () {
    fakeAsync((async) {
      final client = createClient();
      client.messages.listen((_) {});
      async.flushMicrotasks();

      client.dispose();
      async.flushMicrotasks();
      expect(channels.single.sinkClosed, isTrue);

      client.messages.listen((_) {});
      async.elapse(const Duration(minutes: 2));

      expect(channels, hasLength(1));
    });
  });

  test('a failed handshake is retried', () {
    fakeAsync((async) {
      var failures = 1;
      final client = LiveDanmakuWsClient(
        host: 'broadcastlv.chat.bilibili.com',
        wssPort: 443,
        roomId: 1234,
        token: 'token',
        buvid: 'buvid',
        channelFactory: (uri) {
          final channel = _FakeChannel(
            uri,
            readyError: failures-- > 0 ? StateError('handshake') : null,
          );
          channels.add(channel);
          return channel;
        },
      );
      client.messages.listen((_) {});
      async.flushMicrotasks();
      expect(channels, hasLength(1));

      async.elapse(const Duration(seconds: 3));

      expect(channels, hasLength(2));
      expect(channels.last.sent, hasLength(1), reason: 'auth after reconnect');
      client.dispose();
      async.flushMicrotasks();
    });
  });
}
