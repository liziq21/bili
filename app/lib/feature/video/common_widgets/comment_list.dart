import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../../../main.dart';
import '../bloc/video_comment_bloc.dart';
import 'comment_item.dart';

/// The paginated root-comment list, including its "loading more" footer.
class const CommentList({
  super.key,
  required final int commentCount,
  required final bool hasMore,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollNotification>(
        onNotification: (ScrollNotification scrollInfo) {
          if (scrollInfo.metrics.pixels >=
              scrollInfo.metrics.maxScrollExtent - 200) {
            if (scrollInfo.depth == 0) {
              context.read<VideoCommentBloc>().add(
                const FetchNextCommentPage(),
              );
            }
          }
          return false;
        },
        child: ListView.separated(
          padding: EdgeInsets.all($styles.insets.sm),
          itemCount: commentCount + (hasMore ? 1 : 0),
          separatorBuilder: (_, _) => Divider(
            height: 20,
            color: $styles.colors.outline.withValues(alpha: 0.15),
          ),
          itemBuilder: (context, index) {
            if (index >= commentCount) {
              return const _CommentListFooter();
            }

            return CommentItem(index: index);
          },
        ),
      );
}

class const _CommentListFooter() extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: EdgeInsets.symmetric(vertical: $styles.insets.xs),
      child: CircularProgressIndicator(color: $styles.colors.accentFill),
    ),
  );
}
