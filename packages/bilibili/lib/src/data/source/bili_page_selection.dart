import 'package:bpi/bpi.dart';

/// 把 1 起算的分 P 序号映射到该分 P。
///
/// [pageIndex] 为 null 表示「默认分 P」，即第一个分 P；`pageIndex == 1` 也
/// 对应第一个分 P。序号越界返回 null，让调用方按自己的能力语义报错或降级
/// ——播放地址与弹幕属于用户明确要求的内容，不得退回第一分 P（#1244、
/// #1291）；章节是可选项，降级为空。
VideoPart? biliPageAt(List<VideoPart> pages, int? pageIndex) {
  if (pageIndex == null) return pages.isEmpty ? null : pages.first;
  if (pageIndex < 1 || pageIndex > pages.length) return null;
  return pages[pageIndex - 1];
}
