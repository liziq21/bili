import 'package:data/data.dart';
import 'package:equatable/equatable.dart';
import 'package:meta/meta.dart';

/// Metadata shown for one item in the playback queue.
///
/// [MediaStream] deliberately contains only playback data. Keeping the
/// presentation metadata here lets the player remain source-neutral while the
/// queue can still show useful titles and thumbnails.
@immutable
class const PlaybackQueueItem({
  required final MediaStream stream,
  final String? videoId,
  final String? title,
  final String? creatorName,
  final String? thumbnailUrl,

  /// 队列内稳定身份，跨地址/元数据更新与重排保持不变。
  ///
  /// 同一视频可能在队列里出现多次，[videoId] 无法区分它们；控制器为每个条目
  /// 分配一个 id，异步解析结果按 id 找回目标，元数据更新（`copyWith`）也不会
  /// 丢失身份。
  final String? id,
}) extends Equatable {
  @override
  List<Object?> get props => [
    id,
    stream.videoUrl,
    stream.audioUrl,
    videoId,
    title,
    creatorName,
    thumbnailUrl,
  ];

  PlaybackQueueItem copyWith({
    MediaStream? stream,
    String? videoId,
    String? title,
    String? creatorName,
    String? thumbnailUrl,
    String? id,
  }) {
    return PlaybackQueueItem(
      stream: stream ?? this.stream,
      videoId: videoId ?? this.videoId,
      title: title ?? this.title,
      creatorName: creatorName ?? this.creatorName,
      thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
      id: id ?? this.id,
    );
  }
}

/// 播放队列的纯数据模型：条目顺序、身份分配、地址替换与待刷新标记。
///
/// 播放器的播放列表必须与这里保持同一顺序，但那是
/// `MediaPlaybackController` 的编排职责。本类不接触播放器，因此可以在没有
/// 原生播放器的测试里直接驱动，队列规则也不会再和播放器生命周期互相牵制。
class PlaybackQueue() {
  List<PlaybackQueueItem> _items = const [];
  final Set<String> _staleItemIds = {};
  int _nextItemId = 0;
  bool _active = false;

  /// 队列条目快照，顺序即播放顺序。每次变更都会换成新的不可变列表，
  /// 读取方可以把它当作稳定快照缓存。
  List<PlaybackQueueItem> get items => _items;

  /// 各条目的播放地址，顺序与 [items] 一致。
  List<MediaStream> get streams => [for (final item in _items) item.stream];

  /// 队列长度。
  int get length => _items.length;

  /// 队列是否为空。
  bool get isEmpty => _items.isEmpty;

  /// 队列模式是否生效：`openQueueItems` 打开队列，单条 `open` 关闭；单条之后
  /// 追加成多条时由控制器重新打开，让追加出来的队列走同一套恢复路径。
  bool get isActive => _active;

  /// 打开队列模式：播放器持有整条播放列表。
  void activate() => _active = true;

  /// 关闭队列模式：播放器只持有单条媒体。
  void deactivate() => _active = false;

  /// 分配一个队列内唯一身份。
  ///
  /// 身份空间与播放器条目 `extras['itemId']` 共用：播放器事件按这个 id
  /// 找回本地条目。
  String allocateId() => '${_nextItemId++}';

  /// [item] 的身份，缺失时补发一个。
  ///
  /// 空串与 null 一样算缺失：媒体构造把两者都当成「没有身份」，若这里保留
  /// 空串，播放器事件里的 id 就会对不上队列条目。
  PlaybackQueueItem withIdentity(PlaybackQueueItem item) =>
      item.id == null || item.id!.isEmpty
      ? item.copyWith(id: allocateId())
      : item;

  /// 用 [items] 整体替换队列，缺失身份的条目按到达顺序补发。
  ///
  /// 待刷新标记随旧队列一起清空：那些 id 属于已经被替换掉的条目。
  void replaceAll(List<PlaybackQueueItem> items) {
    _items = List.unmodifiable([for (final item in items) withIdentity(item)]);
    _staleItemIds.clear();
  }

  /// 追加一条到队尾。
  void add(PlaybackQueueItem item) {
    _items = List.unmodifiable([..._items, withIdentity(item)]);
  }

  /// 移除第 [index] 条并返回它；越界时返回 null。
  PlaybackQueueItem? removeAt(int index) {
    if (index < 0 || index >= _items.length) return null;
    final next = [..._items];
    final removed = next.removeAt(index);
    _items = List.unmodifiable(next);
    if (removed.id != null) _staleItemIds.remove(removed.id);
    return removed;
  }

  /// 把第 [from] 条挪到移除后的最终下标 [to]；任一下标越界时不动。
  void move(int from, int to) {
    if (from < 0 || from >= _items.length) return;
    if (to < 0 || to >= _items.length) return;
    final next = [..._items];
    next.insert(to, next.removeAt(from));
    _items = List.unmodifiable(next);
  }

  /// 原地替换第 [index] 条的播放地址，身份与元数据保持不变。
  ///
  /// 越界时返回 false，调用方据此丢弃过期的解析结果。
  bool replaceStream(int index, MediaStream stream) {
    if (index < 0 || index >= _items.length) return false;
    final next = [..._items];
    next[index] = next[index].copyWith(stream: stream);
    _items = List.unmodifiable(next);
    return true;
  }

  /// 更新第 [index] 条的展示元数据；越界时忽略。
  void updateMetadata(
    int index, {
    String? videoId,
    String? title,
    String? creatorName,
    String? thumbnailUrl,
  }) {
    if (index < 0 || index >= _items.length) return;
    final next = [..._items];
    next[index] = next[index].copyWith(
      videoId: videoId,
      title: title,
      creatorName: creatorName,
      thumbnailUrl: thumbnailUrl,
    );
    _items = List.unmodifiable(next);
  }

  /// 第 [index] 条的地址；越界时为 null。
  MediaStream? streamAt(int index) =>
      index >= 0 && index < _items.length ? _items[index].stream : null;

  /// 第 [index] 条的身份；越界时为 null。
  String? idAt(int index) =>
      index >= 0 && index < _items.length ? _items[index].id : null;

  /// 身份为 [id] 的条目下标；不存在时为 -1。
  int indexOfId(String id) => _items.indexWhere((item) => item.id == id);

  /// 最后一条 [videoId] 匹配的条目下标；不存在时为 -1。
  int lastIndexWhereVideoId(String videoId) =>
      _items.lastIndexWhere((item) => item.videoId == videoId);

  /// 记下「地址已替换、播放列表仍是旧地址」的条目。
  void markStale(String id) => _staleItemIds.add(id);

  /// 取出并清除 [id] 的待刷新标记。
  bool takeStale(String id) => _staleItemIds.remove(id);

  /// 清除 [id] 的待刷新标记，不报告它是否存在。
  void unmarkStale(String id) => _staleItemIds.remove(id);
}
