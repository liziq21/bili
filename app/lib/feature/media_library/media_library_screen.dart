import 'package:material_ui/material_ui.dart';

import '../../routing/navigation_callbacks.dart';
import 'history_header.dart';
import 'history_list.dart';

/// 「我的」页（底部导航第三项）
///
/// 当前只承载「观看历史」。收藏、下载和批量管理由本地库的其他功能负责，
/// 这里保持历史列表自身的分页、来源标识和导航行为。
///
/// 列表用行式而非网格：历史的语义是「按时间回看」，每条都要看清标题、来源与
/// 观看时间，行式一屏能放下条数更多；网格把每条压成小方块，时间信息挤在一行里。
///
/// [MediaHistoryCubit] 由路由提供：本页若自己再建一个，加载第一页会查询两次，
/// 而列表与翻页状态在两处实例上会各走各的。
class const MediaLibraryScreen({
  super.key,

  /// 点按历史条目时的回调
  final MediaLibraryVideoNavCallback? onVideoTap,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            const SliverToBoxAdapter(child: HistoryHeader()),
            HistoryList(onVideoTap: onVideoTap),
          ],
        ),
      ),
    );
  }
}
