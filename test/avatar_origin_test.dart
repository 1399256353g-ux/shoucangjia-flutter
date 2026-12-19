import 'package:flutter_test/flutter_test.dart';
import 'package:shoucangjia/author_avatar_view.dart';

void main() {
  const a = {'lib': 'A'};
  const b = {'lib': 'B', 'av': 'x.jpg'};
  test('跨库合并后保留提供头像的成员库', () {
    for (final row in ['', 'x.jpg', '/media/B/x.jpg']) {
      final path = mergedAvatarPath({'av': row}, [a, b], a);
      expect(path, '/media/B/x.jpg');
      expect(avatarLibOf(path, fallbackLib: 'A'), 'B');
    }
  });

  test('显式来源优先，接口路径不改写', () {
    expect(mergedAvatarPath({'av': 'y.jpg', 'avLib': 'C'}, [a, b], a),
        '/media/C/y.jpg');
    expect(scopedAvatarPath('/api/thumb/A/1', 'B'), '/api/thumb/A/1');
  });
}
