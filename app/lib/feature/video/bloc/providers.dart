import 'package:data/data.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../data/repository/video_comment_repository.dart';
import '../../../data/repository/video_detail_repository.dart';
import '../../../data/repository/local_library_repository.dart';
import '../../../domain/content_filter_rules_repository.dart';
import 'video_bloc.dart';
import 'video_comment_bloc.dart';

List<BlocProvider> getVideoBlocProviders(
  BuildContext context, {
  required String videoId,
  int? pageIndex,
  VideoDetailRepository? customDetailRepo,
  VideoCommentRepository? customCommentRepo,
}) {
  final detailRepo = customDetailRepo ?? context.read<VideoDetailRepository?>();
  final commentRepo =
      customCommentRepo ?? context.read<VideoCommentRepository?>();
  final localLibraryRepository = context.read<LocalLibraryRepository?>();
  final contentFilterRulesRepository = context
      .read<ContentFilterRulesRepository?>();
  final sourceId = context.read<MediaSource>().id;

  return [
    if (detailRepo != null)
      BlocProvider<VideoBloc>(
        create: (_) =>
            VideoBloc(
                repository: detailRepo,
                localLibraryRepository: localLibraryRepository,
                sourceId: sourceId,
                contentFilterRulesRepository: contentFilterRulesRepository,
              )
              ..add(LoadVideoDetail(videoId, pageIndex: pageIndex))
              ..add(LoadMediaStream(videoId, pageIndex: pageIndex)),
      ),
    if (commentRepo != null)
      BlocProvider<VideoCommentBloc>(
        create: (_) =>
            VideoCommentBloc(repository: commentRepo)
              ..add(LoadVideoComments(videoId)),
      ),
  ];
}
