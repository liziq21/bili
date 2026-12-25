import 'package:drift/drift.dart';

import 'media.dart';

// Keep local-library snapshots independent of the evictable media/creator
// cache: clearing history or cached metadata must not remove saved items.

/// A locally saved video bookmark.
@DataClassName('LocalBookmarkEntity')
class LocalBookmark() extends Table {
  IntColumn get internalId => integer().autoIncrement()();
  TextColumn get sourceId => text()();
  TextColumn get originalId => text()();
  TextColumn get title => text()();
  TextColumn get url => text()();
  TextColumn get thumbnailUrl => text().nullable()();
  TextColumn get creatorProfileId => text().nullable()();
  TextColumn get creatorProfileName => text().nullable()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  @override
  String get tableName => 'local_bookmark';

  @override
  List<Set<Column>> get uniqueKeys => [
    {sourceId, originalId},
  ];
}

/// A locally saved "watch later" entry.
///
/// Separate from [LocalBookmark] on purpose: a bookmark is "keep this", a
/// watch-later entry is "play this next". Keeping them apart lets the user
/// clear one without losing the other.
@DataClassName('LocalWatchLaterEntity')
class LocalWatchLater() extends Table {
  IntColumn get internalId => integer().autoIncrement()();
  TextColumn get sourceId => text()();
  TextColumn get originalId => text()();
  TextColumn get title => text()();
  TextColumn get url => text()();
  TextColumn get thumbnailUrl => text().nullable()();
  TextColumn get creatorProfileId => text().nullable()();
  TextColumn get creatorProfileName => text().nullable()();
  DateTimeColumn get savedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  String get tableName => 'local_watch_later';

  @override
  List<Set<Column>> get uniqueKeys => [
    {sourceId, originalId},
  ];
}

/// A source-scoped local playlist.
@DataClassName('LocalPlaylistEntity')
class LocalPlaylist() extends Table {
  IntColumn get internalId => integer().autoIncrement()();
  TextColumn get sourceId => text()();
  TextColumn get name => text()();
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  String get tableName => 'local_playlist';

  @override
  List<Set<Column>> get uniqueKeys => [
    {sourceId, name},
  ];
}

/// An ordered playlist entry. There is intentionally no uniqueness constraint:
/// users may add the same video more than once.
@TableIndex(
  name: 'local_playlist_item_order',
  columns: {#playlistId, #position, #internalId},
)
@DataClassName('LocalPlaylistItemEntity')
class LocalPlaylistItem() extends Table {
  IntColumn get internalId => integer().autoIncrement()();
  IntColumn get playlistId => integer().references(
    LocalPlaylist,
    #internalId,
    onDelete: KeyAction.cascade,
  )();
  TextColumn get sourceId => text()();
  TextColumn get originalId => text()();
  TextColumn get title => text()();
  TextColumn get url => text()();
  TextColumn get thumbnailUrl => text().nullable()();
  IntColumn get position => integer()();
  DateTimeColumn get addedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  String get tableName => 'local_playlist_item';
}

/// A source-scoped local creator subscription.
///
/// [internalId] doubles as the subscription generation token: unsubscribing
/// deletes the row, so resubscribing inserts a new one with a new id and any
/// in-flight response from the previous generation can be rejected.
///
/// [subscribedAt] is the local instant the user started following the creator,
/// written in UTC when the row is created and never rewritten by metadata
/// refreshes. Only content published after it may become unread.
///
/// [initialSyncCompletedAt] is null until the first bounded sync of the current
/// generation has succeeded for every enabled capability. It replaces "does
/// this channel have any feed row" as the first-sync marker: leftover history
/// from a previous generation must not make a new subscription look synced.
@DataClassName('LocalSubscriptionEntity')
class LocalSubscription() extends Table {
  IntColumn get internalId => integer().autoIncrement()();
  TextColumn get sourceId => text()();
  TextColumn get originalId => text()();
  TextColumn get name => text()();
  TextColumn get thumbnailUrl => text().nullable()();
  TextColumn get groupName => text().withDefault(const Constant(''))();
  DateTimeColumn get subscribedAt =>
      dateTime().withDefault(currentDateAndTime)();
  DateTimeColumn get initialSyncCompletedAt => dateTime().nullable()();

  @override
  String get tableName => 'local_subscription';

  @override
  List<Set<Column>> get uniqueKeys => [
    {sourceId, originalId},
  ];
}

/// A feed entry from a subscribed channel (video/article/post).
///
/// Stores the minimal metadata needed to display in the subscription feed,
/// plus a read marker. The entry is scoped by [sourceId] and [channelId]
/// to match the subscription, and deduplicated by [entryId].
///
/// Identity: [entryId] is the platform-local original id (a bvid, a `cv` id),
/// so it is only unique inside one source and channel. The stable identity of a
/// row is the (`sourceId`, `channelId`, `entryId`) tuple; never key UI state or
/// navigation on [entryId] alone.
///
/// Times: [publishedAt] is when the content was published on the platform and
/// may be absent. [insertedAt] is when this app first stored the row; metadata
/// refreshes do not change it, and it is never shown as a publication time.
/// Incremental loading decides its boundary from stored [entryId]s and pruning
/// compares [publishedAt], so neither depends on [insertedAt].
///
/// Read state: the repository derives the initial [isRead] from the source's
/// published-at precision and the subscription's `subscribedAt` (ADR-0005).
/// Only an exact publication time strictly after the subscription can be
/// unread; history, relative times and unknown times are stored read. Metadata
/// refreshes never rewrite [isRead] or [insertedAt].
@TableIndex(
  name: 'feed_entry_channel_time',
  columns: {#sourceId, #channelId, #publishedAt},
)
@DataClassName('FeedEntryEntity')
class FeedEntry() extends Table {
  static const String typeVideo = Media.typeVideo;
  static const String typeArticle = Media.typeArticle;
  static const String typePost = Media.typePost;

  IntColumn get internalId => integer().autoIncrement()();
  TextColumn get sourceId => text()();
  TextColumn get channelId => text()();

  /// Platform-local original id (for example a video bvid or an article `cv`
  /// id); not unique across sources or channels.
  TextColumn get entryId => text()();

  /// Stable content type: one of [typeVideo], [typeArticle], [typePost].
  TextColumn get entryType => text()();
  TextColumn get title => text()();

  /// Platform-provided plain-text excerpt; null when the platform has none.
  TextColumn get summary => text().nullable()();
  TextColumn get url => text()();
  TextColumn get thumbnailUrl => text().nullable()();
  TextColumn get creatorProfileId => text().nullable()();
  TextColumn get creatorProfileName => text().nullable()();

  /// Publication time on the platform; null when the platform omits it.
  DateTimeColumn get publishedAt => dateTime().nullable()();

  BoolColumn get isRead => boolean().withDefault(const Constant(false))();

  /// Local first-insert time; unchanged by later metadata refreshes.
  DateTimeColumn get insertedAt => dateTime().withDefault(currentDateAndTime)();

  @override
  String get tableName => 'feed_entry';

  @override
  List<Set<Column>> get uniqueKeys => [
    {sourceId, channelId, entryId},
  ];

  @override
  List<String> get customConstraints => const [
    "CHECK (entry_type IN ('video', 'article', 'post'))",
  ];
}
