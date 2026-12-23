import 'package:model/model.dart';

typedef PagedResult<T> = Result<Page<T>, Exception>;

class Page<T>({
  /// 本页页码，从 1 开始。
  required final int number,

  /// 已知可达页上界，不是保证存在的总页数。
  ///
  /// 来源按自己的 `noMore` / 续页令牌决定这个值：没有下一页时等于 [number]。
  /// 消费方据此判断是否还能翻页，不得把它当成精确总数展示，也不得在缺少
  /// 续页令牌时回退去重新请求首屏。
  required final int totalPages,
  required final List<T> data,
});
