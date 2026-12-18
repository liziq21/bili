import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:go_router/go_router.dart';
import 'package:model/model.dart';
import 'package:provider/provider.dart';

import '../datastore/preferences_data_source.dart';
import '../design/design.dart';
import '../l10n/localization_file/app_localizations.dart';
import 'app_navigation_shell.dart';
import 'routes.dart';
import 'search_focus_controller.dart';

/// 底部导航目的地
///
/// 只列仓内已有数据支撑的四项：发现 / 订阅 / 搜索 / 活动记录。订阅动态读
/// `feed_entry` 表（由 `FeedLoadManager` 落库），数据源不提供频道投稿能力时
/// 页面给出「该数据源暂不支持订阅动态」，而不是给一个点开就崩的导航项。
/// 第四项承载本地观看历史、收藏、订阅与播放列表，不表示账号或个人资料。
///
/// 搜索目的地的聚焦策略在这里组装：进入时读应用级设置决定是否唤起键盘，
/// 重复点按时总是聚焦。控制器语义见 [SearchFocusController]。
List<AppNavDestination> appNavDestinations(BuildContext context) {
  final l10n = AppLocalizations.of(context)!;
  return [
    AppNavDestination(
      label: l10n.navDiscoverLabel,
      icon: AppIcons.discover,
      selectedIcon: AppIcons.discoverSelected,
    ),
    AppNavDestination(
      label: l10n.navSubscriptionLabel,
      icon: AppIcons.feed,
      selectedIcon: AppIcons.feedSelected,
    ),
    AppNavDestination(
      label: l10n.search,
      icon: AppIcons.search,
      selectedIcon: AppIcons.searchSelected,
      // 进入搜索分支只在「自动展开键盘」开启时唤起键盘；默认关闭，从别的
      // 目的地切过去只展示页面。
      onSelected: () {
        final controller = context.read<SearchFocusController>();
        final router = GoRouter.of(context);
        unawaited(
          controller.requestEntryFocus(
            readAutoExpandKeyboard: () =>
                _readAutoExpandSearchKeyboard(context),
            // 读取设置期间用户可能已经切到别的目的地，或被推入的详情页盖住
            // 搜索页：那时不能唤起键盘。
            isSearchEntryActive: () =>
                router.state.uri.path == Routes.searchEntry,
          ),
        );
      },
      // 重复点按已在搜索页时把焦点交回输入框，并声明已消费该事件，
      // 避免导航层把用户带回搜索分支根。这是显式操作，不受自动展开设置影响。
      onReselect: () {
        context.read<SearchFocusController>().requestFocus();
        return AppNavReselectResult.handled;
      },
    ),
    AppNavDestination(
      label: l10n.activityLog,
      icon: AppIcons.activityLog,
      selectedIcon: AppIcons.activityLogSelected,
    ),
  ];
}

/// 读取「进入搜索页自动展开键盘」的应用级设置。
///
/// 未注入偏好存储或读取失败时按默认关闭处理：调用方只在返回 true 时聚焦。
Future<bool> _readAutoExpandSearchKeyboard(BuildContext context) async {
  final preferences = context.read<PreferencesDataSource?>();
  if (preferences == null) return false;
  final result = await preferences.get(PreferencesKey.autoExpandSearchKeyboard);
  return result is Success<bool, Exception> && result.success;
}
