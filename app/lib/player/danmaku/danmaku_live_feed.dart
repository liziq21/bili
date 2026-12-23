import 'dart:collection';

import 'package:data/data.dart';

/// 直播弹幕的有界可变缓冲，显式记录追加与裁剪，供增量时间线消费。
///
/// 直播浮层每收到一条弹幕就 [append]，并按保留窗口 [pruneBefore]。缓冲只追加
/// 到尾部、只从头部裁剪，因此绝对序号单调递增：缓存据此只消费「上次以来追加
/// 的部分」，无需复制整份列表，也无需每次 O(n) 前缀比较来猜测变化。
///
/// 对外通过 [snapshot] 暴露不可变视图；调用方不得直接修改内部存储。快照只在
/// 生成它的那一帧内有效——同一帧里不会再有 append/prune，浮层也总是把最新的
/// 快照交给绘制。裁剪到一定比例后会物理回收前缀以保持内存有界。
final class DanmakuLiveFeed() {
  /// 存储区间 [_base, totalAppended) 的弹幕，[_base] 之前的已物理回收。
  final List<DanmakuComment> _store = [];
  int _base = 0;
  int _totalAppended = 0;
  int _prunedThrough = 0;
  int _epoch = 0;

  bool get isEmpty => _prunedThrough >= _totalAppended;

  DanmakuComment? get last => isEmpty ? null : _store.last;

  /// 追加一条弹幕。
  void append(DanmakuComment comment) {
    _store.add(comment);
    _totalAppended++;
  }

  /// 丢弃开始时刻早于 [cutoff] 的弹幕；返回是否真的移除了条目。
  ///
  /// 只推进已裁剪的绝对序号，必要时回收前缀，不移动仍在保留区间的条目。
  bool pruneBefore(Duration cutoff) {
    assert(_prunedThrough >= _base, 'prunedThrough must not fall behind base');
    var advanced = 0;
    while (_prunedThrough + advanced < _totalAppended &&
        _store[_prunedThrough + advanced - _base].startTime < cutoff) {
      advanced++;
    }
    if (advanced == 0) return false;
    _prunedThrough += advanced;
    _compact();
    return true;
  }

  /// 清空所有弹幕并开启新的 epoch，缓存看到新 epoch 后会全量重建。
  void clear() {
    _store.clear();
    _base = _totalAppended;
    _prunedThrough = _totalAppended;
    _epoch++;
  }

  void _compact() {
    final reclaimable = _prunedThrough - _base;
    // 摊还 O(1)：回收量占到存储一半以上时才搬移，避免每次裁剪都移动整个缓冲。
    if (reclaimable > 0 && reclaimable * 2 >= _store.length) {
      _store.removeRange(0, reclaimable);
      _base = _prunedThrough;
    }
  }

  DanmakuLiveFeedSnapshot snapshot() => DanmakuLiveFeedSnapshot(
    _store,
    _base,
    _prunedThrough,
    _totalAppended,
    _epoch,
  );
}

/// [DanmakuLiveFeed] 的不可变视图，同时实现 [List] 以便直接交给绘制层。
///
/// 元素按追加顺序排列，只包含尚未裁剪的弹幕（绝对序号
/// `[prunedThrough, totalAppended)`）。下标访问按快照生成时的 [_base] 映射到
/// 底层存储；因此快照必须在同一帧内消费，不能让浮层在读取前继续追加或裁剪。
final class DanmakuLiveFeedSnapshot(
  final List<DanmakuComment> _store,
  final int _base,
  final int prunedThrough,
  final int totalAppended,
  final int epoch,
) extends ListBase<DanmakuComment> {
  /// 空缓冲的快照，便于初始化。
  static final DanmakuLiveFeedSnapshot empty = DanmakuLiveFeedSnapshot(
    const [],
    0,
    0,
    0,
    0,
  );

  /// 按绝对序号取一条仍保留的弹幕。
  ///
  /// 只接受 `[prunedThrough, totalAppended)` 内的序号；越界（含已裁剪或尚未
  /// 追加）一律抛 [RangeError]，不会因为物理回收进度不同而返回已裁剪条目。
  DanmakuComment commentAt(int absoluteIndex) {
    RangeError.checkValueInInterval(
      absoluteIndex,
      prunedThrough,
      totalAppended - 1,
      'absoluteIndex',
    );
    return _store[absoluteIndex - _base];
  }

  /// 按追加顺序遍历仍保留的弹幕。
  Iterable<DanmakuComment> get retainedComments sync* {
    for (var absolute = prunedThrough; absolute < totalAppended; absolute++) {
      yield commentAt(absolute);
    }
  }

  @override
  int get length => totalAppended - prunedThrough;

  @override
  set length(int value) => throw UnsupportedError('read only snapshot');

  @override
  DanmakuComment operator [](int index) => commentAt(prunedThrough + index);

  @override
  void operator []=(int index, DanmakuComment value) =>
      throw UnsupportedError('read only snapshot');
}
