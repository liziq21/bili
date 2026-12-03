import 'package:app/data/repository/user_data/user_data_repository.dart';
import 'package:app/feature/home/bloc/home_bloc.dart';
import 'package:app/feature/home/home_screen.dart';
import 'package:app/providers/media_sources_provider.dart';
import 'package:data/data.dart' hide Page;
import 'package:data/data.dart' as data show Page;
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';
import 'package:model/model.dart';
import 'package:provider/provider.dart';

/// HomeScreen 的最小依赖替身：一个数据源、一条视频 Feed 与用户数据仓库。
///
/// 首页依赖 `MediaSourceCatalog`、`MediaSource` 与 `HomeBloc` 三个 provider，
/// golden 与普通 widget 测试都要搭同一套；放在这里，避免两处各写一份、行为
/// 逐渐分叉。
class FakeUserDataRepository() implements UserDataRepository {
  @override
  Stream<UserData> get data => Stream.empty();

  @override
  Future<Result<void, Exception>> setSourceId(String sourceId) async =>
      Result.success(null);

  @override
  Future<Result<void, Exception>> setThemeConfig(
    ThemeConfig themeConfig,
  ) async => Result.success(null);

  @override
  Future<Result<void, Exception>> setDynamicColorPreference(
    bool useDynamicColor,
  ) async => Result.success(null);

  @override
  Future<Result<void, Exception>> setFontScale(double fontScale) async =>
      Result.success(null);
}

/// [index] 让同一个数据源能挂多条 Feed：首页 tab 就是 Feed 列表，多 tab 的
/// 布局（横向滚动、挤压右侧动作）只有拿得到多条才能测。
class FakeVideoFeed({required final int count, final int index = 0})
    implements VideoFeedRemoteDataSource {
  @override
  bool get isRanked => false;

  @override
  String get sourceId => 'bilibili';

  @override
  String get id => index == 0 ? 'popular' : 'feed$index';

  @override
  String get title => index == 0 ? '热门' : '分区$index';

  @override
  Future<Result<data.Page<VideoModel>, Exception>> fetchFeed({
    int? pageKey,
  }) async {
    return Result.success(
      data.Page(number: 1, totalPages: 1, data: videosFor(count)),
    );
  }
}

class FakeMediaSource({required final int count, final int feedCount = 1})
    implements MediaSource {
  @override
  String get id => 'bilibili';

  @override
  String get name => '哔哩哔哩';

  @override
  List<VideoFeedRemoteDataSource> get videoFeedDataSources => [
    for (var index = 0; index < feedCount; index++)
      FakeVideoFeed(count: count, index: index),
  ];

  @override
  List<LiveRoomFeedRemoteDataSource> get liveRoomFeedDataSources => const [];

  @override
  LiveRoomSearchRemoteDataSource? get liveRoomSearchDataSource => null;

  @override
  MediaStreamRemoteDataSource? get mediaStreamDataSource => null;
  @override
  LiveRoomDetailRemoteDataSource? get liveRoomDetailDataSource => null;

  @override
  AggregateSearchRemoteDataSource? get aggregateSearchDataSource => null;

  @override
  CreatorProfileSearchRemoteDataSource? get creatorProfileSearchDataSource =>
      null;
  @override
  CreatorProfileRemoteDataSource? get creatorProfileDataSource => null;

  @override
  VideoSearchRemoteDataSource? get videoSearchDataSource => null;

  @override
  SearchSuggestRemoteDataSource? get searchSuggestDataSource => null;

  @override
  VideoDetailRemoteDataSource? get videoDetailDataSource => null;

  @override
  DanmakuRemoteDataSource? get danmakuDataSource => null;
  @override
  LiveDanmakuRemoteDataSource? get liveDanmakuDataSource => null;

  @override
  VideoCommentRemoteDataSource? get videoCommentDataSource => null;

  @override
  VideoCommentRepliesRemoteDataSource? get videoCommentRepliesDataSource =>
      null;
  @override
  UserVideosRemoteDataSource? get userVideosDataSource => null;
  @override
  UserArticlesRemoteDataSource? get userArticlesDataSource => null;
  @override
  PlaylistContentRemoteDataSource? get playlistContentDataSource => null;
  @override
  ChannelPlaylistsRemoteDataSource? get channelPlaylistsDataSource => null;

  @override
  Future<void> close() async {}
}

List<VideoModel> videosFor(int count) => List.generate(count, (i) {
  final id = 'BV${i.toString().padLeft(2, '0')}';
  return VideoModel(
    id: id,
    title: '第 ${i + 1} 个视频的标题文字',
    url: 'https://www.bilibili.com/video/$id',
    thumbnailUrl: 'https://example.com/thumb-$i.jpg',
    viewCount: 1000 * (i + 1),
    duration: 300 + i * 37,
  );
});

Widget homeScreenUnder({
  required int videoCount,
  required double width,
  required double height,
  int feedCount = 1,
}) {
  final source = FakeMediaSource(count: videoCount, feedCount: feedCount);

  return SizedBox(
    width: width,
    height: height,
    child: MultiProvider(
      providers: [
        Provider<MediaSourceCatalog>.value(
          value: MediaSourceCatalog([
            MediaSourceDefinition(
              id: source.id,
              name: source.name,
              create: () => source,
            ),
          ]),
        ),
        RepositoryProvider<MediaSource>.value(value: source),
        // `create` 而不是 `.value`：测试结束卸载这棵树时 bloc 跟着关掉，
        // `LEAK_TRACKING=true` 才不会把它报成泄漏。
        BlocProvider<HomeBloc>(
          create: (_) => HomeBloc(
            userDataRepository: FakeUserDataRepository(),
            preferences: null,
            source: source,
          ),
        ),
      ],
      child: HomeScreen(onLive: (_) {}, onVideo: (_) {}, onSettings: () {}),
    ),
  );
}

Widget emptyHomeScreenUnder({required double width, required double height}) =>
    homeScreenUnder(videoCount: 0, width: width, height: height);
