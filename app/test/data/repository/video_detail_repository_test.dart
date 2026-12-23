import 'package:app/data/repository/video_detail_repository.dart';
import 'package:data/data.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:model/model.dart';

/// A data source whose reads always fail.
class _FailingVideoDetailRemoteDataSource()
    extends VideoDetailRemoteDataSource {
  @override
  String get sourceId => 'failing';

  @override
  Future<Result<VideoDetail, Exception>> getVideoDetail(
    String id, {
    int? pageIndex,
  }) async => Result.error(Exception('boom'));
}

/// `AppVideoDetailRepository` is the fallback used when the surrounding tree
/// supplies no `RepositoryProvider<VideoDetailRepository>` -- see
/// `lib/feature/video/bloc/providers.dart`, which constructs it with no
/// argument, so the no-source branch runs in the app.
///
/// The delegating branch is already covered end to end by
/// `test/feature/video_bloc_test.dart`, which asserts the arguments reaching the
/// remote data source. What is not covered there is what this repository does
/// when the source is missing or fails -- the cases where it could substitute a
/// value of its own.
void main() {
  group('AppVideoDetailRepository error handling', () {
    test('a remote failure is passed through, not replaced by a default', () {
      // Substituting a default detail here would render the screen as if the
      // video loaded, which is why this has to stay an error.
      final repository = AppVideoDetailRepository(
        _FailingVideoDetailRemoteDataSource(),
      );

      final result = repository.getVideoDetail('BV1');

      expect(result, isA<Future<Result<VideoDetail, Exception>>>());
      return result.then((value) {
        expect(value.isError(), isTrue);
        expect(
          (value as Error<VideoDetail, Exception>).error.toString(),
          contains('boom'),
        );
      });
    });
  });

  group('AppVideoDetailRepository without a remote data source', () {
    // Constructed exactly as `lib/feature/video/bloc/providers.dart` does when
    // no provider is found in context.
    late VideoDetailRepository repository;

    setUp(() {
      repository = AppVideoDetailRepository();
    });

    test('getVideoDetail reports the capability as missing', () async {
      final result = await repository.getVideoDetail('BV123');

      expect(result.isError(), isTrue);
      expect(
        (result as Error<VideoDetail, Exception>).error.toString(),
        contains('does not support'),
      );
    });
  });
}
