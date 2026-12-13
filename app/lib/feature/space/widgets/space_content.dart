import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:data/data.dart';

import '../../../l10n/localization_file/app_localizations.dart';
import '../../../data/repository/channel_playlists_repository.dart';
import '../../../data/repository/channel_videos_repository.dart';
import '../../../routing/navigation_callbacks.dart';
import '../../../domain/app_settings.dart';
import '../bloc/channel_playlists_cubit.dart';
import '../bloc/channel_videos_cubit.dart';
import 'channel_playlists_list.dart';
import 'channel_states.dart';
import 'channel_tab_bar.dart';
import 'channel_videos_grid.dart';
import 'creator_profile_header.dart';

/// 一个已挂载的频道 tab：标签文案与内容视图。
typedef _ChannelTab = ({String label, Widget view});

/// 资料头 + 内容 tab。
///
/// tab 按数据源真实能力生成：视频 tab 在有 `ChannelVideosRepository` 时挂载
/// 网格（无能力时保留一个说明页）；合集 tab 只在数据源提供
/// `ChannelPlaylistsRepository` 时出现。直播 / 短视频没有可用的频道列表接口，
/// 因此不挂空 tab。用户关闭某个 tab 后该 tab 及其内容都不挂载，因此也不会
/// 发起对应网络请求。
class const SpaceContent({
  super.key,
  required final CreatorProfile profile,
  required final String mid,
  required final String? sourceId,
  required final ColorScheme colorScheme,
  required final VideoNavCallback? onVideo,
  required final PlaylistNavCallback? onPlaylist,
  required final ChannelTabSettings tabSettings,
  required final bool? isSubscribed,
  required final SubscribeToggle? onToggleSubscribe,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final videosRepository = context.read<ChannelVideosRepository?>();
    final playlistsRepository = context.read<ChannelPlaylistsRepository?>();

    final tabs = <_ChannelTab>[
      if (tabSettings.isVisible(ChannelTabs.videos))
        (
          label: l10n.videoTab,
          view: videosRepository == null
              ? const ChannelVideosUnsupported()
              : BlocProvider<ChannelVideosCubit>(
                  key: ValueKey('$mid-videos'),
                  create: (_) => ChannelVideosCubit(videosRepository, mid),
                  child: ChannelVideosGrid(onVideo: onVideo, mid: mid),
                ),
        ),
      if (tabSettings.isVisible(ChannelTabs.playlists) &&
          playlistsRepository != null)
        (
          label: l10n.channelTabPlaylists,
          view: BlocProvider<ChannelPlaylistsCubit>(
            key: ValueKey('$mid-playlists'),
            create: (_) => ChannelPlaylistsCubit(playlistsRepository, mid),
            child: ChannelPlaylistsList(onPlaylist: onPlaylist, mid: mid),
          ),
        ),
    ];

    final header = CreatorProfileHeader(
      profile: profile,
      sourceId: sourceId,
      colorScheme: colorScheme,
      isSubscribed: isSubscribed,
      onToggleSubscribe: onToggleSubscribe,
    );

    if (tabs.isEmpty) {
      return ListView(children: [header]);
    }

    final tabBar = TabBar(
      isScrollable: true,
      tabAlignment: TabAlignment.start,
      onTap: (_) => HapticFeedback.selectionClick(),
      tabs: [for (final tab in tabs) Tab(text: tab.label)],
    );
    final tabBarHeight = channelTabBarHeight(context);

    return DefaultTabController(
      length: tabs.length,
      child: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) => [
          SliverToBoxAdapter(child: header),
          SliverPersistentHeader(
            pinned: true,
            delegate: ChannelTabBar(tabBar: tabBar, height: tabBarHeight),
          ),
        ],
        body: TabBarView(children: [for (final tab in tabs) tab.view]),
      ),
    );
  }
}
