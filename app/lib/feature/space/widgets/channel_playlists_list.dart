import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:data/data.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:infinite_scroll_pagination/infinite_scroll_pagination.dart';
import 'package:material_ui/material_ui.dart';

import '../../../design/design.dart';
import '../../../l10n/localization_file/app_localizations.dart';
import '../../../main.dart';
import '../../../routing/navigation_callbacks.dart';
import '../bloc/channel_playlists_cubit.dart';
import 'channel_states.dart';

class const ChannelPlaylistsList({
  super.key,
  required final PlaylistNavCallback? onPlaylist,
  required final String mid,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ChannelPlaylistsCubit, PagingState<int, PlaylistDetail>>(
      builder: (context, state) => PagedListView<int, PlaylistDetail>(
        state: state,
        fetchNextPage: () =>
            context.read<ChannelPlaylistsCubit>().fetchNextPage(),
        builderDelegate: PagedChildBuilderDelegate<PlaylistDetail>(
          itemBuilder: (context, playlist, index) => _ChannelPlaylistTile(
            key: ValueKey(playlist.id),
            playlist: playlist,
            onTap: onPlaylist == null
                ? null
                : () => onPlaylist?.call(playlist.id),
          ),
          firstPageProgressIndicatorBuilder: (context) => Center(
            child: CircularProgressIndicator(color: $styles.colors.accentFill),
          ),
          firstPageErrorIndicatorBuilder: (context, error) =>
              ChannelSectionError(
                error: error,
                scope: 'space.playlists.$mid',
                onRetry: () =>
                    context.read<ChannelPlaylistsCubit>().fetchNextPage(),
              ),
          newPageErrorIndicatorBuilder: (context, error) =>
              ChannelSectionPageError(
                error: error,
                scope: 'space.playlists.$mid.next',
                onRetry: () =>
                    context.read<ChannelPlaylistsCubit>().fetchNextPage(),
              ),
          noItemsFoundIndicatorBuilder: (context) =>
              const ChannelPlaylistsEmpty(),
        ),
      ),
    );
  }
}

class const _ChannelPlaylistTile({
  super.key,
  required final PlaylistDetail playlist,
  required final VoidCallback? onTap,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final l10n = AppLocalizations.of(context)!;
    final total = playlist.totalCount;

    return ListTile(
      onTap: onTap,
      leading: _cover(colorScheme),
      title: Text(
        playlist.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: $styles.text.body.copyWith(color: colorScheme.onSurface),
      ),
      subtitle: total == null
          ? null
          : Text(
              l10n.playlistItemCount('$total'),
              style: $styles.text.bodySmall.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
    );
  }

  Widget _cover(ColorScheme colorScheme) {
    final url = playlist.coverUrl;
    final fallback = SizedBox(
      width: 96,
      height: 56,
      child: Icon(AppIcons.videoLibrary, color: colorScheme.onSurfaceVariant),
    );
    if (url == null || url.isEmpty) return fallback;

    return ClipRRect(
      borderRadius: BorderRadius.circular($styles.corners.sm),
      child: CachedNetworkImage(
        imageUrl: url,
        width: 96,
        height: 56,
        memCacheWidth: 320,
        fit: BoxFit.cover,
        errorBuilder: (context, url, error) => fallback,
      ),
    );
  }
}
