import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../data/repository/app_live_room_repository.dart';
import '../../../domain/effective_source_capabilities.dart';
import '../../../datastore/preferences_data_source.dart';
import 'live_bloc.dart';

List<BlocProvider> getLiveBlocProviders(
  BuildContext context, {
  required int roomId,
}) {
  final repo = context.read<AppLiveRoomRepository?>();
  if (repo == null) return const [];

  final preferences = context.read<PreferencesDataSource?>();
  final liveStreamAvailable =
      context.read<EffectiveSourceCapabilities?>()?.liveStreamAvailable ?? true;

  return [
    BlocProvider<LiveBloc>(
      create: (_) {
        final bloc = LiveBloc(repository: repo, preferences: preferences)
          ..add(LoadLiveRoomDetail(roomId));
        if (liveStreamAvailable) bloc.add(LoadLiveStream(roomId));
        return bloc;
      },
    ),
  ];
}
