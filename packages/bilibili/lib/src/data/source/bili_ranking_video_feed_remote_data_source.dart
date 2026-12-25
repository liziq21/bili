import 'package:bpi/bpi.dart';
import 'package:data/data.dart';
import 'package:model/model.dart';

import '../model/video_model.dart';
import 'bili_remote_data_source.dart';
import 'bili_result.dart';

final class const BiliRankingVideoFeedRemoteDataSource({
  required final NetworkBiliFeedDataSource _network,
}) extends VideoFeedRemoteDataSource with BiliRemoteDataSource {
  @override
  String get id => 'ranking';

  @override
  String get title => '排行榜';

  @override
  bool get isRanked => true;

  @override
  Future<Result<Page<VideoModel>, Exception>> fetchFeed({int? pageKey}) {
    return Future.sync(_network.getRanking)
        .then(
          (response) => Page<VideoModel>(
            number: 1,
            totalPages: 1,
            data: response.data.list.map((video) => video.asModel()).toList(),
          ),
        )
        .toBiliResult();
  }
}
