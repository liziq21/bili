import 'package:data/data.dart';
import 'package:equatable/equatable.dart';
import 'package:meta/meta.dart';

/// One piece of comment text: plain characters or a mapped emote token.
@immutable
sealed class const CommentSpanPart() extends Equatable;

final class const CommentTextPart(final String text) extends CommentSpanPart {
  @override
  List<Object?> get props => [text];
}

final class const CommentEmotePart(final String token, final String url)
    extends CommentSpanPart {
  @override
  List<Object?> get props => [token, url];
}

/// Compiled token matcher for one comment's emote map.
///
/// The token map and pattern are built once per comment instead of on every
/// rebuild: a scrolling list rebuilds its visible items each frame.
class const CommentEmoteMatcher._(
  final Map<String, String> _urlByToken,
  final RegExp? _pattern,
) {
  factory from(List<VideoCommentEmote> emotes) {
    final urlByToken = <String, String>{
      for (final emote in emotes)
        if (emote.token.isNotEmpty && emote.url.isNotEmpty)
          emote.token: emote.url,
    };
    if (urlByToken.isEmpty) {
      return const CommentEmoteMatcher._(<String, String>{}, null);
    }
    final tokens = urlByToken.keys.toList()
      ..sort((a, b) => b.length.compareTo(a.length));
    return CommentEmoteMatcher._(
      urlByToken,
      RegExp(tokens.map(RegExp.escape).join('|')),
    );
  }

  /// Splits [content] into text and mapped emote tokens.
  ///
  /// Only tokens the platform listed are replaced, so a bracketed word that is
  /// not an emote keeps its text.
  List<CommentSpanPart> split(String content) {
    final pattern = _pattern;
    if (pattern == null || content.isEmpty) {
      return [CommentTextPart(content)];
    }

    final parts = <CommentSpanPart>[];
    var cursor = 0;
    for (final match in pattern.allMatches(content)) {
      if (match.start > cursor) {
        parts.add(CommentTextPart(content.substring(cursor, match.start)));
      }
      final token = match.group(0)!;
      parts.add(CommentEmotePart(token, _urlByToken[token]!));
      cursor = match.end;
    }
    if (cursor < content.length) {
      parts.add(CommentTextPart(content.substring(cursor)));
    }
    return parts;
  }
}

/// Strips the brackets from an emote token for screen readers and for the
/// fallback shown when the image fails to load.
String commentEmoteLabel(String token) =>
    token.length > 2 && token.startsWith('[') && token.endsWith(']')
    ? token.substring(1, token.length - 1)
    : token;
