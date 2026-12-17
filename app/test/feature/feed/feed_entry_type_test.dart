import 'package:app/database/table/local_library.dart';
import 'package:app/design/design.dart';
import 'package:app/feature/feed/feed_entry_type.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group(FeedEntryKind, () {
    test('maps every stored entry type to its own kind', () {
      expect(
        FeedEntryKind.fromEntryType(FeedEntry.typeVideo),
        FeedEntryKind.video,
      );
      expect(
        FeedEntryKind.fromEntryType(FeedEntry.typeArticle),
        FeedEntryKind.article,
      );
      expect(
        FeedEntryKind.fromEntryType(FeedEntry.typePost),
        FeedEntryKind.post,
      );
    });

    test('degrades an unknown entry type to a copyable link', () {
      final kind = FeedEntryKind.fromEntryType('live');

      expect(kind, FeedEntryKind.unknown);
      expect(kind.opensInApp, isFalse);
      expect(kind.icon, AppIcons.openInNew);
      expect(kind.label(null), 'Link');
    });

    test('only video entries open inside the app', () {
      expect(FeedEntryKind.video.opensInApp, isTrue);
      expect(FeedEntryKind.article.opensInApp, isFalse);
      expect(FeedEntryKind.post.opensInApp, isFalse);
      expect(FeedEntryKind.unknown.opensInApp, isFalse);
    });

    test('gives each kind a distinct icon and fallback label', () {
      final icons = {for (final kind in FeedEntryKind.values) kind.icon};
      final labels = {
        for (final kind in FeedEntryKind.values) kind.label(null),
      };

      expect(icons, hasLength(FeedEntryKind.values.length));
      expect(labels, hasLength(FeedEntryKind.values.length));
    });
  });
}
