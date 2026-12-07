// 第二百三十八批：作者挂载面板头像卡的「N 个可选」走等宽数字唯一出口。
//
// 缺口：`lib/author_mount_sheet.dart` 头像卡主按钮的文案是
//   `设置头像（${_avatarFiles.length} 个可选）`
// ——裸 `Text`，比例字形。这个读数是这张卡里唯一带数字的文案：
// 库里登记/注销一张候选图、或换作者换库，按钮整段重写。
// `9 个可选 → 10 个可选` 位数一变，按钮宽度就跳，紧排在其后的
// 「恢复自动」跟着横挪；同一张卡的另外两个计数（上面「N 个库」、
// 下面「合计 N 作品」）早已走 `text_numerals.dart` 唯一出口，
// 这里是同一规则在本文件的最后一处漏抄。
//
// 只断言源码事实（不截图、不启页面、不碰媒体）。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  group('头像候选计数：走等宽数字唯一出口', () {
    final src = File('lib/author_mount_sheet.dart')
        .readAsStringSync()
        .replaceAll('\r\n', '\n');

    // 去掉整行注释，避免注释里的旧写法被当成代码命中。
    final code = src
        .split('\n')
        .where((l) => !l.trimLeft().startsWith('//'))
        .join('\n');

    int buttonAt() {
      final hit = code.indexOf("key: const ValueKey('ams-avatar-set')");
      expect(hit, greaterThan(0), reason: '头像主按钮的 key 变了，测试需同步更新');
      return hit;
    }

    test('按钮文案经过唯一出口', () {
      final seg = code.substring(buttonAt(), buttonAt() + 900);
      expect(seg.contains("style: withTabularNumerals(const TextStyle())"),
          isTrue,
          reason: '「N 个可选」会跨位数，按钮宽度不能跟着跳');
    });

    test('读数入口与三种文案一字未动', () {
      final seg = code.substring(buttonAt(), buttonAt() + 900);
      expect(seg.contains(r"'设置头像（${_avatarFiles.length} 个可选）'"), isTrue,
          reason: '读数入口仍是 _avatarFiles.length，文案不得改写');
      expect(seg.contains("'库里没有可注册的图（现有头像不在白名单内）'"), isTrue);
      expect(seg.contains("'库里没有可选头像文件'"), isTrue);
    });

    test('这一处不得手写 fontFeatures:', () {
      final seg = code.substring(buttonAt(), buttonAt() + 900);
      expect(seg.contains('fontFeatures:'), isFalse,
          reason: '等宽数字只能走 text_numerals.dart 唯一出口');
    });

    test('唯一出口在本文件内可用', () {
      expect(code.contains("import 'text_numerals.dart';"), isTrue);
    });

    test('同一张卡另两个计数不回归到裸写法', () {
      // 「N 个库」与「合计 N 作品」此前已收口，本轮不得被顺手改回。
      final member = code.indexOf(r"'${member.length} 个库'");
      expect(member, greaterThan(0));
      expect(code.substring(member, member + 260).contains('withTabularNumerals'),
          isTrue);
      final total = code.indexOf('合计 ');
      expect(total, greaterThan(0));
      expect(code.substring(total, total + 260).contains('withTabularNumerals'),
          isTrue);
    });
  });
}
