import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:logging/logging.dart';

import '../data/repository/media_history_repository.dart';
import '../data/repository/recent_search_query/default_recent_search_query_repository.dart';
import '../data/repository/recent_search_query/recent_search_query_repository.dart';
import '../data/repository/local_library_repository.dart';
import '../data/repository/user_data/default_user_data_repository.dart';
import '../data/repository/user_data/user_data_repository.dart';
import '../database/app_database.dart';
import '../database/dao/bookmarks_dao.dart';
import '../database/dao/creator_profile_dao.dart';
import '../database/dao/feed_dao.dart';
import '../database/dao/media_history_dao.dart';
import '../database/dao/playlists_dao.dart';
import '../database/dao/recent_search_query_dao.dart';
import '../database/dao/subscriptions_dao.dart';
import '../database/dao/watch_later_dao.dart';
import '../datastore/preferences_data_source.dart';
import '../domain/content_filter_rules_repository.dart';
import '../domain/feed_load_manager.dart';
import '../domain/feed_update_notifier.dart';
import '../domain/get_recent_search_queries_use_case.dart';
import '../domain/sleep_timer_notifier.dart';
import '../feature/notification/local_feed_update_notifier.dart';
import '../feature/notification/sleep_timer_notifier.dart';

final _log = Logger('DatabaseProviders');

List<RepositoryProvider> get databaseProviders => [
  RepositoryProvider<AppDatabase>(
    create: (_) => .new(),
    dispose: (database) {
      _log.fine('Provider dispose called for AppDatabase');
      database
          .close()
          .then((_) {
            _log.fine('AppDatabase successfully closed.');
          })
          .catchError((e) {
            _log.warning('Error closing AppDatabase: $e');
          });
      _log.fine('Provider dispose finished');
    },
  ),
  RepositoryProvider<RecentSearchQueryDao>(
    create: (context) => context.read<AppDatabase>().recentSearchQueryDao,
  ),
  RepositoryProvider<MediaHistoryDao>(
    create: (context) => context.read<AppDatabase>().mediaHistoryDao,
  ),
  RepositoryProvider<BookmarksDao>(
    create: (context) => context.read<AppDatabase>().bookmarksDao,
  ),
  RepositoryProvider<WatchLaterDao>(
    create: (context) => context.read<AppDatabase>().watchLaterDao,
  ),
  RepositoryProvider<SubscriptionsDao>(
    create: (context) => context.read<AppDatabase>().subscriptionsDao,
  ),
  RepositoryProvider<PlaylistsDao>(
    create: (context) => context.read<AppDatabase>().playlistsDao,
  ),
  RepositoryProvider<CreatorProfileDao>(
    create: (context) => context.read<AppDatabase>().creatorProfileDao,
  ),
  RepositoryProvider<FeedDao>(
    create: (context) => context.read<AppDatabase>().feedDao,
  ),
];

List<RepositoryProvider> get preferencesProviders => [
  RepositoryProvider<PreferencesDataSource>(
    create: (_) => .new(),
    dispose: (pref) => pref.dispose(),
  ),
];

List<RepositoryProvider> get repoProviders => [
  ...databaseProviders,
  ...preferencesProviders,
  RepositoryProvider<UserDataRepository>(
    create: ((context) => DefaultUserDataRepository(context.read())),
  ),
  RepositoryProvider<ContentFilterRulesRepository>(
    create: (context) => ContentFilterRulesRepository(context.read()),
  ),
  RepositoryProvider<RecentSearchQueryRepository>(
    create: ((context) => DefaultRecentSearchQueryRepository(
      recentSearchQueryDao: context.read(),
    )),
  ),
  RepositoryProvider<MediaHistoryRepository>(
    create: (context) => LocalMediaHistoryRepository(dao: context.read()),
  ),
  RepositoryProvider<LocalLibraryRepository>(
    create: (context) => LocalLibraryRepository(
      bookmarksDao: context.read(),
      watchLaterDao: context.read(),
      subscriptionsDao: context.read(),
      playlistsDao: context.read(),
    ),
  ),
  RepositoryProvider<GetRecentSearchQueriesUseCase>(
    create: (context) => .new(recentSearchQueryRepository: context.read()),
  ),
  RepositoryProvider<FeedUpdateNotifier>(
    create: (context) => LocalFeedUpdateNotifier(context.read()),
    dispose: (notifier) => notifier.dispose(),
  ),
  // 首页与订阅动态分支共享，避免同一数据源并发跑两轮增量。
  RepositoryProvider<FeedLoadCoordinator>(create: (_) => .new()),
  RepositoryProvider<SleepTimerNotifier>(
    create: (_) => LocalSleepTimerNotifier(),
  ),
];
