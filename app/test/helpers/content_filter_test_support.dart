import 'package:app/data/repository/search_contents_repository.dart';
import 'package:app/domain/content_filter_rules.dart';
import 'package:app/domain/content_filter_rules_repository.dart';
import 'package:data/data.dart' hide Page;
import 'package:flutter_test/flutter_test.dart';

/// Builds a video fixture for content filter tests.
VideoModel filterTestVideo(String id, String title) =>
    VideoModel(id: id, title: title, url: 'https://example.com/$id');

/// Builds a live room fixture for content filter tests.
LiveRoomModel filterTestRoom(int id, String title) => LiveRoomModel(
  id: id,
  title: title,
  url: 'https://example.com/live/$id',
  isLive: true,
  creatorProfileName: 'Creator',
);

/// Waits for asynchronous bloc state until [condition] becomes true.
Future<void> waitForFilterCondition(
  bool Function() condition, {
  int attempts = 300,
}) async {
  for (var i = 0; i < attempts; i++) {
    if (condition()) return;
    await Future<void>.delayed(Duration.zero);
  }
  fail('Condition was not met');
}

/// Lets microtasks and event queue turns drain.
Future<void> settleFilterBloc([int turns = 8]) async {
  for (var i = 0; i < turns; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// Saves rules and fails the test when persistence does not succeed.
Future<void> saveFilterRules(
  ContentFilterRulesRepository repository,
  ContentFilterRules rules,
) async {
  final result = await repository.save(rules);
  expect(result.isSuccess(), isTrue);
}

/// Shared base for search repository fakes used by content filter tests.
///
/// These tests exercise paging and title filtering only, so source filter and
/// sort metadata stays empty.
abstract class FilterTestSearchRepository<T>()
    implements SearchContentsRepository<T> {
  @override
  List<FilterGroup> get filters => const [];

  @override
  List<SortOption> get sortOptions => const [];
}
