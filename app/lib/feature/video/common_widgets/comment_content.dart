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
    final fontSize = style.fontSize ?? 13;
    final textScaler = MediaQuery.textScalerOf(context);
    final size = textScaler.scale(fontSize) * 1.5;
    // An emote is painted at text size, so decoding the CDN original keeps a
    // bitmap many times larger than the pixels actually drawn (#1107). Cap the
    // decode at the painted physical size, which follows the text scaler so
    // enlarged text still gets enough pixels to stay sharp.
    //
    // The `WidgetSpan` this widget sits in wraps its child in a scale transform
    // whose factor comes from the paragraph's font size (this span sets no style
    // of its own), so the painted box is `size` times that factor again.
    final paragraphFontSize =
        DefaultTextStyle.of(context).style.fontSize ?? kDefaultFontSize;
    final paintedSize =
        size * (textScaler.scale(paragraphFontSize) / paragraphFontSize);
    final decodeSize = (paintedSize * MediaQuery.devicePixelRatioOf(context))
        .ceil();
    return Image(
      image: ResizeImage(
        CachedNetworkImageProvider(url),
        width: decodeSize,
        height: decodeSize,
        // `fit` bounds both sides without squashing a non-square emote into
        // the square slot the text flow reserves for it.
        policy: ResizeImagePolicy.fit,
      ),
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
