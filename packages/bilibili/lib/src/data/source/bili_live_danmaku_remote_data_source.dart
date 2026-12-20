import 'package:bpi/bpi.dart';
import 'package:data/data.dart';

import 'bili_remote_data_source.dart';

/// B站直播弹幕数据源。
///
/// 通过 getDanmuInfo 获取弹幕服务器地址与鉴权 token，连接 WebSocket
/// 订阅实时弹幕，映射为 [DanmakuComment]。
final class BiliLiveDanmakuRemoteDataSource({
  required final NetworkLiveDataSource network,

  /// 建连工厂：测试注入 fake 客户端，生产为 null 时用默认实现。
  final LiveDanmakuWsClient Function(int roomId, NetworkLiveDanmakuInfo info)?
  wsClientFactory,
}) extends LiveDanmakuRemoteDataSource with BiliRemoteDataSource {
  static final RegExp _controlChars = RegExp(r'[\x00-\x1F\x7F]');

  /// 匿名访问的固定 buvid3（无登录态）。
  static const String _buvid =
      '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

  @override
  Stream<DanmakuComment> liveDanmaku(int roomId) async* {
    if (roomId <= 0) return;
    try {
      final info = await network.getDanmuInfo(roomId: roomId);
      final client = _createClient(roomId, info);
      try {
        // 必须用 yield* 转发：生成器挂起在 `await for` 的 await 上时，取消订阅
        // 不会传到内层流，finally 也不执行，WebSocket 会一直心跳和重连。
        yield* client.messages
            .map(_toComment)
            .where((comment) => comment != null)
            .cast<DanmakuComment>();
      } finally {
        await client.dispose();
      }
    } on Object {
      // Stream ends on error.
    }
  }

  LiveDanmakuWsClient _createClient(int roomId, NetworkLiveDanmakuInfo info) {
    final factory = wsClientFactory;
    if (factory != null) return factory(roomId, info);
    return LiveDanmakuWsClient(
      host: info.host,
      wssPort: info.wssPort,
      roomId: roomId,
      token: info.token,
      buvid: _buvid,
    );
  }

  DanmakuComment? _toComment(DanmakuMessage message) {
    final sanitized = message.content.replaceAll(_controlChars, '').trim();
    if (sanitized.isEmpty) return null;
    return DanmakuComment(
      startTime: Duration.zero,
      mode: modeOf(message.mode),
      fontSize: message.fontSize.toDouble(),
      colorArgb: 0xFF000000 | message.colorArgb,
      content: sanitized,
      rowId: message.rowId,
    );
  }

  static DanmakuMode modeOf(int mode) {
    return switch (mode) {
      4 => DanmakuMode.bottom,
      5 => DanmakuMode.top,
      6 => DanmakuMode.reverse,
      7 || 8 => DanmakuMode.special,
      _ => DanmakuMode.scrolling,
    };
  }
}
