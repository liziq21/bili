import 'package:data/data.dart';
import 'package:test/test.dart';

/// `value` and `label` are intentionally different so a test can catch a
/// serializer that writes the user-facing label instead of the wire value.
class const _Option(@override final String value, @override final String label)
    implements FilterOption {
  @override
  bool operator ==(Object other) => other is _Option && other.value == value;

  @override
  int get hashCode => value.hashCode;
}

const _anyDuration = _Option('any', 'Any');
const _tenTo30 = _Option('tenTo30', '10-30 min');
const _fourK = _Option('4k', '4K');
const _hd = _Option('hd', 'HD');

void main() {
  group('SingleFilterGroup.toQueryParams', () {
    const group = SingleFilterGroup(
      key: 'duration',
      label: 'Duration',
      options: [_anyDuration, _tenTo30],
    );

    test('omits the key when nothing is selected', () {
      expect(group.toQueryParams(), isEmpty);
    });

    test('writes the selected option value, not its label', () {
      expect(group.copyWith(selection: _tenTo30).toQueryParams(), {
        'duration': 'tenTo30',
      });
    });
  });

  group('MultiFilterGroup.toQueryParams', () {
    const group = MultiFilterGroup(
      key: 'feature',
      label: 'Feature',
      options: [_fourK, _hd],
    );

    test('omits the key when nothing is selected', () {
      expect(group.toQueryParams(), isEmpty);
    });

    test('joins the selected option values, not their labels', () {
      expect(group.copyWith(selections: {_fourK, _hd}).toQueryParams(), {
        'feature': '4k,hd',
      });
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
      final range = (start: DateTime(2024), end: DateTime(2025));
      final group = DateRangeFilterGroup(
        key: 'date',
        label: 'Date',
        range: range,
      );
      expect(group.toQueryParams(), {'date': range.toString()});
    });
  });
}
