import 'package:bpi/bpi.dart';
import 'package:data/data.dart';
import 'package:logging/logging.dart';
import 'package:model/model.dart';

/// [Future.toResult] 的 B 站版本：把平台的风控拒绝换成 [RateLimitedFailure]。
///
/// app 只认识 `data` 的中立契约，平台异常在这一层就地适配，不下沉也不上浮。
extension BiliResultX<T> on Future<T> {
  Future<Result<T, Exception>> toBiliResult() async =>
      switch (await toResult()) {
        Success(:final success) => Result.success(success),
        Error(:final error) => Result.error(neutralizeBiliFailure(error)),
      };
}

final _log = Logger('BiliResult');

/// B 站业务码：UP 主已关闭该视频的评论区。
///
/// 这是平台的永久状态，不是限流或网络失败，重试不会成功。
const int _biliCommentsClosedCode = 12061;

/// Projects a platform exception onto the neutral contracts `app` understands.
///
/// Data sources that build their own [Result] instead of going through
/// [BiliResultX.toBiliResult] must call this in their catch block: returning
/// the raw [BiliRiskControlException] keeps its type, but the UI only
/// recognises [RateLimitedFailure], so a risk-control rejection would surface
/// as a generic failure and its retry would re-hit the same wall.
Exception neutralizeBiliFailure(Exception error) {
  if (error case BiliRiskControlException()) {
    // 中立异常只保留 message，这里把 bpi 带上的 statusCode / biliCode / uri
    // 一起打进日志，线上才分得清是风控还是普通失败。
    _log.warning('Bilibili risk-control rejection', error);
    return BiliRateLimitedException(error.message);
  }
  if (error case BiliApiException(biliCode: _biliCommentsClosedCode)) {
    // 永久关闭：界面据此显示空态且不给重试，避免用户反复点注定失败的按钮。
    return BiliCommentsClosedException(error.message);
  }
  return error;
}

/// [BiliRiskControlException] 在 `data` 层的投影。
class const BiliRateLimitedException(final String message)
    implements RateLimitedFailure {
  @override
  String toString() => 'BiliRateLimitedException: $message';
}

/// 平台「UP 主已关闭评论区」在 `data` 层的投影。
class const BiliCommentsClosedException(final String message)
    implements CommentsClosedFailure {
  @override
  String toString() => 'BiliCommentsClosedException: $message';
}
