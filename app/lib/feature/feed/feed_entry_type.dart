import 'package:material_ui/material_ui.dart';

import '../../database/table/local_library.dart';
import '../../design/design.dart';
import '../../l10n/localization_file/app_localizations.dart';

/// 订阅条目在界面上的类型表达。
///
/// 稳定标识仍是数据库里的 [FeedEntry.entryType]；这里只把标识映射成图标、
/// 文案和点击语义。未知取值降级为「只能复制链接」，绝不当作视频打开，也不
/// 伪造视频属性。
enum FeedEntryKind() {
  video,
  article,
  post,
  unknown;

  static FeedEntryKind fromEntryType(String entryType) => switch (entryType) {
    FeedEntry.typeVideo => .video,
    FeedEntry.typeArticle => .article,
    FeedEntry.typePost => .post,
    _ => .unknown,
  };

  /// 是否有应用内消费路径。目前只有视频能进入播放器；文章与图文没有阅读页，
  /// 未知类型更不能按视频处理。
  bool get opensInApp => this == .video;

  IconData get icon => switch (this) {
    .video => AppIcons.movie,
    .article => AppIcons.article,
    .post => AppIcons.post,
    .unknown => AppIcons.openInNew,
  };

  String label(AppLocalizations? l10n) => switch (this) {
    .video => l10n?.feedEntryTypeVideo ?? 'Video',
    .article => l10n?.feedEntryTypeArticle ?? 'Article',
    .post => l10n?.feedEntryTypePost ?? 'Post',
    .unknown => l10n?.feedEntryTypeLink ?? 'Link',
  };
}
