import 'package:app/database/table/local_library.dart';
import 'package:app/design/design.dart';
import 'package:app/feature/feed/feed_entry_type.dart';
import 'package:app/l10n/localization_file/app_localizations_en.dart';
import 'package:app/l10n/localization_file/app_localizations_zh.dart';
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
      expect(kind.opensPlayer, isFalse);
      expect(kind.icon, AppIcons.openInNew);
      expect(kind.label(AppLocalizationsEn()), 'Link');
      expect(kind.label(AppLocalizationsZh()), '链接');
    });

    test('only video entries open the player', () {
      expect(FeedEntryKind.video.opensPlayer, isTrue);
      expect(FeedEntryKind.article.opensPlayer, isFalse);
      expect(FeedEntryKind.post.opensPlayer, isFalse);
      expect(FeedEntryKind.unknown.opensPlayer, isFalse);
    });

    test('gives each kind a distinct icon and localized label', () {
      final en = AppLocalizationsEn();
      final zh = AppLocalizationsZh();
      final icons = {for (final kind in FeedEntryKind.values) kind.icon};
      final labels = {for (final kind in FeedEntryKind.values) kind.label(en)};

      expect(icons, hasLength(FeedEntryKind.values.length));
      expect(labels, hasLength(FeedEntryKind.values.length));
      expect(FeedEntryKind.video.label(zh), '视频');
      expect(FeedEntryKind.article.label(zh), '文章');
      expect(FeedEntryKind.post.label(zh), '图文');
    });
  });
}
