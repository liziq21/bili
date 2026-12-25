import 'package:app/domain/search_query_identity.dart';
import 'package:data/data.dart';

import '../helpers/search_options.dart';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('SearchQueryIdentity.fromSelection', () {
    test('same selection yields equal identities and hashes', () {
      final first = _identity();
      final second = _identity();

      expect(first, second);
      expect(first.hashCode, second.hashCode);
    });

    test('trims the keyword without folding case', () {
      expect(_identity(query: '  flutter  '), _identity(query: 'flutter'));
      expect(
        _identity(query: 'Flutter'),
        isNot(_identity(query: 'flutter')),
        reason: 'case equivalence is the source contract, not an app guess',
      );
    });

    test('differs by source and by search kind', () {
      final base = _identity();

      expect(base, isNot(_identity(sourceId: 'youtube')));
      expect(base, isNot(_identity(searchKind: SearchKind.channel)));
      expect(base, isNot(_identity(searchKind: SearchKind.live)));
    });

    test('differs by sort value, including "no sort"', () {
      expect(
        _identity(sort: TestSortOption.relevance),
        isNot(_identity(sort: TestSortOption.newest)),
      );
      expect(
        _identity(sort: TestSortOption.relevance),
        isNot(_identity(sort: null)),
      );
    });

    test('ignores the order of the filter list', () {
      final duration = _duration(selection: TestFilterOption.long);
      final date = _date();

      expect(
        _identity(filters: [duration, date]),
        _identity(filters: [date, duration]),
      );
    });

    test('ignores the insertion order of multi-select values', () {
      expect(
        _identity(
          filters: [
            _features([_FeatureOption.live, _FeatureOption.hd]),
          ],
        ),
        _identity(
          filters: [
            _features([_FeatureOption.hd, _FeatureOption.live]),
          ],
        ),
      );
      expect(
        _identity(
          filters: [
            _features([_FeatureOption.live]),
          ],
        ),
        isNot(
          _identity(
            filters: [
              _features([_FeatureOption.hd]),
            ],
          ),
        ),
      );
    });

    test('ignores groups that carry no selection', () {
      expect(
        _identity(filters: [_duration()]),
        _identity(),
        reason: 'an unselected group sends no request parameter',
      );
      expect(
        _identity(filters: [_features(const [])]),
        _identity(),
        reason: 'an empty multi-select sends no request parameter',
      );
    });

    test(
      'copies filter values so later mutation cannot rewrite the identity',
      () {
        final filters = [_duration(selection: TestFilterOption.long)];
        final identity = _identity(filters: filters);

        filters
          ..clear()
          ..add(_duration(selection: TestFilterOption.short));

        expect(
          identity,
          _identity(filters: [_duration(selection: TestFilterOption.long)]),
        );
        expect(identity, isNot(_identity(filters: filters)));
      },
    );

    test('compares filter maps by content, not by insertion order', () {
      // 身份也可能由序列化/缓存路径直接构造，因此自身相等性与哈希都不能依赖
      // 传入 Map 的迭代顺序。
      const left = SearchQueryIdentity(
        sourceId: 'bilibili',
        searchKind: SearchKind.video,
        query: 'flutter',
        filterValues: {'duration': 'long', 'date': 'week'},
      );
      const right = SearchQueryIdentity(
        sourceId: 'bilibili',
        searchKind: SearchKind.video,
        query: 'flutter',
        filterValues: {'date': 'week', 'duration': 'long'},
      );

      expect(left, right);
      expect(left.hashCode, right.hashCode);
    });
  });
}

SearchQueryIdentity _identity({
  String sourceId = 'bilibili',
  SearchKind searchKind = SearchKind.video,
  String query = 'flutter',
  SortOption? sort = TestSortOption.relevance,
  List<FilterGroup> filters = const [],
}) => SearchQueryIdentity.fromSelection(
  sourceId: sourceId,
  searchKind: searchKind,
  query: query,
  sortOption: sort,
  filters: filters,
);

enum _FeatureOption(@override final String label) implements FilterOption {
  hd('HD'),
  live('Live');

  @override
  String get value => name;
}

SingleFilterGroup _duration({TestFilterOption? selection}) => SingleFilterGroup(
  key: 'duration',
  label: 'Duration',
  options: TestFilterOption.values,
  selection: selection,
);

MultiFilterGroup _features(List<_FeatureOption> selections) => MultiFilterGroup(
  key: 'features',
  label: 'Features',
  options: _FeatureOption.values,
  selections: {...selections},
);

DateRangeFilterGroup _date() => DateRangeFilterGroup(
  key: 'date',
  label: 'Date',
  range: (start: DateTime.utc(2026), end: DateTime.utc(2026, 2)),
);
