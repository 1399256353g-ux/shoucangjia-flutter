// 第二百四十九批：各库排行页顶部「已跳过 M 个离线库」与「N 个库参与」同口径。
//
// 缺口：`N` = `_filteredRows` 的行数（跟随「媒体库/单元库」两个下拉收敛），
// 而 `M` = `load()` 里按**全量列表**算出的离线库数，完全不看筛选。
// 选中某个媒体库后会读到「5 个库参与 · 已跳过 10 个离线库」——那 10 个
// 可能全在别的库里，同一句话两个统计口径。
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

void main() {
  group('各库排行：参与库数与跳过库数同口径', () {
    final src = codeOf('lib/main.dart');

    test('离线库 id 被记住（否则筛选后无法重新计数）', () {
      expect(src.contains('List<String> offlineIds'), isTrue,
          reason: '没有离线库 id 列表，筛选后算不出本层命中多少个');
      expect(src.contains('this.offlineIds = offlineIds'), isTrue,
          reason: '算出的离线库 id 没写回状态');
    });

    test('跳过数按当前筛选重算，两个分支与 _filteredRows 一致', () {
      final hit = src.indexOf('int get _shownSkipped');
      expect(hit, greaterThan(0), reason: '跳过数没有按筛选重算的入口');
      final around = src.substring(hit, (hit + 700).clamp(0, src.length));
      expect(around.contains('own.unitId == filterUnit'), isTrue,
          reason: '单元库筛选分支丢了');
      expect(around.contains('own.topId == filterTop'), isTrue,
          reason: '媒体库筛选分支丢了');
      expect(around.contains('return skipped'), isTrue,
          reason: '无筛选时应回到全量读数');
    });

    test('顶行两个读数都用筛选后的值', () {
      final hit = src.indexOf("'\${shown.length} 个库参与'");
      expect(hit, greaterThan(0), reason: '参与读数文案变了');
      final around = src.substring(hit, (hit + 700).clamp(0, src.length));
      expect(around.contains('已跳过 \$skippedShown 个离线库'), isTrue,
          reason: '跳过读数没换成筛选后的值');
      expect(around.contains('已跳过 \$skipped 个离线库'), isFalse,
          reason: '全量口径的 skipped 仍在文案里');
    });

    test('离线库判定用集合，避免 O(n·m) 的 List.contains', () {
      expect(src.contains('final wantIds = want.toSet();'), isTrue,
          reason: '应先把 want 转成集合');
      expect(src.contains('!wantIds.contains('), isTrue,
          reason: '离线判定应走集合');
    });
  });
}
