/// 平台明确表示该内容的评论区已被作者关闭。
///
/// 中立契约：这是永久状态，重试不会成功，界面不应再提供重试入口。具体服务包
/// 把平台异常适配成本类型，app 只识别本类型，不认识任何平台异常。
abstract interface class const CommentsClosedFailure() implements Exception;
