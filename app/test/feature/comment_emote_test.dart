import 'package:app/feature/video/common_widgets/comment_emote.dart';
import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(CommentEmoteMatcher, () {
    test('splits mapped tokens into text and emote parts', () {
      final matcher = CommentEmoteMatcher.from(const [
        VideoCommentEmote(
          token: '[doge]',
          url: 'https://example.test/doge.png',
        ),
      ]);

      final parts = matcher.split('nice [doge] indeed');

      expect(parts, hasLength(3));
      expect((parts[0] as CommentTextPart).text, 'nice ');
      final emote = parts[1] as CommentEmotePart;
      expect(emote.token, '[doge]');
      expect(emote.url, 'https://example.test/doge.png');
      expect((parts[2] as CommentTextPart).text, ' indeed');
    });

    test('keeps a bracketed word the platform did not map', () {
      final matcher = CommentEmoteMatcher.from(const [
        VideoCommentEmote(token: '[doge]', url: 'https://example.test/d.png'),
      ]);

      final parts = matcher.split('not [cat] an emote');

      expect(parts, hasLength(1));
      expect((parts.single as CommentTextPart).text, 'not [cat] an emote');
    });

    test('matches the longest token when one token prefixes another', () {
      // ':smile' is a real prefix of ':smile2', so an unsorted alternation
      // would stop at the shorter token and this assertion would fail.
      final matcher = CommentEmoteMatcher.from(const [
        VideoCommentEmote(token: ':smile', url: 'https://example.test/smile'),
        VideoCommentEmote(token: ':smile2', url: 'https://example.test/smile2'),
      ]);

      expect(matcher.split(':smile2'), [
        const CommentEmotePart(':smile2', 'https://example.test/smile2'),
      ]);
      expect(matcher.split(':smile'), [
        const CommentEmotePart(':smile', 'https://example.test/smile'),
      ]);
    });

    test('returns the whole content as text when no emote is mapped', () {
      final matcher = CommentEmoteMatcher.from(const []);

      expect(
        matcher.split('plain text').single,
        isA<CommentTextPart>().having(
          (part) => part.text,
          'text',
          'plain text',
        ),
      );
      expect(matcher.split(''), hasLength(1));
    });

    test('ignores emotes with an empty token or url', () {
      final matcher = CommentEmoteMatcher.from(const [
        VideoCommentEmote(token: '', url: 'https://example.test/empty.png'),
        VideoCommentEmote(token: '[blank]', url: ''),
      ]);

      final parts = matcher.split('[blank]');

      expect(parts, hasLength(1));
      expect((parts.single as CommentTextPart).text, '[blank]');
    });
  });

  group(commentEmoteLabel, () {
    test('strips the brackets of a bracketed token', () {
      expect(commentEmoteLabel('[doge]'), 'doge');
    });

    test('leaves a bare token and an empty bracket pair alone', () {
      expect(commentEmoteLabel('doge'), 'doge');
      expect(commentEmoteLabel('[]'), '[]');
    });
  });
}
