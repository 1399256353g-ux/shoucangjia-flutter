// 第二百三十七批：维护页读数行（`_row`）走等宽数字唯一出口。
//
// 缺口：`lib/main.dart` 的 `MaintenancePage` 里，`_row` 的值一律是裸
// `SelectableText(v)`——比例字形。其中这些行是**会随重新扫描变化的读数**：
//   `作品/同步源  12345 / 6`
//   `索引文件  789 个`
//   `媒体文件  123456 个`
//   `缺失 / 空文件  7 / 3`
//   `封面  123456 个，缺失 42`
//   `音频缺失  12`
//   `耗时  98765 ms`
// 点一次「重新扫描」，`999 → 1000`、`59 → 60` 位数一变，固定 110 宽的
// 标签右侧整行重新排版，数字肉眼可见横跳。同页 `基础库/爬虫` 等计数早已
// 走唯一出口，这里是维护页的漏抄。
//
// 只给读数行加字形特性：文案模板、字段名、110 标签宽度、路径类行原样不动。
//
// 只断言源码事实（不截图、不启页面、不碰媒体）。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String codeOf(String path) => File(path)
    .readAsStringSync()
    .replaceAll('\r\n', '\n')
    .split('\n')
    .where((l) => !l.trimLeft().startsWith('//'))
    .join('\n');

String window(String src, int from, [int span = 520]) =>
    src.substring(from, (from + span).clamp(0, src.length));

void main() {
  group('维护页读数行：走等宽数字唯一出口', () {
    final src = codeOf('lib/main.dart');

    int rowCall(String head) {
      final hit = src.indexOf(head);
      expect(hit, greaterThan(0), reason: '「$head」行变了，测试需同步更新');
      return hit;
    }

    test('读数行都标了 numeric: true', () {
      for (final head in const [
        "_row('作品/同步源',",
        "_row('索引文件',",
        "_row('媒体文件',",
        "_row('缺失 / 空文件',",
        "_row('封面',",
        "_row('音频缺失',",
        "_row('耗时',",
      ]) {
        final w = window(src, rowCall(head), 300);
        expect(w.contains('numeric: true'), isTrue,
            reason: '$head 会随重新扫描跨位数，没标 numeric 就会横跳');
      }
    });

    test('_row 的 numeric 分支经过唯一出口，默认分支不加字形', () {
      final hit = rowCall('Widget _row(String k, String v');
      final w = window(src, hit, 700);
      expect(w.contains('{bool numeric = false}'), isTrue,
          reason: '路径类行必须默认保持原字形');
      expect(w.contains('numeric ? withTabularNumerals('), isTrue,
          reason: '等宽数字只能走 text_numerals.dart 唯一出口');
      expect(w.contains(': null'), isTrue,
          reason: '默认行不得被塞上任何字体特性');
    });

    test('文案模板与字段名一字未动', () {
      for (final tpl in const [
        "'\${data['total'] ?? 0} / \${data['collections'] ?? 0}'",
        "'\${data['cFiles'] ?? 0} 个'",
        "'\${deep['missing'] ?? 0} / \${deep['zero'] ?? 0}'",
        "'\${deep['thumbs'] ?? 0} 个，缺失 \${deep['thumbMissing'] ?? 0}'",
        "'\${deep['ms'] ?? 0} ms'",
      ]) {
        expect(src.contains(tpl), isTrue, reason: '读数入口/模板被改了: $tpl');
      }
    });

    test('标签宽度 110 与灰色标签原样保留', () {
      final w = window(src, rowCall('Widget _row(String k, String v'), 700);
      expect(w.contains('width: 110'), isTrue);
      expect(w.contains('const TextStyle(color: Colors.grey)'), isTrue);
    });

    test('这一处不得手写 fontFeatures:', () {
      final w = window(src, rowCall('Widget _row(String k, String v'), 700);
      expect(w.contains('fontFeatures:'), isFalse,
          reason: '等宽数字只能走 text_numerals.dart 唯一出口');
    });

    test('唯一出口在本文件内可用', () {
      expect(src.contains("import 'text_numerals.dart';"), isTrue);
    });
  });
}
