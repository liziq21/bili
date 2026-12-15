import 'package:data/data.dart';
import 'package:material_ui/material_ui.dart';

/// 打开「加入本地播放列表」选择器，把 [video] 追加到用户选中的本地播放列表。
///
/// 选择器需要媒体库的 Repository 与数据库实体，因此由路由层组装后注入：
/// 视频页只声明「把这条视频加入本地播放列表」，不依赖媒体库 Feature 的内部
/// 实现。为 null 表示未组装（隔离 widget 测试、预览），此时按钮不响应点击。
typedef AddVideoToPlaylistCallback = Future<void> Function(
  BuildContext context, {
  required String sourceId,
  required VideoModel video,
});
