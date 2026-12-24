import 'package:data/data.dart';
import 'package:test/test.dart';

/// [value], [label] and the wire value are all different so a test can catch a
/// serializer that forwards the wrong one.
class const _Sort(
  @override final String value,
  @override final String label,
  final String param,
  final String wireValue,
) implements SortOption {
  @override
  Map<String, String> toQueryParams() => {param: wireValue};
}

const _newest = _Sort('newest', 'Newest', 'sort_by', 'pubdate');
const _mostViewed = _Sort('mostViewed', 'Most viewed', 'sort_by', 'click');

class const _Duration(
  @override final String value,
  @override final String label,
) implements FilterOption;

const _tenTo30 = _Duration('tenTo30', '10-30 min');

const _duration = SingleFilterGroup(
  key: 'duration',
  label: 'Duration',
  options: [_tenTo30],
  selection: _tenTo30,
);

void main() {
  group('SearchQuery.copyWith sortOption', () {
    const query = SearchQuery(
      query: 'flutter',
      pageKey: 3,
      sortOption: _newest,
      filters: [_duration],
    );

    test('keeps the current sort when the argument is omitted', () {
      final copy = query.copyWith(pageKey: 4);

      expect(copy.sortOption, same(_newest));
      expect(copy.pageKey, 4);
      expect(copy.parameters, {'sort_by': 'pubdate', 'duration': 'tenTo30'});
    });

    test('replaces the current sort', () {
      final copy = query.copyWith(sortOption: _mostViewed);

      expect(copy.sortOption, same(_mostViewed));
      expect(copy.parameters, {'sort_by': 'click', 'duration': 'tenTo30'});
    });

    test('clears the current sort when null is passed explicitly', () {
      final copy = query.copyWith(sortOption: null);

      expect(copy.sortOption, isNull);
      expect(copy.parameters, {'duration': 'tenTo30'});
    });

    test('keeps the other fields untouched while clearing the sort', () {
      final copy = query.copyWith(sortOption: null);

      expect(copy.query, 'flutter');
      expect(copy.pageKey, 3);
      expect(copy.filters, [_duration]);
    });

    test('a query without a sort stays without one when copied', () {
      const unsorted = SearchQuery(query: 'flutter');

      final copy = unsorted.copyWith(pageKey: 2);

      expect(copy.sortOption, isNull);
      expect(copy.parameters, isEmpty);
    });
  });
}
