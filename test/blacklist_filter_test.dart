import 'package:flutter_test/flutter_test.dart';
import 'package:pilipala/utils/blacklist_filter.dart';

void main() {
  test('视频 UID 与转发动态过滤', () {
    for (final item in [
      {
        'owner': {'mid': 12}
      },
      {
        'args': {'up_mid': '12'}
      },
      {
        'args': {'up_id': '12'}
      },
      {'mid': '12'},
      {
        'upper': {'mid': 12}
      },
      {
        'orig': {
          'modules': {
            'module_author': {'mid': '12'}
          }
        }
      },
    ]) {
      expect(BlacklistFilter.blocks(item, {12}), isTrue);
    }
    expect(
        BlacklistFilter.blocks({
          'owner': {'mid': 13}
        }, {
          12
        }),
        isFalse);
  });
  test('过滤保留分页元数据且不改原响应', () {
    final input = {
      'offset': 'next',
      'has_more': true,
      'total': 2,
      'items': [
        {
          'owner': {'mid': 12}
        },
        {
          'owner': {'mid': 13}
        }
      ]
    };
    final result = BlacklistFilter.filter(input, {12});
    expect(result, isA<Map<String, dynamic>>());
    expect(result['items'].first, isA<Map<String, dynamic>>());
    expect(result['items'].length, 1);
    expect(result['offset'], 'next');
    expect(result['has_more'], true);
    expect(result['total'], 2);
    expect((input['items'] as List).length, 2);
    expect(BlacklistFilter.filter(input, {12, 13})['items'], isEmpty);
  });
}
