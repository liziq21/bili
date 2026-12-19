/// 直播间清晰度记忆的写入协调器。
///
/// 导航栈里可能同时存在两个直播间页面，每个页面各自持有一个 `LiveBloc`，
/// 它们共写同一份偏好：`LIVE_QUALITY_BY_ROOM` 是一张房间号到清晰度的映射，
/// 每次写入都要读改写整张表。队列按偏好存储归属而不是挂在 bloc 实例上，
/// 否则两个实例的读改写会交错，后写入的会用自己读到的旧表覆盖对方刚写入
/// 的条目。
abstract final class LiveQualityWrites() {
  static final Expando<Future<void>> _tails = Expando('liveQualityWrites');

  /// 把 [write] 排到 [owner] 已排队的写入之后，返回本次写入的完成 future。
  ///
  /// 完成顺序与调用顺序一致，慢的旧写入不会在新写入之后落地。
  static Future<void> run(Object owner, Future<void> Function() write) {
    final next = (_tails[owner] ?? Future<void>.value())
        .then((_) => write())
        .catchError((Object _) {});
    _tails[owner] = next;
    return next;
  }

  /// 等待 [owner] 此刻已排队的写入落地。
  ///
  /// 读取前调用，才能看到刚切完档、仍在写队列里的清晰度。
  static Future<void> settled(Object owner) =>
      _tails[owner] ?? Future<void>.value();
}
