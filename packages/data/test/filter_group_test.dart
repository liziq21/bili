import 'package:data/data.dart';
import 'package:test/test.dart';

class const _Option(@override final String label) implements FilterOption {
  @override
  String get value => label;
}

void main() {
  group('SingleFilterGroup.toQueryParams', () {
    const group = SingleFilterGroup(
      key: 'duration',
      label: 'Duration',
      options: [_Option('Any'), _Option('10-30 min')],
    );

    test('omits the key when nothing is selected', () {
      expect(group.toQueryParams(), isEmpty);
    });

    test('writes the selected option value', () {
      expect(
        group.copyWith(selection: const _Option('10-30 min')).toQueryParams(),
        {'duration': '10-30 min'},
      );
    });
  });

  group('MultiFilterGroup.toQueryParams', () {
    const group = MultiFilterGroup(
      key: 'feature',
      label: 'Feature',
      options: [_Option('4K'), _Option('HD')],
    );

    test('omits the key when nothing is selected', () {
      expect(group.toQueryParams(), isEmpty);
    });

    test('joins the selected option values', () {
      expect(
        group
            .copyWith(selections: const {_Option('4K'), _Option('HD')})
            .toQueryParams(),
        {'feature': '4K,HD'},
      );
    });
  });

  group('DateRangeFilterGroup.toQueryParams', () {
    test('omits the key when the range is unset', () {
      // A cleared range must not serialize to the literal string "null", or
      // the search keeps receiving a date filter instead of dropping it.
      expect(
        const DateRangeFilterGroup(key: 'date', label: 'Date').toQueryParams(),
        isEmpty,
      );
    });

    test('writes the range when set', () {
      final group = DateRangeFilterGroup(
        key: 'date',
        label: 'Date',
        range: (start: DateTime(2024), end: DateTime(2025)),
      );
      expect(group.toQueryParams().keys, ['date']);
    });
  });
}
