import 'package:cached_network_image_ce/cached_network_image.dart';
import 'package:data/data.dart';
import 'package:material_ui/material_ui.dart';

import 'comment_emote.dart';

/// Comment text with inline emote images.
class const CommentContent({
  super.key,
  required final String content,
  required final List<VideoCommentEmote> emotes,
  required final TextStyle style,
  final InlineSpan? leading,
}) extends StatefulWidget {
  @override
  State<CommentContent> createState() => _CommentContentState();
}

class _CommentContentState() extends State<CommentContent> {
  late CommentEmoteMatcher _matcher;

  @override
  void initState() {
    super.initState();
    _matcher = CommentEmoteMatcher.from(widget.emotes);
  }

  @override
  void didUpdateWidget(covariant CommentContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.emotes, widget.emotes)) {
      _matcher = CommentEmoteMatcher.from(widget.emotes);
    }
  }

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        if (widget.leading != null) widget.leading!,
        for (final part in _matcher.split(widget.content))
          switch (part) {
            CommentTextPart(:final text) => TextSpan(
              text: text,
              style: widget.style,
            ),
            CommentEmotePart(:final token, :final url) => WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: InlineCommentEmote(
                token: token,
                url: url,
                style: widget.style,
              ),
            ),
          },
      ],
    ),
  );
}

/// A single emote token rendered at the surrounding text size.
class const InlineCommentEmote({
  super.key,
  required final String token,
  required final String url,
  required final TextStyle style,
}) extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final size =
        MediaQuery.textScalerOf(context).scale(style.fontSize ?? 13) * 1.5;
    return Image(
      image: CachedNetworkImageProvider(url),
      width: size,
      height: size,
      fit: BoxFit.contain,
      // The token itself leaves the text flow, so read it out here.
      semanticLabel: commentEmoteLabel(token),
      // A failed image keeps a readable name instead of the raw `[token]`.
      errorBuilder: (context, error, stackTrace) =>
          Text(commentEmoteLabel(token), style: style),
    );
  }
}
