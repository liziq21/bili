import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:meta/meta.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'danmaku_frame_decoder.dart';
import 'danmaku_message.dart';
import 'packet.dart';

/// B站直播弹幕 WebSocket 客户端。
///
/// 连接 wss://`host`:`wssPort`/sub → 发送鉴权包（op=7，JSON 包体，
/// protover=2 声明期望 JSON 消息）→ 30s 心跳（op=2）→ 解析弹幕消息流
/// （op=5）。断线后按退避重连。
///
/// 调用方订阅 [messages] 即触发连接；末次取消订阅即断开并停止重连，
/// 再次订阅会重新连接。[dispose] 之后永久停止。
class LiveDanmakuWsClient {
  LiveDanmakuWsClient({
    required this.host,
    required this.wssPort,
    required this.roomId,
    required this.token,
    required this.buvid,
    this.uid = 0,
    this.scheme = 'wss',
    @visibleForTesting WebSocketChannel Function(Uri uri)? channelFactory,
  }) : _channelFactory = channelFactory ?? WebSocketChannel.connect;

  final String host;
  final int wssPort;
  final int roomId;
  final String token;
  final String buvid;
  final int uid;
  final String scheme;

  /// 建连接口。[WebSocketChannel.connect] 是静态方法，测试用 fake 从这里注入。
  final WebSocketChannel Function(Uri uri) _channelFactory;

  static const Duration _heartbeatInterval = Duration(seconds: 30);
  static const List<Duration> _reconnectBackoff = [
    Duration(seconds: 3),
    Duration(seconds: 6),
    Duration(seconds: 12),
    Duration(seconds: 30),
  ];
  StreamController<DanmakuMessage>? _controller;
  WebSocketChannel? _channel;
  Timer? _heartbeatTimer;
  Timer? _reconnectTimer;
  final _decoder = DanmakuFrameDecoder();

  /// 每次建立或关闭连接都会递增。回调只处理自己那一代连接，避免旧连接的
  /// `onError`/`onDone` 拆掉后来新建的正常连接，或重复挂起重连定时器。
  int _generation = 0;
  int _reconnectAttempt = 0;
  bool _stopped = false;
  bool _disposed = false;

  /// 弹幕消息流。首次订阅触发连接；末次取消触发断开。
  Stream<DanmakuMessage> get messages {
    if (_disposed) return const Stream.empty();
    _controller ??= StreamController<DanmakuMessage>.broadcast(
      onListen: () {
        // 末次取消订阅只是暂停，不是永久停止：再次订阅要重新连接。
        if (_disposed) return;
        _stopped = false;
        _connect();
      },
      onCancel: () {
        _stopped = true;
        _close();
      },
    );
    return _controller!.stream;
  }

  /// 永久停止：断开连接、取消挂起的重连并关闭 [messages]。
  Future<void> dispose() async {
    _disposed = true;
    _stopped = true;
    _close();
    final controller = _controller;
    _controller = null;
    await controller?.close();
  }

  Future<void> _connect() async {
    if (_stopped) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;

    final generation = ++_generation;
    final uri = Uri.parse('$scheme://$host:$wssPort/sub');
    WebSocketChannel? channel;
    try {
      final connected = _channelFactory(uri);
      channel = connected;
      _channel = connected;
      await connected.ready;
      // 等待握手期间可能被取消订阅，或被后一次 _connect 取代。
      if (_stopped || generation != _generation) {
        await _closeSink(connected);
        return;
      }

      // 鉴权写失败时 _send 已经安排了重连，不要再给死连接挂心跳。
      if (!_sendAuth()) return;
      _startHeartbeat();
      _reconnectAttempt = 0;
      connected.stream.listen(
        (data) {
          if (generation != _generation) return;
          if (data is Uint8List) _handleBinary(data);
        },
        onError: (_) => _handleDisconnect(generation),
        onDone: () => _handleDisconnect(generation),
      );
    } on Object {
      // 建连失败时 channel 可能还没拿到。
      if (channel != null) await _closeSink(channel);
      if (generation == _generation) _scheduleReconnect();
    }
  }

  void _handleDisconnect(int generation) {
    if (generation != _generation) return;
    _scheduleReconnect();
  }

  bool _sendAuth() {
    final bodyBytes = utf8.encode(
      jsonEncode({
        'uid': uid,
        'roomid': roomId,
        'protover': 2,
        'buvid': buvid,
        'platform': 'web',
        'type': 2,
        'key': token,
      }),
    );
    return _send(
      WsPacket(
        packetLen: 16 + bodyBytes.length,
        headerLen: 16,
        protocolVersion: 1,
        operation: WsOperation.auth.code,
        sequence: 1,
        body: bodyBytes,
      ).encode(),
    );
  }

  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(_heartbeatInterval, (_) {
      if (_stopped) return;
      _send(
        WsPacket(
          packetLen: 16,
          headerLen: 16,
          protocolVersion: 0,
          operation: WsOperation.heartbeat.code,
          sequence: 1,
        ).encode(),
      );
    });
  }

  /// 写失败说明这条连接已经发不出去了：走正常重连，而不是留下一条
  /// 「看着还活着但哑掉」的连接。
  bool _send(List<int> bytes) {
    final channel = _channel;
    if (channel == null) return false;
    try {
      channel.sink.add(Uint8List.fromList(bytes));
      return true;
    } on Object {
      _scheduleReconnect();
      return false;
    }
  }

  void _handleBinary(List<int> data) {
    final controller = _controller;
    if (controller == null || controller.isClosed) return;
    for (final message in _decoder.add(data)) {
      controller.add(message);
    }
  }

  void _scheduleReconnect() {
    if (_stopped) return;
    // 先断开并取消挂起的重连：同一次断线可能先后触发 onError 与 onDone，
    // 不能因此挂起多个定时器（会重复建连、重复下发弹幕）。
    _close();
    final index = _reconnectAttempt < _reconnectBackoff.length
        ? _reconnectAttempt
        : _reconnectBackoff.length - 1;
    final delay = _reconnectBackoff[index];
    _reconnectAttempt++;
    _reconnectTimer = Timer(delay, () {
      _reconnectTimer = null;
      if (!_stopped) _connect();
    });
  }

  void _close() {
    // 让被关闭连接的回调失效，避免它再触发一次重连。
    _generation++;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
    final channel = _channel;
    _channel = null;
    if (channel != null) unawaited(_closeSink(channel));
    _decoder.reset();
  }

  /// 关闭 sink 只需要释放资源；已断开的连接会在这里抛错，不影响调用方。
  Future<void> _closeSink(WebSocketChannel channel) async {
    try {
      await channel.sink.close();
    } on Object {
      // 忽略：连接本来就已经断了。
    }
  }
}
